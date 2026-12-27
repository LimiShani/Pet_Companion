import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pet_companion/access/access_provider.dart';
import 'package:pet_companion/platform/offline_files.dart';
import 'package:pet_companion/platform/offline_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// The permissions a start without a connection opens the app with.
void main() {
  late MemoryOfflineFiles files;
  late Future<http.Response> Function(http.Request) server;

  http.Response json(Object body, http.Request request, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        request: request,
        headers: {'content-type': 'application/json'},
      );
  void grant(List<String> allowed) =>
      server = (request) async =>
          json({'user_id': 'ana', 'allowed': allowed, 'revision': 1}, request);

  setUp(() => files = MemoryOfflineFiles());

  SupabaseAccessRepository start() => SupabaseAccessRepository(
    sb.SupabaseClient(
      'https://test.supabase.co',
      'key',
      httpClient: MockClient((request) => server(request)),
      authOptions: const sb.AuthClientOptions(autoRefreshToken: false),
    ),
    offline: OfflineStore(files),
  );

  test('offline the last grants open the app; a refusal does not', () async {
    grant(['pets.view']);
    await start().fetch('ana');
    await pumpEventQueue();

    server = (_) async => throw http.ClientException('offline');
    expect((await start().fetch('ana')).can('pets.view'), isTrue);
    await expectLater(
      start().fetch('ben'),
      throwsA(isA<http.ClientException>()),
    );
  });

  test('a refusal is passed on although grants are kept', () async {
    grant(['pets.view']);
    await start().fetch('ana');
    await pumpEventQueue();
    server = (request) async =>
        json({'code': '42501', 'message': 'no'}, request, 403);
    await expectLater(
      start().fetch('ana'),
      throwsA(isA<sb.PostgrestException>()),
    );
  });

  test('a permission taken away removes what was kept', () async {
    grant(['pets.view', 'health.records.view']);
    await start().fetch('ana');
    await pumpEventQueue();
    files.values['health_events.kelly'] = '{}';

    grant(['pets.view', 'health.records.view', 'care.view']);
    await start().fetch('ana');
    await pumpEventQueue();
    expect(files.values, contains('health_events.kelly'));

    grant(['pets.view']);
    await start().fetch('ana');
    await pumpEventQueue();
    expect(files.values.keys, ['access']);
  });
}
