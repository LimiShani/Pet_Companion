import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// A small stand-in for the server: tables that keep what is inserted, file
/// storage, and the clean-up's rule that a file with a row is still in use.
/// [loseAnswers] stores the next rows but never says so, as a dropped
/// connection or the app's deadline does.
class FakeSupabase {
  static const userId = '33333333-3333-4333-8333-333333333333';

  final tables = <String, List<Map<String, dynamic>>>{};
  final files = <String, List<int>>{};
  final reserved = <String>{};

  /// Inserts to store without an answer.
  int loseAnswers = 0;

  /// Nothing gets through any more once an answer was lost.
  bool offlineAfterLoss = false;
  bool _offline = false;

  /// A code to refuse the next insert with.
  String? refuseWith;

  void online() => _offline = false;
  void goOffline() => _offline = true;

  List<Map<String, dynamic>> rows(String table) => tables[table] ?? const [];

  late final client = sb.SupabaseClient(
    'https://test.supabase.co',
    'test-key',
    httpClient: MockClient(_answer),
    authOptions: const sb.AuthClientOptions(autoRefreshToken: false),
  );

  Future<void> signIn() async {
    String part(Object o) =>
        base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    final until = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    await client.auth.recoverSession(
      jsonEncode({
        'access_token':
            '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'sub': userId, 'exp': until})}.${part('s')}',
        'refresh_token': 'r',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': until,
        'user': {
          'id': userId,
          'aud': 'authenticated',
          'app_metadata': <String, dynamic>{},
          'user_metadata': <String, dynamic>{},
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );
  }

  bool _used(String path) => tables.values
      .expand((rows) => rows)
      .any(
        (row) =>
            row['storage_path'] == path ||
            row['photo_path'] == path ||
            row['thumb_path'] == path,
      );

  Future<http.Response> _answer(http.Request request) async {
    if (_offline) throw http.ClientException('offline');
    http.Response json(Object? body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
    final url = request.url;
    final name = url.pathSegments.last;

    if (url.path.startsWith('/storage/v1/object/')) {
      if (request.method == 'DELETE') {
        for (final path
            in (jsonDecode(request.body) as Map)['prefixes'] as List) {
          files.remove(path);
        }
        return json([]);
      }
      final path = url.pathSegments.skip(4).join('/');
      files[path] = request.bodyBytes;
      return json({'Key': path, 'Id': 'x'});
    }
    if (url.path.contains('/rpc/')) {
      final body = jsonDecode(request.body) as Map;
      final path = body['p_path'] as String?;
      if (name == 'queue_storage_cleanup') {
        if (_used(path!)) {
          return json({
            'code': '23514',
            'message': 'File is still in use',
          }, 400);
        }
        reserved.add(path);
        return json('job');
      }
      return json(name == 'cleanup_file_is_orphan' ? !_used(path!) : null);
    }

    final table = tables.putIfAbsent(name, () => []);
    if (request.method == 'POST') {
      final row = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
      if (refuseWith case final code?) {
        refuseWith = null;
        return json({'code': code, 'message': 'refused'}, 400);
      }
      if (table.any((r) => r['id'] == row['id'])) {
        return json({'code': '23505', 'message': 'duplicate key'}, 409);
      }
      row['created_at'] = '2026-12-28T10:00:00Z';
      table.add(row);
      if (loseAnswers > 0) {
        loseAnswers--;
        _offline = offlineAfterLoss;
        throw TimeoutException('no answer');
      }
      return json(row, 201);
    }
    if (request.method == 'DELETE') {
      if (name == 'storage_cleanup_jobs') {
        reserved.remove(url.queryParameters['path']?.replaceFirst('eq.', ''));
      }
      return json([]);
    }
    final id = url.queryParameters['id']?.replaceFirst('eq.', '');
    final found = [
      for (final row in table)
        if (id == null || row['id'] == id) row,
    ];
    return json(found);
  }
}
