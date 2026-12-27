import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_companion/features/budget/budget_screen.dart';
import 'package:pet_companion/features/budget/expense_form_screen.dart';
import 'package:pet_companion/features/care/activity_screen.dart';
import 'package:pet_companion/features/care/feeding_screen.dart';
import 'package:pet_companion/features/care/widgets/feeding_card.dart';
import 'package:pet_companion/features/basket/basket_screen.dart';
import 'package:pet_companion/features/findvet/find_vet_screen.dart';
import 'package:pet_companion/features/health/emergency/emergency_card_screen.dart';
import 'package:pet_companion/features/health/emergency/emergency_kit_screen.dart';
import 'package:pet_companion/features/health/emergency/vets_screen.dart';
import 'package:pet_companion/features/health/health_screen.dart';
import 'package:pet_companion/features/health/records/pet_documents_screen.dart';
import 'package:pet_companion/features/health/schedule/routines_screen.dart';
import 'package:pet_companion/features/home/home_screen.dart';
import 'package:pet_companion/features/household/household_routes.dart';
import 'package:pet_companion/features/household/household_screen.dart';
import 'package:pet_companion/features/pets/my_pets_screen.dart';
import 'package:pet_companion/features/pets/pet_actions.dart';
import 'package:pet_companion/features/pets/profile/pet_profile_screen.dart';
import 'package:pet_companion/features/settings/settings_routes.dart';
import 'package:pet_companion/features/settings/settings_screen.dart';
import 'package:pet_companion/features/settings/you_screen.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/models/pet.dart';
import 'package:pet_companion/navigation/tab_pages.dart';
import 'package:pet_companion/notifications/notifications.dart';
import 'package:pet_companion/state/pets_provider.dart';
import 'package:pet_companion/theme/app_fonts.dart';
import 'package:pet_companion/widgets/app_bottom_nav.dart';
import 'package:pet_companion/widgets/coral_header.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../helpers.dart';
import '../notifications/notification_test_helpers.dart';

// The bottom bar stays on every page an owner reads or browses; only
// forms, pickers and photos cover it.

final _now = DateTime(2025, 6, 10, 12);

Future<void> _loadAppFonts() async {
  Future<ByteData> read(String file) async =>
      ByteData.sublistView(File('assets/fonts/$file').readAsBytesSync());
  final nunito = FontLoader(AppFonts.latin);
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    nunito.addFont(read('Nunito-$weight.ttf'));
  }
  final fredoka = FontLoader(AppFonts.hebrew);
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    fredoka.addFont(read('Fredoka-$weight.ttf'));
  }
  await nunito.load();
  await fredoka.load();
}

void main() {
  setUpAll(_loadAppFonts);

  final bar = find.byType(AppBottomNav).hitTestable();
  final home = find.byType(HomeScreen).hitTestable();
  final health = find.byType(HealthScreen).hitTestable();

  Finder tab(AppL10n l10n, int index) => find.descendant(
    of: find.byType(AppBottomNav),
    matching: find.text([l10n.navHome, l10n.navHealth][index]),
  );
  final en = lookupAppL10n(englishLocale);

  Future<void> tapTab(WidgetTester tester, int index, [AppL10n? l10n]) async {
    await tester.tap(tab(l10n ?? en, index));
    await tester.pumpAndSettle();
  }

  final pages = <Type, void Function(BuildContext context)>{
    FeedingScreen: (c) => openFeeding(c, _kelly(c)),
    ActivityScreen: (c) => openActivity(c, _kelly(c)),
    BudgetScreen: openBudget,
    BasketScreen: openBasket,
    RoutinesScreen: (c) => openRoutines(c, _kelly(c)),
    PetDocumentsScreen: (c) => openTabPage<void>(c, (_) => PetDocumentsScreen(pet: _kelly(c))),
    VetsScreen: (c) => VetsScreen.open(c, _kelly(c)),
    EmergencyKitScreen: (c) => openEmergencyKit(c, 'kelly'),
    EmergencyCardScreen: (c) => openEmergencyCard(c, 'kelly'),
    FindVetScreen: openFindVet,
    MyPetsScreen: openMyPets,
    PetProfileScreen: (c) => openPetProfile(c, 'kelly'),
    HouseholdScreen: openHousehold,
    YouScreen: openYou,
    SettingsScreen: openSettings,
  };

  for (final language in [AppLanguage.english, AppLanguage.hebrew]) {
    testWidgets('the bar stays on every page, at 320 px (${language.name})', (tester) async {
      final l10n = lookupAppL10n(language == AppLanguage.hebrew ? hebrewLocale : englishLocale);
      await pumpApp(tester, now: _now, language: language);
      await signInAsDemo(tester);
      tester.view.physicalSize = const Size(320, 640) * 3;
      await tester.pumpAndSettle();
      await tapTab(tester, 1, l10n);
      for (final MapEntry(key: page, value: open) in pages.entries) {
        open(tester.element(find.byType(HealthScreen)));
        await tester.pumpAndSettle();
        expect(find.byType(page).hitTestable(), findsOneWidget, reason: '$page');
        expect(bar, findsOneWidget, reason: '$page');
        expect(tester.getRect(find.byType(page)).bottom, tester.getRect(bar).top, reason: '$page');
        expect(tester.takeException(), isNull, reason: '$page');
        // The open tab again: back to its first page.
        await tapTab(tester, 1, l10n);
        expect(find.byType(page), findsNothing, reason: '$page');
        expect(health, findsOneWidget, reason: '$page');
      }
    });
  }

  testWidgets('You and the budget keep the bar; a tab comes back as it was left', (tester) async {
    await pumpApp(tester, now: _now);
    await signInAsDemo(tester);
    await tester.tap(find.byType(HeaderAvatar).hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(YouScreen), findsOneWidget);
    expect(bar, findsOneWidget);
    await tester.tap(find.byKey(YouScreen.budgetKey));
    await tester.pumpAndSettle();
    final budget = find.byType(BudgetScreen).hitTestable();
    expect(budget, findsOneWidget);
    expect(bar, findsOneWidget);

    await tapTab(tester, 1);
    expect(health, findsOneWidget);
    expect(budget, findsNothing);
    await tapTab(tester, 0);
    expect(budget, findsOneWidget);

    // The phone's back button closes one page at a time, and not the app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BudgetScreen), findsNothing);
    expect(find.byType(YouScreen).hitTestable(), findsOneWidget);
    await tapTab(tester, 0);
    expect(find.byType(YouScreen), findsNothing);
    expect(home, findsOneWidget);
  });

  testWidgets('a tap on the feeding card keeps the bar; a form covers it', (tester) async {
    await pumpApp(tester, now: _now);
    await signInAsDemo(tester);
    final card = find.byType(FeedingCard);
    await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byType(FeedingScreen).hitTestable(), findsOneWidget);
    expect(bar, findsOneWidget);

    openExpenseForm(tester.element(find.byType(FeedingScreen)));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseFormScreen), findsOneWidget);
    expect(bar, findsNothing);
    // A page opened from the form is seen, not left under it in the tab.
    openBudget(tester.element(find.byType(ExpenseFormScreen)));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('a reminder and Home\'s health card show Health itself, not a page left open', (tester) async {
    final phone = FakeNotificationPlatform(currentAccess: const NotificationAccess(allowed: true, exact: true));
    await pumpAppWithNotifications(tester, phone);
    await signInAsDemo(tester);

    Future<void> leaveVetsOpen() async {
      await tapTab(tester, 1);
      final context = tester.element(find.byType(HealthScreen));
      VetsScreen.open(context, _kelly(context));
      await tester.pumpAndSettle();
      await tapTab(tester, 0);
      expect(home, findsOneWidget);
    }

    await leaveVetsOpen();
    phone.tap('health:kelly');
    await tester.pumpAndSettle();
    expect(find.byType(VetsScreen), findsNothing);
    expect(health, findsOneWidget);

    phone.tap('feeding:kelly');
    await tester.pumpAndSettle();
    expect(find.byType(FeedingScreen).hitTestable(), findsOneWidget);
    expect(bar, findsOneWidget);
    phone.tap('home');
    await tester.pumpAndSettle();
    expect(find.byType(FeedingScreen), findsNothing);
    expect(home, findsOneWidget);
  });
}

Pet _kelly(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false).read(petsProvider).firstWhere((pet) => pet.id == 'kelly');
