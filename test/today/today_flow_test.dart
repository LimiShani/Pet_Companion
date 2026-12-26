import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/features/basket/basket_view.dart';
import 'package:pet_companion/features/care/care.dart';
import 'package:pet_companion/features/firstdays/first_days_screen.dart';
import 'package:pet_companion/features/care/widgets/activity_card.dart';
import 'package:pet_companion/features/care/widgets/feeding_card.dart';
import 'package:pet_companion/features/pets/pets.dart' show PetReminderCard;
import 'package:pet_companion/features/today/today_card.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/presentation/dashboard_card.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';
import 'package:pet_companion/services/pet_records/state/schedule_logic.dart';
import 'package:pet_companion/services/today/today_providers.dart';

import '../helpers.dart';

void main() {
  // The sample day, in the afternoon: Kelly's breakfast and morning dose
  // are logged, the evening walk, dinner and evening dose are still to do.
  final afternoon = DateTime(2025, 6, 10, 15);
  final en = lookupTodayL10n(englishLocale);

  Future<void> pumpHome(WidgetTester tester, {AppLanguage? language, List<Override> overrides = const []}) async {
    await pumpApp(tester, now: afternoon, language: language, overrides: overrides);
    await signInAsDemo(tester);
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    // Centred: at the top of a long Home it would sit under the pinned bar.
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder row(String id) => find.byKey(TodayCard.rowKey(id));
  Finder tick(String id) => find.byKey(TodayCard.tickKey(id));
  Finder inRow(String id, String text) => find.descendant(of: row(id), matching: find.text(text));
  Finder inCard(String text) => find.descendant(of: find.byKey(TodayCard.cardKey), matching: find.text(text));

  testWidgets('Today lists the day of both pets, with their names, in order', (tester) async {
    await pumpHome(tester);

    // Notices and what is done are a line each, saying what they hold.
    expect(find.descendant(of: find.byKey(TodayCard.cardKey), matching: find.byType(TodayRow)), findsNWidgets(3));
    expect(inCard(en.foldNotices(3)), findsOneWidget);
    expect(inCard(en.withPet(en.runsOutIn(3, 'Adult dry food'), 'Kelly')), findsOneWidget);
    expect(inCard(en.foldDone(2)), findsOneWidget);
    expect(
      inCard('${isolate(en.withPet('Joint tablets', 'Kelly'))} · ${isolate(en.doneBy('08:05', en.you))}'),
      findsOneWidget,
    );
    await openTodayFold(tester, TodayFold.notices);
    await openTodayFold(tester, TodayFold.done);

    expect(inCard(en.title), findsOneWidget);
    expect(inCard(en.headerDone('Tue 10 June', 2, 5)), findsOneWidget);
    expect(inRow('kelly:p-walk', en.withPet('Evening walk', 'Kelly')), findsOneWidget);
    expect(inRow('kelly:p-walk', '18:30'), findsOneWidget);
    expect(inRow('kelly:p-dinner', en.withPet('Dinner', 'Kelly')), findsOneWidget);
    expect(inRow('kelly:p-joint-pm', en.withPet('Joint tablets', 'Kelly')), findsOneWidget);
    expect(inRow('basket:b-kelly-food', en.withPet(en.runsOutIn(3, 'Adult dry food'), 'Kelly')), findsOneWidget);
    expect(inRow('firstdays:soya', en.firstDaysLine('10')), findsOneWidget);
    expect(inRow('essentials:soya', "Finish Soya's profile"), findsOneWidget);
    expect(inRow('kelly:p-breakfast', en.doneBy('07:35', en.you)), findsOneWidget);
    expect(inRow('kelly:p-joint-am', en.doneBy('08:05', en.you)), findsOneWidget);

    // To do by time, then the undated rows, then what is done.
    final order = [
      'kelly:p-walk',
      'kelly:p-dinner',
      'kelly:p-joint-pm',
      'basket:b-kelly-food',
      'firstdays:soya',
      'essentials:soya',
      'kelly:p-breakfast',
      'kelly:p-joint-am',
    ];
    for (var i = 1; i < order.length; i++) {
      expect(tester.getTopLeft(row(order[i - 1])).dy, lessThan(tester.getTopLeft(row(order[i])).dy), reason: order[i]);
    }
    // A done row is faded; every row is a comfortable tap target.
    double rowOpacity(String id) =>
        tester.widget<AnimatedOpacity>(find.descendant(of: row(id), matching: find.byType(AnimatedOpacity))).opacity;
    expect(rowOpacity('kelly:p-breakfast'), TodayRow.doneOpacity);
    expect(rowOpacity('kelly:p-walk'), 1);
    for (final id in order) {
      expect(tester.getSize(row(id)).height, greaterThanOrEqualTo(48), reason: id);
    }

    // The compact essentials reminder and the Running low card left Home.
    expect(find.byType(PetReminderCard), findsNothing);
    expect(find.text('Running low'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a meal tick logs the planned dinner as "you" with the usual portion; ticking again within the hour undoes it', (
    tester,
  ) async {
    await pumpHome(tester);
    expect(find.descendant(of: find.byType(FeedingCard), matching: find.text('504')), findsOneWidget);

    await tapVisible(tester, tick('kelly:p-dinner'));
    expect(inRow('kelly:p-dinner', en.doneBy('15:00', en.you)), findsOneWidget);
    expect(inCard(en.headerDone('Tue 10 June', 3, 5)), findsOneWidget);
    // 140 g of Kelly's food: 504 cal again.
    expect(find.descendant(of: find.byType(FeedingCard), matching: find.text('1,008')), findsOneWidget);
    // Done rows sink, but the one just ticked stays in view, under the line
    // of the others, to be taken back where it happened.
    expect(inCard(en.foldDone(2)), findsOneWidget);
    expect(
      tester.getTopLeft(row('kelly:p-dinner')).dy,
      greaterThan(tester.getTopLeft(find.byKey(TodayCard.foldKey(TodayFold.done))).dy),
    );

    await tapVisible(tester, tick('kelly:p-dinner'));
    expect(inRow('kelly:p-dinner', '19:30'), findsOneWidget);
    expect(inCard(en.headerDone('Tue 10 June', 2, 5)), findsOneWidget);
    expect(find.descendant(of: find.byType(FeedingCard), matching: find.text('504')), findsOneWidget);
  });

  testWidgets('the next tick takes the place of the last one, which folds away', (tester) async {
    await pumpHome(tester);

    await tapVisible(tester, tick('kelly:p-dinner'));
    await tapVisible(tester, tick('kelly:p-walk'));
    expect(inCard(en.foldDone(3)), findsOneWidget);
    expect(row('kelly:p-walk'), findsOneWidget);
    expect(row('kelly:p-dinner'), findsNothing);
  });

  testWidgets('a row done more than an hour ago opens its sheet instead of being undone', (tester) async {
    await pumpHome(tester);
    await openTodayFold(tester, TodayFold.done);

    await tapVisible(tester, tick('kelly:p-breakfast'));
    expect(find.text('Change a meal'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(inRow('kelly:p-breakfast', en.doneBy('07:35', en.you)), findsOneWidget);
  });

  testWidgets('a walk tick records the planned walk with its minutes', (tester) async {
    await pumpHome(tester);
    expect(find.descendant(of: find.byType(ActivityCard), matching: find.text(isolate('1/2'))), findsOneWidget);

    await tapVisible(tester, tick('kelly:p-walk'));
    expect(inRow('kelly:p-walk', en.doneBy('15:00', en.you)), findsOneWidget);
    // The morning walk's 25 minutes and this one's 30.
    expect(find.descendant(of: find.byType(ActivityCard), matching: find.text(isolate('2/2'))), findsOneWidget);
    expect(find.descendant(of: find.byType(ActivityCard), matching: find.text(isolate('55'))), findsOneWidget);
  });

  testWidgets('a dose tick records it as given now; the row body opens "Record dose"', (tester) async {
    await pumpHome(tester);

    await tapVisible(tester, find.text(en.withPet('Joint tablets', 'Kelly')).first);
    expect(find.byKey(const Key('dose-given-now')), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tapVisible(tester, tick('kelly:p-joint-pm'));
    expect(inRow('kelly:p-joint-pm', en.doneBy('15:00', en.you)), findsOneWidget);
    expect(inCard(en.headerDone('Tue 10 June', 3, 5)), findsOneWidget);
  });

  testWidgets('the meal row opens "Log a meal" on that meal', (tester) async {
    await pumpHome(tester);

    await tapVisible(tester, find.text(en.withPet('Dinner', 'Kelly')));
    expect(find.text('Log a meal'), findsOneWidget);
    final dinner = find.widgetWithText(ChoiceChip, '${isolate('Dinner')} · ${isolate('19:30')}');
    expect(tester.widget<ChoiceChip>(dinner).selected, isTrue);
    await tapVisible(tester, find.byKey(LogMealSheet.saveKey));
    expect(find.descendant(of: find.byType(FeedingCard), matching: find.text('1,008')), findsOneWidget);
    expect(inRow('kelly:p-dinner', en.doneBy('15:00', en.you)), findsOneWidget);
  });

  testWidgets('the runs-out row opens the basket, the first days row its page, the essentials row the checklist', (
    tester,
  ) async {
    await pumpHome(tester);
    await openTodayFold(tester, TodayFold.notices);

    await tapVisible(tester, row('basket:b-kelly-food'));
    expect(find.byKey(BasketView.viewKey), findsOneWidget);
    Navigator.of(tester.element(find.byKey(BasketView.viewKey)), rootNavigator: true).pop();
    await tester.pumpAndSettle();

    await tapVisible(tester, row('firstdays:soya'));
    expect(find.byKey(FirstDaysScreen.screenKey), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapVisible(tester, row('essentials:soya'));
    expect(find.text(lookupPetsL10n(englishLocale).checklistTitle('Soya')), findsOneWidget);
  });

  testWidgets('an empty day says so, and offers to set up feeding for a pet without meal times', (tester) async {
    await pumpHome(
      tester,
      overrides: [
        todayProvider.overrideWithValue(AsyncData(TodayDay(now: afternoon, items: const [], petCount: 2))),
      ],
    );
    expect(inCard(en.empty), findsOneWidget);
    expect(inCard('Tue 10 June'), findsOneWidget);
    // Kelly has meal times.
    expect(find.byKey(TodayCard.setUpKey), findsNothing);

    await tester.tap(find.text('Soya'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(TodayCard.setUpKey));
    expect(find.byKey(FeedingScreen.screenKey), findsOneWidget);
    expect(find.text('Feeding · Soya'), findsOneWidget);
  });

  testWidgets('done rows fold into one "N done" line that opens and closes', (tester) async {
    final items = [
      for (var hour = 6; hour < 12; hour++)
        () {
          final item = CarePlanItem(
            id: 'r$hour',
            petId: 'kelly',
            kind: CareKind.grooming,
            title: 'Routine $hour',
            time: TimeOfDay(hour: hour, minute: 0),
          );
          final due = DateTime(2025, 6, 10, hour);
          return TodayItem(
            id: 'kelly:r$hour',
            kind: TodayKind.routine,
            petId: 'kelly',
            title: item.title,
            time: due,
            entry: ScheduleEntry(
              item: item,
              due: due,
              log: CareLog(
                id: 'l$hour',
                petId: 'kelly',
                planItemId: item.id,
                title: item.title,
                dueOn: DateTime(2025, 6, 10),
                status: CareLogStatus.done,
                doneAt: due,
                loggedAt: due,
              ),
            ),
          );
        }(),
    ];
    await pumpHome(
      tester,
      overrides: [
        todayProvider.overrideWithValue(AsyncData(TodayDay(now: afternoon, items: items, petCount: 2))),
      ],
    );
    expect(inCard(en.headerDone('Tue 10 June', 6, 6)), findsOneWidget);
    expect(inCard(en.foldDone(6)), findsOneWidget);
    expect(row('kelly:r6'), findsNothing);

    await tapVisible(tester, find.byKey(TodayCard.foldKey(TodayFold.done)));
    for (var hour = 6; hour < 12; hour++) {
      expect(row('kelly:r$hour'), findsOneWidget);
    }
    await tapVisible(tester, find.byKey(TodayCard.foldKey(TodayFold.done)));
    expect(row('kelly:r6'), findsNothing);
  });

  testWidgets('a busy day shows four rows and folds the others by side of the day', (tester) async {
    TodayItem meal(int hour) {
      final due = DateTime(2025, 6, 10, hour);
      return TodayItem(
        id: 'kelly:m$hour',
        kind: TodayKind.meal,
        petId: 'kelly',
        title: 'Meal $hour',
        time: due,
        entry: ScheduleEntry(
          item: CarePlanItem(
            id: 'm$hour',
            petId: 'kelly',
            kind: CareKind.feeding,
            title: 'Meal $hour',
            time: TimeOfDay(hour: hour, minute: 0),
          ),
          due: due,
        ),
      );
    }

    await pumpHome(
      tester,
      overrides: [
        todayProvider.overrideWithValue(
          AsyncData(TodayDay(now: afternoon, items: [for (var h = 6; h < 23; h++) meal(h)], petCount: 1)),
        ),
      ],
    );
    final rows = find.descendant(of: find.byKey(TodayCard.cardKey), matching: find.byType(TodayRow));
    expect(rows, findsNWidgets(4));
    expect(row('kelly:m15'), findsOneWidget);
    // 6 to 12 are behind, 17 to 22 are ahead.
    final (early, late) = (find.byKey(TodayCard.foldKey(TodayFold.earlier)), find.byKey(TodayCard.foldKey(TodayFold.later)));
    expect(early, findsOneWidget);
    expect(late, findsOneWidget);
    expect(inCard(en.headerDone('Tue 10 June', 0, 17)), findsOneWidget);

    await openTodayFold(tester, TodayFold.later);
    await openTodayFold(tester, TodayFold.earlier);
    expect(rows, findsNWidgets(17));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Home cards keep their status but lose their pills; each opens its page', (tester) async {
    await pumpHome(tester);

    for (final card in [FeedingCard, ActivityCard]) {
      expect(find.descendant(of: find.byType(card), matching: find.byType(CarePillButton)), findsNothing);
      expect(find.descendant(of: find.byType(card), matching: find.byKey(DashboardCard.chevronKey)), findsOneWidget);
    }
    expect(find.text('Fed'), findsNothing);
    expect(find.text('Walk'), findsNothing);
    expect(find.text('Next feeding · 19:30'), findsOneWidget);

    await tapVisible(tester, find.byType(FeedingCard));
    expect(find.byKey(FeedingScreen.screenKey), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byType(ActivityCard));
    expect(find.byKey(ActivityScreen.screenKey), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapVisible(tester, find.text('General check'));
    expect(find.text('Schedule'), findsWidgets);
  });

  testWidgets('Today reads in Hebrew', (tester) async {
    await pumpHome(tester, language: AppLanguage.hebrew);
    final he = lookupTodayL10n(hebrewLocale);

    expect(inCard(he.title), findsOneWidget);
    expect(inCard(he.foldNotices(3)), findsOneWidget);
    expect(inCard(he.foldDone(2)), findsOneWidget);
    // Not isolated as a whole: the title and the pet keep the row's order.
    expect(inCard('${he.withPet('Joint tablets', 'Kelly')} · ${he.doneBy('08:05', he.you)}'), findsOneWidget);
    await openTodayFold(tester, TodayFold.notices);
    await openTodayFold(tester, TodayFold.done);
    expect(inRow('kelly:p-breakfast', he.doneBy('07:35', he.you)), findsOneWidget);
    expect(inRow('kelly:p-dinner', he.withPet('Dinner', 'Kelly')), findsOneWidget);
    expect(inRow('basket:b-kelly-food', he.withPet(he.runsOutIn(3, 'Adult dry food'), 'Kelly')), findsOneWidget);

    await tapVisible(tester, tick('kelly:p-dinner'));
    expect(inRow('kelly:p-dinner', he.doneBy('15:00', he.you)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
