import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../presentation/pets_widgets.dart';
import '../../services/ai_access/data/ai_access_models.dart';
import '../../services/ai_access/state/ai_access_providers.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_tag.dart';
import '../../widgets/empty_state.dart';
import 'ai_access_words.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/app_loader.dart';

/// One assistant's page (`/connected-ai/<id>`): the switches of what it
/// may do, what it did (with Undo for a day), and Disconnect.
class ConnectionScreen extends ConsumerStatefulWidget {
  const ConnectionScreen({super.key, required this.connectionId});

  final String connectionId;

  static const screenKey = Key('connection-screen');
  static const disconnectKey = Key('connection-disconnect');
  static Key scopeKey(AiScope scope) => Key('connection-scope-${scope.name}');
  static Key undoKey(String actionId) => Key('connection-undo-$actionId');

  @override
  ConsumerState<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends ConsumerState<ConnectionScreen> {
  bool _busy = false;

  AiAccessController get _controller => ref.read(aiAccessProvider.notifier);

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    if (_busy) return;
    final l10n = context.aiAccessL10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _busy = true);
    try {
      await action();
      if (done != null) {
        if (messenger != null) {
          showAppToastOn(messenger, done, kind: AppToastKind.success);
        }
      }
    } catch (e) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(aiAccessErrorText(l10n, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(AiConnection connection, AiScope scope, bool on) {
    final scopes = {...connection.scopes};
    if (on) {
      scopes.add(scope);
    } else {
      scopes.remove(scope);
    }
    return _run(() => _controller.setScopes(connection.id, scopes));
  }

  Future<void> _undo(AiAction action) => _run(
    () => _controller.undo(action.id),
    done: context.aiAccessL10n.undoneSnack,
  );

  Future<void> _disconnect(AiConnection connection) async {
    final l10n = context.aiAccessL10n;
    final name = connectionName(connection);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.disconnectConfirmTitle(name)),
        content: Text(l10n.disconnectConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.disconnectAction),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _run(
      () => _controller.revoke(connection.id),
      done: l10n.disconnectedSnack(name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.aiAccessL10n;
    final state = ref.watch(aiAccessProvider).value;
    final connection = state?.byId(widget.connectionId);
    if (state == null || connection == null) {
      return PetsPage(
        key: ConnectionScreen.screenKey,
        title: l10n.title,
        child: state == null
            ? const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: AppLoader()),
              )
            : EmptyState(
                icon: Icons.auto_awesome_rounded,
                title: l10n.errNotFound,
                message: '',
              ),
      );
    }

    final actions = state.actionsOf(connection.id);
    final now = ref.watch(aiAccessClockProvider)();
    final format = AppFormat.of(context);
    final active = connection.isActive;

    return PetsPage(
      key: ConnectionScreen.screenKey,
      title: connectionName(connection),
      headerBottom: active
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppTag(l10n.disconnectedTag, tone: AppTagTone.ink),
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PetsLabel(l10n.sectionScopes, topGap: 0),
          PetsCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final scope in AiScope.values)
                  SwitchListTile.adaptive(
                    key: ConnectionScreen.scopeKey(scope),
                    value: connection.has(scope),
                    onChanged: active && !_busy
                        ? (on) => _toggle(connection, scope, on)
                        : null,
                    title: Text(
                      scopeName(l10n, scope),
                      style: AppText.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: scope == AiScope.chatWrite
                        ? Text(
                            l10n.scopeChatDetail,
                            style: AppText.secondary.copyWith(
                              color: AppColors.brown,
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    contentPadding: const EdgeInsetsDirectional.fromSTEB(
                      14,
                      0,
                      8,
                      0,
                    ),
                  ),
              ],
            ),
          ),
          PetsLabel(l10n.sectionActivity),
          if (actions.isEmpty)
            PetsCard(
              child: Text(
                l10n.activityEmpty,
                style: AppText.secondary.copyWith(color: AppColors.brown),
              ),
            )
          else
            for (final action in actions) ...[
              PetsCard(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            action.summary.isEmpty
                                ? toolName(l10n, action.tool)
                                : action.summary,
                            style: AppText.cardTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${toolName(l10n, action.tool)} · '
                            '${format.dateTime(action.createdAt)}',
                            style: AppText.secondary.copyWith(
                              color: AppColors.brown,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (action.isUndone)
                      AppTag(l10n.undone, tone: AppTagTone.ink)
                    else if (action.canUndo(now))
                      TextButton(
                        key: ConnectionScreen.undoKey(action.id),
                        onPressed: _busy ? null : () => _undo(action),
                        child: Text(l10n.undo),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          if (active) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              key: ConnectionScreen.disconnectKey,
              onPressed: _busy ? null : () => _disconnect(connection),
              icon: const Icon(Icons.link_off_rounded),
              label: Text(l10n.disconnect),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.coralDark,
                side: const BorderSide(color: AppColors.coralDark, width: 2),
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
                textStyle: AppText.button(15),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
