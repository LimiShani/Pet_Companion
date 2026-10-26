import 'ai_access_models.dart';
import 'ai_access_repository.dart';

/// [AiAccessRepository] in memory, with the rules of `0039_ai_access.sql`:
/// scopes are a subset of the four, Undo works for a day and once, a
/// disconnected connection stays in the list.
///
/// The demo account has Claude connected (it added a walk, a health entry
/// and sent a message this week) and ChatGPT disconnected last month.
class FakeAiAccessRepository implements AiAccessRepository {
  FakeAiAccessRepository({
    DateTime Function()? now,
    this.latency = const Duration(milliseconds: 300),
    bool seeded = true,
  }) : _now = now ?? DateTime.now {
    if (seeded) _seed();
  }

  final DateTime Function() _now;
  final Duration latency;

  static const claudeId = 'ai-claude';
  static const chatGptId = 'ai-chatgpt';

  final _connections = <String, AiConnection>{};
  final _actions = <AiAction>[];

  /// The ids undone through [undo], newest last.
  final undone = <String>[];

  void _seed() {
    final now = _now();
    _connections[claudeId] = AiConnection(
      id: claudeId,
      clientId: 'claude-ai',
      clientName: 'Claude',
      scopes: AiScope.defaults,
      createdAt: now.subtract(const Duration(days: 3)),
      lastUsedAt: now.subtract(const Duration(hours: 2)),
    );
    _connections[chatGptId] = AiConnection(
      id: chatGptId,
      clientId: 'chatgpt',
      clientName: 'ChatGPT',
      scopes: const {AiScope.read},
      createdAt: now.subtract(const Duration(days: 40)),
      lastUsedAt: now.subtract(const Duration(days: 31)),
      revokedAt: now.subtract(const Duration(days: 30)),
    );
    AiAction action(
      String id,
      String tool,
      String summary,
      Duration ago, {
      String table = 'care_plan_items',
    }) {
      final at = now.subtract(ago);
      return AiAction(
        id: id,
        connectionId: claudeId,
        clientName: 'Claude',
        tool: tool,
        summary: summary,
        createdAt: at,
        undoUntil: at.add(const Duration(hours: 24)),
        targetTable: table,
        targetId: 'row-$id',
      );
    }

    _actions.addAll([
      action(
        'act-1',
        'create_reminder',
        'Evening walk',
        const Duration(hours: 2),
      ),
      action(
        'act-2',
        'add_health_entry',
        'Appetite: less',
        const Duration(hours: 20),
        table: 'health_observations',
      ),
      action(
        'act-3',
        'send_chat_message',
        'See you at the park at 5',
        const Duration(days: 2),
        table: 'chat_messages',
      ),
    ]);
  }

  Future<T> _answer<T>(T Function() body) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return body();
  }

  @override
  Future<List<AiConnection>> myConnections() => _answer(() {
    final all = _connections.values.toList()
      ..sort((a, b) {
        if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
        return b.createdAt.compareTo(a.createdAt);
      });
    return all;
  });

  @override
  Future<List<AiAction>> myActions({int limit = 50}) => _answer(() {
    final all = _actions.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return all.take(limit).toList();
  });

  @override
  Future<AiConnection> setScopes(String connectionId, Set<AiScope> scopes) =>
      _answer(() {
        final connection = _connections[connectionId];
        if (connection == null) {
          throw const AiAccessException(AiAccessFailure.notFound);
        }
        final changed = connection.copyWith(scopes: Set.unmodifiable(scopes));
        _connections[connectionId] = changed;
        return changed;
      });

  @override
  Future<void> revoke(String connectionId) => _answer(() {
    final connection = _connections[connectionId];
    if (connection == null) {
      throw const AiAccessException(AiAccessFailure.notFound);
    }
    _connections[connectionId] = connection.copyWith(revokedAt: _now());
  });

  @override
  Future<void> undo(String actionId) => _answer(() {
    final index = _actions.indexWhere((a) => a.id == actionId);
    if (index < 0) throw const AiAccessException(AiAccessFailure.notFound);
    final action = _actions[index];
    final now = _now();
    if (!action.canUndo(now)) {
      throw const AiAccessException(AiAccessFailure.undoExpired);
    }
    _actions[index] = action.withUndone(now);
    undone.add(actionId);
  });
}
