import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/features/ai_access/ai_access.dart';
import 'package:pet_companion/features/settings/you_screen.dart';
import 'package:pet_companion/l10n/l10n.dart';

import '../helpers.dart';

/// The day the Connected AI tests live on.
final aiNow = DateTime(2026, 10, 27, 12);

/// The demo backend at zero latency: Claude connected, ChatGPT
/// disconnected. With [seeded] false nothing is connected yet.
FakeAiAccessRepository demoAiAccess({bool seeded = true}) =>
    FakeAiAccessRepository(
      now: () => aiNow,
      latency: Duration.zero,
      seeded: seeded,
    );

void setUpAiAccessTests() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });
}

AiAccessL10n aiStrings(AppLanguage language) => lookupAiAccessL10n(
  language == AppLanguage.hebrew ? hebrewLocale : englishLocale,
);

AppL10n appStrings(AppLanguage language) => lookupAppL10n(
  language == AppLanguage.hebrew ? hebrewLocale : englishLocale,
);

/// Lets the fakes answer and every animation finish.
Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

/// Signs in as the demo account on [repository] and lands on Home.
Future<void> pumpAiHome(
  WidgetTester tester, {
  AppLanguage? language,
  FakeAiAccessRepository? repository,
}) async {
  final repo = repository ?? demoAiAccess();
  await pumpApp(
    tester,
    language: language,
    overrides: [
      aiAccessRepositoryProvider.overrideWithValue(repo),
      aiAccessClockProvider.overrideWithValue(() => aiNow),
    ],
  );
  await signInAsDemo(tester);
  await settle(tester);
}

/// Opens the You page with the header's avatar, then Connected AI.
Future<void> openConnectedAiPage(
  WidgetTester tester,
  AppLanguage language,
) async {
  await tester.tap(find.byTooltip(appStrings(language).youTitle));
  await settle(tester);
  expect(find.byKey(YouScreen.screenKey), findsOneWidget);
  await tester.ensureVisible(find.byKey(ConnectedAiMenuEntry.entryKey));
  await tester.tap(find.byKey(ConnectedAiMenuEntry.entryKey));
  await settle(tester);
  expect(find.byKey(ConnectedAiScreen.screenKey), findsOneWidget);
}
