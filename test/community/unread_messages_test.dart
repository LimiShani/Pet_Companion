import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/features/community/chat/chat_section.dart';
import 'package:pet_companion/features/community/chat/unread.dart';
import 'package:pet_companion/services/community/data/fake_chat_repository.dart';
import 'package:pet_companion/features/care/widgets/feeding_card.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/theme/app_theme.dart';
import 'package:pet_companion/widgets/app_bottom_nav.dart';

import 'community_helpers.dart';

/// The demo account's private chats (Maya, the group walk), as in
/// private_chats_test.dart.
CommunityHarness _withChats() => CommunityHarness(
  chat: FakeChatRepository(latency: Duration.zero, now: testClock),
);

/// What the server would count: unread messages in the chats that are not
/// muted.
/// (The fake answers on a timer, which only real time runs out here.)
Future<int> _expectedUnread(WidgetTester tester, CommunityHarness h) async {
  final chats = (await tester.runAsync(
    () => h.chat.fetchPrivateChats(viewer: demoUser),
  ))!;
  final summaries = (await tester.runAsync(
    () => h.chat.fetchRoomSummaries(viewer: demoUser),
  ))!;
  var total = 0;
  for (final chat in chats) {
    if (!chat.muted && !chat.closed) total += summaries[chat.id]?.unread ?? 0;
  }
  return total;
}

Finder get _badge => find.descendant(
  of: find.byType(AppBottomNav),
  matching: find.byKey(AppBottomNav.badgeKey),
);

Future<void> _comeBack(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  final en = lookupCommunityL10n(englishLocale);
  final app = lookupAppL10n(englishLocale);

  testWidgets(
    'private messages waiting: a count on Community, a card on Home that opens the chats',
    (tester) async {
      final h = await pumpCommunity(tester, harness: _withChats());
      final expected = await _expectedUnread(tester, h);
      expect(expected, greaterThan(0), reason: 'the sample chats have news');

      expect(
        find.descendant(
          of: _badge,
          matching: find.text(expected > 9 ? '9+' : '$expected'),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(app.navNewCount(app.navCommunity, expected)),
        findsOneWidget,
        reason: 'a screen reader hears the count with the tab',
      );

      await tester.tap(
        find.descendant(
          of: find.byType(AppBottomNav),
          matching: find.text(app.navHome),
        ),
      );
      await tester.pumpAndSettle();
      final card = find.byKey(UnreadMessagesCard.cardKey);
      expect(
        find.descendant(
          of: card,
          matching: find.text(en.unreadTitle(expected)),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.textContaining('Maya')),
        findsOneWidget,
      );

      // It stands apart from the card under it.
      expect(
        tester.getTopLeft(find.byType(FeedingCard)).dy -
            tester.getBottomLeft(card).dy,
        greaterThanOrEqualTo(AppSpacing.cardGap),
      );

      // In the middle of the page: not under the header or the bar.
      final title = find.descendant(
        of: card,
        matching: find.text(en.unreadTitle(expected)),
      );
      await Scrollable.ensureVisible(tester.element(title), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(
        find.byType(ChatSection),
        findsOneWidget,
        reason: 'Community opens on its chats',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'read elsewhere or muted: the count goes when the app comes back',
    (tester) async {
      final h = await pumpCommunity(tester, harness: _withChats());
      expect(_badge, findsOneWidget);

      await tester.runAsync(() async {
        final chats = await h.chat.fetchPrivateChats(viewer: demoUser);
        for (final chat in chats) {
          if (chat.id == FakeChatRepository.mayaChatId) {
            await h.chat.markRead(viewer: demoUser, channelId: chat.id);
          } else {
            await h.chat.setPrivateChatMuted(
              viewer: demoUser,
              channelId: chat.id,
              muted: true,
            );
          }
        }
      });
      expect(await _expectedUnread(tester, h), 0);
      expect(_badge, findsOneWidget, reason: 'not loaded again yet');

      await _comeBack(tester);
      expect(_badge, findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(AppBottomNav),
          matching: find.text(app.navHome),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(UnreadMessagesCard.cardKey), findsNothing);
    },
  );
}
