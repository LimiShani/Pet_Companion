import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pet_companion/platform/timeout_client.dart';

void main() {
  final never = MockClient((request) => Completer<http.Response>().future);

  test('a request that never answers ends with a TimeoutException', () async {
    final client = TimeoutClient(
      inner: never,
      timeout: const Duration(milliseconds: 20),
    );
    await expectLater(
      client.get(Uri.parse('https://abc.supabase.co/rest/v1/pets')),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('an answer in time passes through unchanged', () async {
    final client = TimeoutClient(
      inner: MockClient((request) async => http.Response('[]', 200)),
      timeout: const Duration(seconds: 1),
    );
    final response = await client.get(
      Uri.parse('https://abc.supabase.co/rest/v1/pets'),
    );
    expect(response.statusCode, 200);
    expect(response.body, '[]');
  });

  test('a file upload gets the longer deadline', () async {
    final client = TimeoutClient(
      inner: MockClient((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        return http.Response('{}', 200);
      }),
      timeout: const Duration(milliseconds: 20),
      uploadTimeout: const Duration(seconds: 1),
    );
    final upload = await client.post(
      Uri.parse(
        'https://abc.supabase.co/storage/v1/object/community-photos/a.jpg',
      ),
      body: [1, 2, 3],
    );
    expect(upload.statusCode, 200);
    await expectLater(
      client.post(Uri.parse('https://abc.supabase.co/rest/v1/rpc/x')),
      throwsA(isA<TimeoutException>()),
    );
  });
}
