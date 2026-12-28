import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pet_companion/features/community/chat/contact_swap.dart';
import 'package:pet_companion/features/community/community_routes.dart';
import 'package:pet_companion/services/community/data/fake_chat_repository.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/platform/contact_launcher.dart';
import 'package:pet_companion/services/community/data/contact_swap_repository.dart';
import 'package:pet_companion/widgets/app_bottom_nav.dart';

import 'community_helpers.dart';

const _chat = FakeChatRepository.mayaChatId;

CommunityHarness _withChats() => CommunityHarness(
  chat: FakeChatRepository(latency: Duration.zero, now: testClock),
);

Future<void> _go(WidgetTester tester, String location) async {
  GoRouter.of(tester.element(find.byType(AppBottomNav))).go(location);
  await tester.pumpAndSettle();
}

/// The app goes to the background and comes back: what changed elsewhere
/// loads again.
Future<void> _comeBack(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}

void main() {
  final en = lookupCommunityL10n(englishLocale);

  testWidgets(
    'I ask from the details; Maya agrees; each opens WhatsApp with the other',
    (tester) async {
      final h = await pumpCommunity(tester, harness: _withChats());
      await _go(tester, CommunityRoutes.chatDetails(_chat));
      expect(find.byKey(ContactSwapKeys.start), findsOneWidget);

      await tester.tap(find.byKey(ContactSwapKeys.start));
      await tester.pumpAndSettle();
      expect(find.text(en.swapStartBody('Maya')), findsOneWidget);
      await tester.enterText(find.byKey(ContactSwapKeys.phoneField), '050-12');
      await tester.tap(find.byKey(ContactSwapKeys.phoneDone));
      await tester.pumpAndSettle();
      expect(find.text(en.swapPhoneBad), findsOneWidget);
      expect(h.contactSwaps.swaps, isEmpty);

      await tester.enterText(
        find.byKey(ContactSwapKeys.phoneField),
        '050-123-4567',
      );
      await tester.tap(find.byKey(ContactSwapKeys.phoneDone));
      await tester.pumpAndSettle();
      expect(find.text(en.swapSent('Maya')), findsOneWidget);
      expect(h.contactSwaps.swaps[_chat]?.status, ContactSwapStatus.pending);
      expect(h.contactSwaps.phones['demo'], '+972501234567');
      expect(
        find.descendant(
          of: find.byKey(ContactSwapKeys.withdraw),
          matching: find.text(en.swapWaiting('Maya')),
        ),
        findsOneWidget,
      );

      // Maya agrees on her phone; this one sees it when the app comes back.
      h.contactSwaps.answerAs(
        'u-maya',
        _chat,
        accept: true,
        phone: '+972502222222',
      );
      await _go(tester, CommunityRoutes.chat(_chat));
      await _comeBack(tester);
      final open = find.descendant(
        of: find.byKey(ContactSwapKeys.banner),
        matching: find.byKey(ContactSwapKeys.open),
      );
      expect(open, findsOneWidget);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(h.contacts.calls.single.action, ContactAction.whatsApp);
      expect(h.contacts.calls.single.target, '+972502222222');

      // Either one stops sharing: the numbers are hidden again.
      await _go(tester, CommunityRoutes.chatDetails(_chat));
      await tester.tap(find.byKey(ContactSwapKeys.stop));
      await tester.pumpAndSettle();
      expect(find.text(en.swapStopped), findsOneWidget);
      expect(h.contactSwaps.swaps, isEmpty);
      expect(find.byKey(ContactSwapKeys.start), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the number I gave is filled in next time, never someone else\'s',
    (tester) async {
      final h = await pumpCommunity(tester, harness: _withChats());
      String offered() => tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(ContactSwapKeys.phoneField),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text;

      // Left on this phone by another account, and by an older version.
      await h.settings.write(lastContactPhoneKey('other'), '+972509999999');
      await h.settings.write('contactSwap.phone', '+972508888888');
      await _go(tester, CommunityRoutes.chatDetails(_chat));
      await tester.tap(find.byKey(ContactSwapKeys.start));
      await tester.pumpAndSettle();
      expect(offered(), isEmpty);

      await tester.enterText(
        find.byKey(ContactSwapKeys.phoneField),
        '050-123-4567',
      );
      await tester.tap(find.byKey(ContactSwapKeys.phoneDone));
      await tester.pumpAndSettle();
      expect(h.settings.read(lastContactPhoneKey('demo')), '+972501234567');

      await tester.tap(find.byKey(ContactSwapKeys.withdraw));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ContactSwapKeys.start));
      await tester.pumpAndSettle();
      expect(offered(), '+972501234567');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Maya asks: nothing is shared until I agree; Not now declines', (
    tester,
  ) async {
    final h = await pumpCommunity(tester, harness: _withChats());
    h.contactSwaps.requestAs('u-maya', _chat, '+972502222222');
    await _go(tester, CommunityRoutes.chat(_chat));
    final banner = find.byKey(ContactSwapKeys.banner);
    expect(
      find.descendant(of: banner, matching: find.text(en.swapAsked('Maya'))),
      findsOneWidget,
    );
    expect(find.byKey(ContactSwapKeys.open), findsNothing);

    await tester.tap(find.byKey(ContactSwapKeys.notNow));
    await tester.pumpAndSettle();
    expect(h.contactSwaps.swaps[_chat]?.status, ContactSwapStatus.declined);
    expect(banner, findsNothing);
    expect(h.contacts.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Maya asks and I agree with my number', (tester) async {
    final h = await pumpCommunity(tester, harness: _withChats());
    h.contactSwaps.requestAs('u-maya', _chat, '+972502222222');
    await _go(tester, CommunityRoutes.chat(_chat));
    await tester.tap(find.byKey(ContactSwapKeys.agree));
    await tester.pumpAndSettle();
    expect(find.text(en.swapAgreeTitle('Maya')), findsOneWidget);
    await tester.enterText(
      find.byKey(ContactSwapKeys.phoneField),
      '+972 50 111 1111',
    );
    await tester.tap(find.byKey(ContactSwapKeys.phoneDone));
    await tester.pumpAndSettle();
    expect(find.text(en.swapAccepted), findsWidgets);
    expect(h.contactSwaps.swaps[_chat]?.status, ContactSwapStatus.accepted);
    expect(h.contactSwaps.phones['demo'], '+972501111111');
    expect(find.byKey(ContactSwapKeys.open), findsOneWidget);
  });
}
