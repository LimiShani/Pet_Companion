import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/app.dart';
import 'package:pet_companion/auth/auth_controller.dart';
import 'package:pet_companion/auth/fake_auth_repository.dart';
import 'package:pet_companion/features/budget/budget.dart';
import 'package:pet_companion/services/care/data/care_repository.dart';
import 'package:pet_companion/services/care/state/care_providers.dart';
import 'package:pet_companion/features/firstdays/firstdays.dart';
import 'package:pet_companion/features/today/today_card.dart';
import 'package:pet_companion/services/today/today_logic.dart';
import 'package:pet_companion/services/pet_records/data/fake_health_repository.dart';
import 'package:pet_companion/services/pet_records/state/health_providers.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/widgets/primary_button.dart';

/// Pumps the whole app at phone size with a zero-latency fake auth backend.
/// Lands on the login screen.
///
/// The app starts in English, as every existing test expects. Pass
/// [language] to start it in Hebrew (right to left), or [settings] to hand
/// it a store of saved choices: giving the same [MemorySettingsStore] to
/// two calls simulates closing the app and opening it again. [size] and
/// [textScale] are for layout checks on a small phone or with large text.
///
/// [now] fixes the clock of the health and care data (the sample data
/// lives around 10 June 2025) and makes their fake backends answer at
/// once, for checks of what Home's cards count (the budget's, the
/// basket's and the first 30 days' sample data too).
///
/// [overrides] are added last, for a feature's own fakes (Find a vet's
/// location, launcher and search backend).
Future<void> pumpApp(
  WidgetTester tester, {
  AppLanguage? language,
  SettingsStore? settings,
  Size size = const Size(390, 844),
  double textScale = 1,
  DateTime? now,
  FakeAuthRepository? auth,
  // The health data of the day [now]; the sample data unless given.
  FakeHealthRepository? health,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final store = settings ?? MemorySettingsStore({languageSettingKey: ?language?.code});
  await tester.pumpWidget(
    ProviderScope(
      // A fresh scope on every call, so one test can start the app twice.
      key: UniqueKey(),
      overrides: [
        authRepositoryProvider.overrideWithValue(auth ?? FakeAuthRepository(latency: Duration.zero)),
        settingsStoreProvider.overrideWithValue(store),
        if (now != null) ...[
          healthClockProvider.overrideWithValue(() => now),
          healthRepositoryProvider.overrideWithValue(
            health ?? FakeHealthRepository(latency: Duration.zero, now: () => now),
          ),
          careRepositoryProvider.overrideWithValue(FakeCareRepository(latency: Duration.zero)),
          budgetRepositoryProvider.overrideWithValue(FakeBudgetRepository(latency: Duration.zero, now: () => now)),
          firstDaysRepositoryProvider.overrideWithValue(FakeFirstDaysRepository(latency: Duration.zero)),
        ],
        ...overrides,
      ],
      child: const WeGotPetsApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Signs in with the seeded demo account from the login screen, in
/// whichever language the app is showing.
Future<void> signInAsDemo(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField).at(0), FakeAuthRepository.demoEmail);
  await tester.enterText(find.byType(TextFormField).at(1), FakeAuthRepository.demoPassword);
  await tester.tap(find.byType(PrimaryButton));
  await tester.pumpAndSettle();
}

/// Opens the line that [fold]'s rows are folded into on Home's Today card.
/// A single row is not folded: then there is no line, and nothing to do.
Future<void> openTodayFold(WidgetTester tester, TodayFold fold) async {
  final line = find.byKey(TodayCard.foldKey(fold));
  if (line.evaluate().isEmpty) return;
  // Centred: at the top of a long Home it would sit under the pinned bar.
  await Scrollable.ensureVisible(tester.element(line), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(line);
  await tester.pumpAndSettle();
}

/// Runs [body] once for English and once for Hebrew, for checks that must
/// hold in both languages and directions.
void testWidgetsInBothLanguages(
  String description,
  Future<void> Function(WidgetTester tester, AppLanguage language) body,
) {
  for (final language in [AppLanguage.english, AppLanguage.hebrew]) {
    testWidgets('$description (${language.name})', (tester) => body(tester, language));
  }
}
