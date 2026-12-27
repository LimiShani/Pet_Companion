import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/platform/create_once.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

void main() {
  late Map<String, Map<String, dynamic>> stored;
  late DateTime now;
  late CreateOnce creates;

  setUp(() {
    stored = {};
    now = DateTime(2026, 12, 28, 10);
    creates = CreateOnce(now: () => now);
  });

  /// Stores the row; [failure] is thrown afterwards, as if on the way back.
  Future<Map<String, dynamic>> save(
    String text, {
    Object? failure,
    bool canLook = true,
  }) => creates.run(
    table: 't',
    content: {'body': text},
    insert: (id) async {
      if (stored.containsKey(id)) {
        throw const sb.PostgrestException(message: 'duplicate', code: '23505');
      }
      stored[id] = {'id': id, 'body': text};
      if (failure != null) throw failure;
      return stored[id]!;
    },
    find: (id) async =>
        canLook ? stored[id] : throw TimeoutException('offline'),
  );

  test('a lost answer is a success when the row is there', () async {
    final row = await save('hi', failure: TimeoutException('late'));
    expect(row['body'], 'hi');
    expect(stored, hasLength(1));
  });

  test('a gateway that gave up says nothing about the row', () async {
    const gateway = sb.PostgrestException(message: 'Bad gateway', code: '502');
    expect((await save('hi', failure: gateway))['body'], 'hi');
  });

  test('saving again after losing the connection stores one row', () async {
    final late = TimeoutException('late');
    await expectLater(
      save('hi', failure: late, canLook: false),
      throwsA(same(late)),
    );
    final row = await save('hi');
    expect(row['body'], 'hi');
    expect(stored, hasLength(1));
  });

  test('the same words later, or after a success, are a new row', () async {
    await save('ok');
    await save('ok');
    expect(stored, hasLength(2));

    await expectLater(
      save('ok', failure: TimeoutException('late'), canLook: false),
      throwsA(isA<TimeoutException>()),
    );
    now = now.add(CreateOnce.remembered + const Duration(seconds: 1));
    await save('ok');
    expect(stored, hasLength(4));
  });

  test('a refusal is passed on at once, and nothing is remembered', () async {
    var looked = false;
    const refused = sb.PostgrestException(message: 'no', code: '42501');
    await expectLater(
      creates.run(
        table: 't',
        content: {'body': 'x'},
        insert: (_) async => throw refused,
        find: (_) async {
          looked = true;
          return null;
        },
      ),
      throwsA(same(refused)),
    );
    expect(looked, isFalse);
  });
}
