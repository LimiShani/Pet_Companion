import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../platform/session.dart';
import 'ai_access_models.dart';
import 'ai_access_repository.dart';

/// [AiAccessRepository] on the functions of
/// `supabase/migrations/0039_ai_access.sql`: `agent_my_connections`,
/// `agent_my_actions`, `agent_set_scopes`, `agent_revoke` and `agent_undo`.
class SupabaseAiAccessRepository implements AiAccessRepository {
  SupabaseAiAccessRepository(this._backend);

  final sb.SupabaseClient _backend;
  sb.SupabaseClient get _client {
    checkSession();
    return _backend;
  }

  static const _timeout = Duration(seconds: 20);

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } on AiAccessException {
      rethrow;
    } on StaleSessionException {
      rethrow;
    } on sb.PostgrestException catch (e) {
      throw AiAccessException(AiAccessFailure.fromMessage(e.message));
    } catch (_) {
      throw const AiAccessException(AiAccessFailure.offline);
    }
  }

  static Map<String, dynamic> _row(Object? value) =>
      Map<String, dynamic>.from(value as Map);

  static List<Map<String, dynamic>> _rows(Object? value) => [
    for (final row in (value as List?) ?? const []) _row(row),
  ];

  @override
  Future<List<AiConnection>> myConnections() => _guard(() async {
    final rows = _rows(await _client.rpc('agent_my_connections'));
    return [for (final row in rows) AiConnection.fromJson(row)];
  });

  @override
  Future<List<AiAction>> myActions({int limit = 50}) => _guard(() async {
    final rows = _rows(
      await _client.rpc('agent_my_actions', params: {'p_limit': limit}),
    );
    return [for (final row in rows) AiAction.fromJson(row)];
  });

  @override
  Future<AiConnection> setScopes(String connectionId, Set<AiScope> scopes) =>
      _guard(() async {
        final row = _row(
          await _client.rpc(
            'agent_set_scopes',
            params: {
              'p_connection': connectionId,
              'p_scopes': [for (final scope in scopes) scope.dbValue],
            },
          ),
        );
        return AiConnection.fromJson(row);
      });

  @override
  Future<void> revoke(String connectionId) => _guard(() async {
    await _client.rpc('agent_revoke', params: {'p_connection': connectionId});
  });

  @override
  Future<void> undo(String actionId) => _guard(() async {
    await _client.rpc('agent_undo', params: {'p_action': actionId});
  });
}
