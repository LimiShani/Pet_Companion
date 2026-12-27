import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/platform/offline_files.dart';
import 'package:pet_companion/platform/offline_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

void main() {
  late MemoryOfflineFiles files;
  late DateTime now;
  late OfflineStore store;

  setUp(() {
    files = MemoryOfflineFiles();
    now = DateTime(2026, 12, 28, 10);
    store = OfflineStore(files, now: () => now);
  });

  Future<Object?> read(
    Future<Object?> Function() load, {
    String user = 'ana',
    OfflineStore? from,
  }) => (from ?? store).read(
    userId: user,
    key: 'logs.kelly',
    load: load,
    parse: (json) => json,
  );

  Future<Object?> offline() async => throw const SocketException('offline');
  final rows = [
    {'id': '1', 'status': 'done'},
  ];

  test('without a connection the last answer is shown, with its age', () async {
    await read(() async => rows);
    expect(store.staleSince.value, isNull);
    final saved = now;
    now = now.add(const Duration(hours: 5));

    // Another start of the app: only the files are left.
    final restarted = OfflineStore(files, now: () => now);
    expect(await read(offline, from: restarted), rows);
    expect(restarted.staleSince.value, saved);

    expect(await read(() async => <Object?>[], from: restarted), isEmpty);
    expect(restarted.staleSince.value, isNull);
  });

  test('a token that cannot be refreshed offline counts as offline', () async {
    await read(() async => rows);
    expect(
      await read(() async => throw sb.AuthRetryableFetchException()),
      rows,
    );
  });

  test('a refusal of the server is never covered up', () async {
    await read(() async => rows);
    for (final refusal in [
      const sb.PostgrestException(message: 'no', code: '42501'),
      const sb.AuthException('revoked'),
    ]) {
      await expectLater(
        read(() async => throw refusal),
        throwsA(same(refusal)),
      );
    }
    expect(store.staleSince.value, isNull);
  });

  test(
    'nothing kept, or kept too long ago: the failure is passed on',
    () async {
      await expectLater(read(offline), throwsA(isA<SocketException>()));
      await read(() async => rows);
      now = now.add(OfflineStore.maxAge + const Duration(minutes: 1));
      await expectLater(read(offline), throwsA(isA<SocketException>()));
    },
  );

  test('what was written since is in the kept copy', () async {
    await read(() async => rows);
    await store.put('ana', 'logs.kelly', {'id': '2', 'status': 'done'});
    await store.put('ana', 'logs.kelly', {'id': '1', 'status': 'skipped'});
    expect(await read(offline), [
      {'id': '1', 'status': 'skipped'},
      {'id': '2', 'status': 'done'},
    ]);
    await store.remove('ana', 'logs', '1');
    expect(await read(offline), [
      {'id': '2', 'status': 'done'},
    ]);
  });

  test('a list asked for before a write does not undo it', () async {
    await read(() async => rows);
    final late = Completer<Object?>();
    final reading = read(() => late.future);
    await store.put('ana', 'logs.kelly', {'id': '2', 'status': 'done'});
    late.complete(rows);
    await reading;
    await pumpEventQueue();
    expect(await read(offline), hasLength(2));
  });

  test("a deleted pet's lists go", () async {
    await read(() async => rows);
    await pumpEventQueue();
    await store.forgetPet('soya');
    expect(files.values, isNotEmpty);
    await store.forgetPet('kelly');
    expect(files.values, isEmpty);
  });

  test("another account never sees it, and removes it", () async {
    await read(() async => rows);
    await expectLater(
      read(offline, user: 'ben'),
      throwsA(isA<SocketException>()),
    );
    expect(files.values, isEmpty);
  });

  test('signing out forgets it, also an answer still on its way', () async {
    await read(() async => rows);
    final late = Completer<Object?>();
    final reading = read(() => late.future);
    await store.clear();
    late.complete(rows);
    await reading;
    await pumpEventQueue();
    expect(files.values, isEmpty);
  });

  testWidgets(
    'a stalled server is not waited for, and its late answer counts',
    (tester) async {
      // Made here, so its queue runs on the test's clock.
      store = OfflineStore(files, now: () => now);
      await read(() async => rows);
      final late = Completer<Object?>();
      Object? shown;
      unawaited(read(() => late.future).then((value) => shown = value));
      await tester.pump(OfflineStore.patience);
      expect(shown, rows);
      expect(store.staleSince.value, isNotNull);
      late.complete(<Object?>[]);
      await tester.pump();
      expect(store.staleSince.value, isNull);
      expect(await read(offline), isEmpty);
    },
  );

  test('a damaged copy is no copy', () async {
    files.values['logs.kelly'] = '{"user":';
    await expectLater(read(offline), throwsA(isA<SocketException>()));
  });

  test('the files on the phone', () async {
    final folder = await Directory.systemTemp.createTemp('offline_store');
    addTearDown(() => folder.delete(recursive: true));
    final phone = PhoneOfflineFiles(parent: () async => folder);
    expect(await phone.read('logs.kelly'), isNull);
    expect(await phone.names(), isEmpty);
    await phone.write('logs.kelly', 'one');
    await phone.write('logs.kelly', 'two');
    expect(await phone.read('logs.kelly'), 'two');
    expect(await phone.names(), ['logs.kelly']);
    await phone.write('logs.soya', 'one');
    await phone.delete('logs.soya');
    expect(await phone.names(), ['logs.kelly']);
    await phone.clear();
    expect(await phone.names(), isEmpty);
  });
}
