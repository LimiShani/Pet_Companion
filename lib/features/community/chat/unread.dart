import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../auth/auth_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/dashboard_card.dart';
import '../../../services/community/data/community_models.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../community_routes.dart';
import '../community_screen.dart' show communityChatRequestProvider;
import '../community_words.dart';
import '../safety/safety_providers.dart';
import 'chat_providers.dart';
import 'private_chat_providers.dart';
import '../../../navigation/tab_pages.dart';

/// The private chats (direct and group) with messages the member has not
/// read, most unread first. Muted and closed chats, and chats with someone
/// they blocked, are left out. Topic rooms are not counted: they are busy
/// by design, and a number that never goes away teaches people to ignore
/// it.
final unreadChatsProvider = Provider<List<(PrivateChat, int)>>((ref) {
  final chats = ref.watch(privateChatsProvider).value ?? const <PrivateChat>[];
  final summaries =
      ref.watch(chatRoomSummariesProvider).value ??
      const <String, ChatRoomSummary>{};
  final blocked = ref.watch(blockedIdsProvider);
  return [
    for (final chat in chats)
      if (!chat.muted &&
          !chat.closed &&
          !(chat.directWith != null && blocked.contains(chat.directWith)))
        if ((summaries[chat.id]?.unread ?? 0) case final unread when unread > 0)
          (chat, unread),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
});

/// The number on the Community tab and Home's card.
final unreadMessagesProvider = Provider<int>(
  (ref) => ref
      .watch(unreadChatsProvider)
      .fold(0, (total, entry) => total + entry.$2),
);

/// Opens the Community tab on its Chat section.
void openChats(BuildContext context) {
  ProviderScope.containerOf(
    context,
    listen: false,
  ).read(communityChatRequestProvider.notifier).request();
  closeTabPages(context);
  GoRouter.maybeOf(context)?.go(CommunityRoutes.root);
}

/// Home's card while private messages wait: "3 new messages", who they are
/// from, and a tap to the chats. Nothing when there are none.
class UnreadMessagesCard extends ConsumerWidget {
  const UnreadMessagesCard({super.key});

  static const cardKey = Key('home-unread-messages');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadChatsProvider);
    if (unread.isEmpty) return const SizedBox.shrink();
    final l10n = context.communityL10n;
    final total = unread.fold(0, (sum, entry) => sum + entry.$2);
    final me = ref.watch(authControllerProvider.select((a) => a.value?.id));
    final names = [
      for (final (chat, _) in unread.take(3)) l10n.privateChatName(chat, me),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.cardGap),
      child: DashboardCard(
        key: cardKey,
        color: AppColors.sage,
        iconAsset: 'assets/images/icon_chat.svg',
        title: l10n.unreadTitle(total),
        onTap: () => openChats(context),
        tapLabel: l10n.unreadOpen,
        child: Text(
          names,
          style: AppText.body.copyWith(color: AppColors.ink),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
