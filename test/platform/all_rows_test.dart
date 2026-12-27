import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pet_companion/platform/all_rows.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

void main() {
  for (final (total, requests) in [(3, 1), (1000, 2), (2345, 3)]) {
    test('$total rows arrive whole, in order', () async {
      var asked = 0;
      final client = sb.SupabaseClient(
        'https://test.supabase.co',
        'key',
        httpClient: MockClient((request) async {
          asked++;
          final query = request.url.queryParameters;
          expect(query['order'], 'at.desc.nullslast,id.desc.nullslast');
          final from = int.parse(query['offset']!);
          final wanted = int.parse(query['limit']!);
          return http.Response(
            jsonEncode([
              for (var i = from; i < total && i < from + wanted; i++) {'id': i},
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
        authOptions: const sb.AuthClientOptions(autoRefreshToken: false),
      );
      final rows = await allRows(
        client.from('t').select().order('at').order('id'),
      );
      expect(
        [for (final row in rows) row['id']],
        [for (var i = 0; i < total; i++) i],
      );
      expect(asked, requests);
    });
  }
}
