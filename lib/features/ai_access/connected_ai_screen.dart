import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../presentation/pets_widgets.dart';
import '../../services/ai_access/data/ai_access_models.dart';
import '../../services/ai_access/state/ai_access_providers.dart';
import '../../theme/app_area.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_tag.dart';
import '../../widgets/area_disc.dart';
import '../../widgets/empty_state.dart';
import 'ai_access_routes.dart';
import 'ai_access_words.dart';
import '../../widgets/app_loader.dart';

/// The Connected AI page (`/connected-ai`), from the You page: the
/// assistants the account let in, with what each may do, the ones it
/// disconnected, and how to connect one (the server address to give it).
class ConnectedAiScreen extends ConsumerWidget {
  const ConnectedAiScreen({super.key});

  static const screenKey = Key('connected-ai-screen');
  static const copyKey = Key('connected-ai-copy');
  static const urlKey = Key('connected-ai-url');
  static Key connectionKey(String id) => Key('connected-ai-connection-$id');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.aiAccessL10n;
    final loaded = ref.watch(aiAccessProvider);
    final state = loaded.value;

    if (state == null) {
      return PetsPage(
        key: screenKey,
        title: l10n.title,
        child: loaded.hasError
            ? EmptyState(
                icon: Icons.auto_awesome_rounded,
                title: l10n.loadFailed,
                message: aiAccessErrorText(l10n, loaded.error ?? ''),
                actionLabel: context.l10n.commonTryAgain,
                onAction: () => ref.read(aiAccessProvider.notifier).refresh(),
              )
            : const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: AppLoader()),
              ),
      );
    }

    final active = state.active;
    final revoked = state.revoked;
    return PetsPage(
      key: screenKey,
      title: l10n.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (active.isEmpty)
            EmptyState(
              icon: Icons.auto_awesome_rounded,
              title: l10n.emptyTitle,
              message: l10n.emptyMessage,
            )
          else ...[
            PetsLabel(l10n.sectionAssistants, topGap: 0),
            for (final connection in active) ...[
              _ConnectionCard(connection: connection),
              const SizedBox(height: 8),
            ],
          ],
          const _HowToConnect(),
          if (revoked.isNotEmpty) ...[
            PetsLabel(l10n.sectionDisconnected),
            for (final connection in revoked) ...[
              _ConnectionCard(connection: connection),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

/// One assistant: its name, when it was connected and last used, and its
/// scopes as tags. Opens its page.
class _ConnectionCard extends ConsumerWidget {
  const _ConnectionCard({required this.connection});

  final AiConnection connection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.aiAccessL10n;
    final format = AppFormat.of(context);
    final lastUsed = connection.lastUsedAt;
    final revokedAt = connection.revokedAt;
    final line = revokedAt != null
        ? l10n.disconnectedOn(format.date(revokedAt))
        : '${l10n.connectedOn(format.date(connection.createdAt))} · '
              '${lastUsed == null ? l10n.neverUsed : l10n.lastUsed(format.date(lastUsed))}';
    return PetsCard(
      key: ConnectedAiScreen.connectionKey(connection.id),
      onTap: () => openConnection(context, connection.id),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AreaDisc(Icons.auto_awesome_rounded, area: AppArea.you),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  connectionName(connection),
                  style: AppText.cardTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  line,
                  style: AppText.secondary.copyWith(color: AppColors.brown),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (revokedAt != null)
                      AppTag(l10n.disconnectedTag, tone: AppTagTone.ink)
                    else
                      for (final scope in AiScope.values)
                        if (connection.has(scope))
                          AppTag(
                            scopeName(l10n, scope),
                            tone: scope == AiScope.chatWrite
                                ? AppTagTone.peach
                                : AppTagTone.sage,
                          ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          const AppIcon(Icons.chevron_right_rounded, color: AppColors.brown),
        ],
      ),
    );
  }
}

/// The server address with a Copy button and the three short recipes.
class _HowToConnect extends ConsumerWidget {
  const _HowToConnect();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.aiAccessL10n;
    final url = ref.watch(aiServerUrlProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PetsLabel(l10n.howToTitle),
        PetsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.howToIntro,
                style: AppText.secondary.copyWith(color: AppColors.brown),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.serverUrlLabel,
                style: AppText.label.copyWith(color: AppColors.brown),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.fieldRadius,
                        ),
                      ),
                      child: Text(
                        url,
                        key: ConnectedAiScreen.urlKey,
                        style: AppText.secondary,
                        textDirection: TextDirection.ltr,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: ConnectedAiScreen.copyKey,
                    tooltip: l10n.copy,
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      await Clipboard.setData(ClipboardData(text: url));
                      messenger
                        ?..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(content: Text(l10n.copiedSnack)),
                        );
                    },
                    icon: const Icon(
                      Icons.copy_rounded,
                      color: AppColors.coralDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (final step in [
                l10n.stepClaudeAi,
                l10n.stepClaudeCode,
                l10n.stepChatGpt,
              ])
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsetsDirectional.only(top: 4, end: 8),
                        child: AppIcon(
                          Icons.circle,
                          size: 6,
                          color: AppColors.brown,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          step,
                          style: AppText.secondary.copyWith(
                            color: AppColors.brown,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
