import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../access/access_provider.dart';
import '../../../auth/auth_controller.dart';
import '../../../config/app_config.dart';
import '../data/ai_access_models.dart';
import '../data/ai_access_repository.dart';
import '../data/fake_ai_access_repository.dart';
import '../data/supabase_ai_access_repository.dart';

/// Who may connect an assistant (`0039_ai_access.sql`).
abstract final class AiAccessCapabilities {
  static const connect = 'ai.connect';
}

/// The clock of "Undo until" and "last used". Tests fix it.
final aiAccessClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final aiAccessRepositoryProvider = Provider<AiAccessRepository>(
  (ref) => AppConfig.hasSupabase
      ? SupabaseAiAccessRepository(sb.Supabase.instance.client)
      : FakeAiAccessRepository(now: ref.watch(aiAccessClockProvider)),
);

/// The address an assistant connects to: the project's `mcp` Edge
/// Function, or a stand-in in demo mode.
final aiServerUrlProvider = Provider<String>(
  (ref) => AppConfig.hasSupabase
      ? '${AppConfig.supabaseUrl}/functions/v1/mcp'
      : 'https://demo.wegotpets.app/functions/v1/mcp',
);

/// The connections and what they did, loaded together.
class AiAccessState {
  const AiAccessState({this.connections = const [], this.actions = const []});

  final List<AiConnection> connections;
  final List<AiAction> actions;

  List<AiConnection> get active => [
    for (final connection in connections)
      if (connection.isActive) connection,
  ];

  List<AiConnection> get revoked => [
    for (final connection in connections)
      if (!connection.isActive) connection,
  ];

  AiConnection? byId(String id) {
    for (final connection in connections) {
      if (connection.id == id) return connection;
    }
    return null;
  }

  List<AiAction> actionsOf(String connectionId) => [
    for (final action in actions)
      if (action.connectionId == connectionId) action,
  ];
}

/// The signed-in account's Connected AI page; empty when signed out or
/// without [AiAccessCapabilities.connect]. Every change goes through here
/// and loads the lists again.
class AiAccessController extends AsyncNotifier<AiAccessState> {
  @override
  Future<AiAccessState> build() async {
    final user = ref.watch(authControllerProvider.select((a) => a.value?.id));
    final allowed = ref.watch(capabilityProvider(AiAccessCapabilities.connect));
    if (user == null || !allowed) return const AiAccessState();
    return _load();
  }

  AiAccessRepository get _repo => ref.read(aiAccessRepositoryProvider);

  Future<AiAccessState> _load() async {
    final connections = await _repo.myConnections();
    final actions = await _repo.myActions();
    return AiAccessState(connections: connections, actions: actions);
  }

  Future<void> _reload() async {
    final loaded = await _load();
    if (ref.mounted) state = AsyncData(loaded);
  }

  /// Loads everything again (pull to refresh, "Try again").
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }

  Future<void> setScopes(String connectionId, Set<AiScope> scopes) async {
    await _repo.setScopes(connectionId, scopes);
    await _reload();
  }

  Future<void> revoke(String connectionId) async {
    await _repo.revoke(connectionId);
    await _reload();
  }

  Future<void> undo(String actionId) async {
    await _repo.undo(actionId);
    await _reload();
  }
}

final aiAccessProvider =
    AsyncNotifierProvider<AiAccessController, AiAccessState>(
      AiAccessController.new,
    );
