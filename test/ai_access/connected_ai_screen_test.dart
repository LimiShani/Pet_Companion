import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/features/ai_access/ai_access.dart';
import 'package:pet_companion/widgets/coral_header.dart';
import 'package:pet_companion/widgets/with_ai_badge.dart';

import '../helpers.dart';
import 'ai_access_test_helpers.dart';

// The Connected AI page from the You page: the list, the empty state, the
// server address, a connection's switches, Undo and Disconnect, in English
// and Hebrew.

void main() {
  setUpAiAccessTests();

  Finder header(String title) =>
      find.descendant(of: find.byType(CoralHeader), matching: find.text(title));

  testWidgetsInBothLanguages(
    'the You row counts the assistants; the page lists them with their scopes',
    (tester, language) async {
      final l10n = aiStrings(language);
      await pumpAiHome(tester, language: language);
      await tester.tap(find.byTooltip(appStrings(language).youTitle));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byKey(ConnectedAiMenuEntry.entryKey),
          matching: find.text(l10n.youRowCount(1)),
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(ConnectedAiMenuEntry.entryKey));
      await tester.tap(find.byKey(ConnectedAiMenuEntry.entryKey));
      await settle(tester);

      expect(header(l10n.title), findsOneWidget);
      expect(find.text('Claude'), findsOneWidget);
      expect(find.text('ChatGPT'), findsOneWidget);
      expect(find.text(l10n.scopeRead), findsOneWidget);
      expect(find.text(l10n.scopeCare), findsOneWidget);
      expect(find.text(l10n.scopeHealth), findsOneWidget);
      expect(find.text(l10n.scopeChat), findsNothing);
      // The section label and the tag share the word in English.
      expect(find.text(l10n.disconnectedTag), findsAtLeastNWidgets(1));
      expect(find.text(l10n.emptyTitle), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsInBothLanguages(
    'without a connection: the empty state and how to connect, with Copy',
    (tester, language) async {
      final l10n = aiStrings(language);
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      await pumpAiHome(
        tester,
        language: language,
        repository: demoAiAccess(seeded: false),
      );
      await tester.tap(find.byTooltip(appStrings(language).youTitle));
      await settle(tester);
      expect(find.text(l10n.youRowLine), findsOneWidget);
      await tester.ensureVisible(find.byKey(ConnectedAiMenuEntry.entryKey));
      await tester.tap(find.byKey(ConnectedAiMenuEntry.entryKey));
      await settle(tester);

      expect(find.text(l10n.emptyTitle), findsOneWidget);
      expect(find.text(l10n.emptyMessage), findsOneWidget);
      expect(find.text(l10n.howToTitle), findsOneWidget);
      final url = tester.widget<Text>(find.byKey(ConnectedAiScreen.urlKey));
      expect(url.data, endsWith('/functions/v1/mcp'));
      await tester.ensureVisible(find.byKey(ConnectedAiScreen.copyKey));
      await tester.tap(find.byKey(ConnectedAiScreen.copyKey));
      await settle(tester);
      expect(copied, [url.data]);
      expect(find.text(l10n.copiedSnack), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsInBothLanguages(
    'a connection page: a switch changes the scopes, Undo takes an action back',
    (tester, language) async {
      final l10n = aiStrings(language);
      final repo = demoAiAccess();
      await pumpAiHome(tester, language: language, repository: repo);
      await openConnectedAiPage(tester, language);
      await tester.tap(
        find.byKey(
          ConnectedAiScreen.connectionKey(FakeAiAccessRepository.claudeId),
        ),
      );
      await settle(tester);
      expect(find.byKey(ConnectionScreen.screenKey), findsOneWidget);
      expect(header('Claude'), findsOneWidget);

      // Chat is off; switching it on reaches the backend.
      final chat = find.byKey(ConnectionScreen.scopeKey(AiScope.chatWrite));
      expect(tester.widget<SwitchListTile>(chat).value, isFalse);
      await tester.tap(chat);
      await settle(tester);
      expect(tester.widget<SwitchListTile>(chat).value, isTrue);
      final stored = (await repo.myConnections()).first;
      expect(stored.has(AiScope.chatWrite), isTrue);

      // Three actions; the two-day-old message has no Undo any more.
      expect(find.text('Evening walk'), findsOneWidget);
      expect(find.textContaining(l10n.toolCreateReminder), findsOneWidget);
      expect(find.text('See you at the park at 5'), findsOneWidget);
      expect(find.byKey(ConnectionScreen.undoKey('act-3')), findsNothing);
      await tester.ensureVisible(find.byKey(ConnectionScreen.undoKey('act-1')));
      await tester.tap(find.byKey(ConnectionScreen.undoKey('act-1')));
      await settle(tester);
      expect(repo.undone, ['act-1']);
      expect(find.byKey(ConnectionScreen.undoKey('act-1')), findsNothing);
      expect(find.text(l10n.undone), findsOneWidget);
      expect(find.text(l10n.undoneSnack), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsInBothLanguages('Disconnect asks first, then the row moves', (
    tester,
    language,
  ) async {
    final l10n = aiStrings(language);
    final repo = demoAiAccess();
    await pumpAiHome(tester, language: language, repository: repo);
    await openConnectedAiPage(tester, language);
    await tester.tap(
      find.byKey(
        ConnectedAiScreen.connectionKey(FakeAiAccessRepository.claudeId),
      ),
    );
    await settle(tester);
    await tester.ensureVisible(find.byKey(ConnectionScreen.disconnectKey));
    await tester.tap(find.byKey(ConnectionScreen.disconnectKey));
    await settle(tester);
    expect(find.text(l10n.disconnectConfirmTitle('Claude')), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, l10n.disconnectAction));
    await settle(tester);

    expect(find.text(l10n.disconnectedSnack('Claude')), findsOneWidget);
    expect(find.byKey(ConnectionScreen.disconnectKey), findsNothing);
    expect((await repo.myConnections()).every((c) => !c.isActive), isTrue);
    final chat = find.byKey(ConnectionScreen.scopeKey(AiScope.chatWrite));
    expect(tester.widget<SwitchListTile>(chat).onChanged, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgetsInBothLanguages('a failed load offers Try again', (
    tester,
    language,
  ) async {
    final l10n = aiStrings(language);
    await pumpAiHome(
      tester,
      language: language,
      repository: _FailingRepository(),
    );
    await openConnectedAiPage(tester, language);
    expect(find.text(l10n.loadFailed), findsOneWidget);
    expect(find.text(l10n.errOffline), findsOneWidget);
    expect(find.text(appStrings(language).commonTryAgain), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the badge says "with AI"', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: WithAiBadge())),
      ),
    );
    expect(find.text('with AI'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FailingRepository extends FakeAiAccessRepository {
  _FailingRepository() : super(latency: Duration.zero, seeded: false);

  @override
  Future<List<AiConnection>> myConnections() async =>
      throw const AiAccessException(AiAccessFailure.offline);
}
