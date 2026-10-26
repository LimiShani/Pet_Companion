import 'ai_access_models.dart';

/// Connected AI: the assistants the account let in, what they did, and the
/// switches that limit them. Every write is checked on the server (the
/// functions of `0039_ai_access.sql`) whatever the app shows; failures are
/// [AiAccessException]s.
abstract class AiAccessRepository {
  /// The account's connections, active ones first, newest first.
  Future<List<AiConnection>> myConnections();

  /// What the connections did, newest first, at most [limit] rows.
  Future<List<AiAction>> myActions({int limit = 50});

  /// Changes what a connection may do. Returns the connection as stored.
  Future<AiConnection> setScopes(String connectionId, Set<AiScope> scopes);

  /// Disconnects: the connection's tokens stop working at once.
  Future<void> revoke(String connectionId);

  /// Takes back what an action made, while its undo window is open.
  Future<void> undo(String actionId);
}
