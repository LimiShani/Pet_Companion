import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';

import 'health_test_helpers.dart';
import 'more_details_test_helpers.dart';

void main() {
  const kelly = 'kelly';
  final today = DateTime(2025, 6, 10);
  final yesterday = DateTime(2025, 6, 9);

  Future<HealthHarness> openSchedule(WidgetTester tester, {HealthHarness? harness}) async {
    final h = await pumpHealth(tester, harness: harness);
    await openSection(tester, 'Schedule');
    return h;
  }

  Future<List<CareLog>> logs(WidgetTester tester, HealthHarness h, {String petId = kelly}) =>
      real(tester, () => h.repository.fetchLogs(petId, from: DateTime(2025, 5, 1)));

  group('Schedule', () {
    testWidgets('shows today, what is coming up and what needs review', (tester) async {
      await openSchedule(tester);

      expect(find.text('Medicines today'), findsOneWidget);
      expect(find.text('· Tue, Jun 10'), findsOneWidget);

      // Meals and walks are ticked on Home, not here.
      expect(find.text('1 tablet · due 20:00'), findsOneWidget);
      expect(find.byKey(const ValueKey('today-p-walk')), findsNothing);
      expect(find.byKey(const ValueKey('today-p-dinner')), findsNothing);
      // A routine of another weekday is not due.
      expect(find.byKey(const ValueKey('today-p-brush')), findsNothing);

      // What is answered folds into one row.
      expect(find.text('Done today · 1'), findsOneWidget);
      expect(find.text('Joint tablets given 08:05'), findsOneWidget);

      // Appointments and due dates with a date badge.
      expect(find.text('Upcoming'), findsOneWidget);
      expect(find.text('General check'), findsOneWidget);
      expect(find.text('Vet visit · Thu 18:20 · Park Vet Clinic'), findsOneWidget);
      expect(find.text('Rabies booster due'), findsOneWidget);
      expect(find.text('Vaccination · date given by the vet'), findsOneWidget);
      expect(find.text('Mar 26'), findsOneWidget);

      // Nobody answered yesterday evening's reminder. It is not "missed".
      expect(find.text('Needs review'), findsOneWidget);
      expect(find.text('Mon 09.06.25 · 20:00 · no answer recorded'), findsOneWidget);
      expect(find.textContaining('missed dose'), findsNothing);
      expect(find.textContaining('Nothing is counted as missed'), findsOneWidget);
      // A question to the owner comes before the dates ahead.
      expect(
        tester.getTopLeft(find.text('Needs review')).dy,
        lessThan(tester.getTopLeft(find.text('Upcoming')).dy),
      );

      // The whole plan is one row, with a page of its own.
      expect(find.text('Medicines and routines'), findsOneWidget);
      expect(find.text('1 medicine, 4 routines'), findsOneWidget);
      expect(find.byKey(const ValueKey('medicine-m-joint')), findsNothing);
      await openRoutinesPage(tester);
      expect(find.text("Kelly's routines"), findsOneWidget);
      expect(find.text('08:00, 20:00 · Every day'), findsOneWidget);
      expect(find.text('Grooming · 10:00 · Sat'), findsOneWidget);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final order = [
        find.text('Medicines'),
        find.byKey(const ValueKey('medicine-m-joint')),
        find.text('Meals'),
        find.byKey(const ValueKey('routine-p-breakfast')),
        find.byKey(const ValueKey('routine-p-dinner')),
        find.text('Walks'),
        find.byKey(const ValueKey('routine-p-walk')),
        find.text('Other care'),
        find.byKey(const ValueKey('routine-p-brush')),
      ];
      for (var i = 1; i < order.length; i++) {
        expect(top(order[i - 1]), lessThan(top(order[i])), reason: '${order[i]}');
      }
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Upcoming'), findsOneWidget);
    });

    testWidgets('a day without medicines says where the meals and walks are', (tester) async {
      final h = HealthHarness();
      await real(tester, () => h.repository.deleteMedication('m-joint'));
      await openSchedule(tester, harness: h);
      expect(find.text('Medicines today'), findsOneWidget);
      expect(find.text('No medicines today. Meals and walks are on Home.'), findsOneWidget);
    });

    testWidgets('three dates show, and a button for the others', (tester) async {
      final h = HealthHarness();
      await real(tester, () async {
        for (var i = 1; i <= 4; i++) {
          await h.repository.saveRecord(
            HealthRecord(
              id: '',
              petId: kelly,
              kind: RecordKind.checkup,
              title: 'Visit $i',
              scheduledAt: DateTime(2025, 7, i, 9),
            ),
          );
        }
      });
      await openSchedule(tester, harness: h);
      final dates = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith('planned-'));
      expect(dates, findsNWidgets(3));
      expect(find.text('General check'), findsOneWidget);
      expect(find.text('Visit 4'), findsNothing);

      await tapVisible(tester, find.text('Show all 7'));
      expect(dates, findsNWidgets(7));
      expect(find.text('Visit 4'), findsOneWidget);
      expect(find.byKey(const Key('upcoming-show-all')), findsNothing);
    });

    testWidgets('other care is ticked with one tap and can be undone', (tester) async {
      // Saturday: Kelly's coat is brushed.
      final saturday = DateTime(2025, 6, 14);
      final h = HealthHarness()..now = DateTime(2025, 6, 14, 17, 40);
      await openSchedule(tester, harness: h);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Medicines today'), findsNothing);

      await tapVisible(tester, find.byKey(const ValueKey('tick-p-brush')));
      expect(find.byKey(const ValueKey('today-p-brush')), findsNothing);
      expect(find.text('Done today · 1'), findsOneWidget);

      bool todaysBrush(CareLog l) => l.planItemId == 'p-brush' && l.dueOn == saturday;
      var saved = (await logs(tester, h)).where(todaysBrush).single;
      expect(saved.status, CareLogStatus.done);
      expect(saved.loggedByName, 'Alex');

      await tapVisible(tester, find.byKey(const Key('done-today')));
      await tapVisible(tester, find.byKey(const ValueKey('undo-p-brush')));
      expect(find.byKey(const ValueKey('today-p-brush')), findsOneWidget);
      expect((await logs(tester, h)).where(todaysBrush), isEmpty);
    });

    testWidgets('an empty schedule offers to add something', (tester) async {
      await openSchedule(tester);
      await switchPet(tester, 'Soya');

      expect(find.text('Nothing scheduled yet'), findsOneWidget);
      // Its one action opens the tab's Add sheet.
      await tapVisible(tester, find.text('Add to the schedule'));
      expect(find.text('Add to Health'), findsOneWidget);
      expect(find.text('Record'), findsOneWidget);
      expect(find.text('Appointment or due date'), findsNothing);
      expect(find.text('Medicine'), findsOneWidget);
      expect(find.text('Care routine'), findsOneWidget);
    });

    testWidgets('an upcoming appointment opens, and is marked as done', (tester) async {
      final h = await openSchedule(tester);

      await tapVisible(tester, find.byKey(const ValueKey('planned-r-check')));
      expect(find.text('Planned for'), findsOneWidget);
      expect(find.text('12.06.25 · 18:20'), findsOneWidget);
      expect(find.text('Yearly check at the vet. Bring the vaccination booklet.'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('record-mark-done')));
      expect(find.text('Planned for'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('planned-r-check')), findsNothing);
      final record = (await real(tester, () => h.repository.fetchRecords(kelly))).firstWhere((r) => r.id == 'r-check');
      // Marked before its planned time: done now.
      expect(record.doneAt, fixedNow);
    });

    testWidgets('an appointment whose day passed waits for an answer', (tester) async {
      final h = HealthHarness()..now = DateTime(2025, 6, 13, 9);
      await openSchedule(tester, harness: h);

      expect(find.byKey(const ValueKey('planned-r-check')), findsNothing);
      expect(find.text('Thu 12.06.25 · 18:20 · not marked as done'), findsOneWidget);

      await tapVisible(tester, find.byKey(const ValueKey('review-done-r-check')));
      expect(find.byKey(const ValueKey('review-record-r-check')), findsNothing);
      final record = (await real(tester, () => h.repository.fetchRecords(kelly))).firstWhere((r) => r.id == 'r-check');
      expect(record.doneAt, DateTime(2025, 6, 12, 18, 20));

      await openSection(tester, 'Records');
      expect(find.text('General check'), findsOneWidget);
    });
  });

  group('Record dose', () {
    testWidgets('records a dose given now, with a note and who logged it', (tester) async {
      final h = await openSchedule(tester);

      await tapVisible(tester, find.byKey(const ValueKey('record-p-joint-pm')));
      expect(find.text('Joint tablets 50 mg'), findsWidgets);
      expect(find.text('Reminder for today · 20:00'), findsOneWidget);
      // The vet's instructions, exactly as typed.
      expect(find.text("Vet's instructions: 1 tablet by mouth, twice a day with food."), findsOneWidget);
      expect(find.text('Given now · 17:40'), findsOneWidget);
      expect(find.textContaining('Saved as logged by Alex'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('dose-note')), 'Hidden in cheese');
      await tapVisible(tester, find.byKey(const Key('dose-given-now')));

      expect(find.byKey(const ValueKey('today-p-joint-pm')), findsNothing);
      expect(find.text('Done today · 2'), findsOneWidget);
      final saved = (await logs(tester, h)).where((l) => l.planItemId == 'p-joint-pm' && l.dueOn == today).single;
      expect(saved.status, CareLogStatus.done);
      expect(saved.doneAt, fixedNow);
      expect(saved.note, 'Hidden in cheese');
      expect(saved.loggedByName, 'Alex');
      expect(saved.medicationId, 'm-joint');
    });

    testWidgets('a time that is still ahead cannot be recorded as given', (tester) async {
      final h = await openSchedule(tester);
      await tapVisible(tester, find.byKey(const ValueKey('record-p-joint-pm')));

      await tapVisible(tester, find.byKey(const Key('dose-given-other')));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('That time is still ahead. Record the dose once it is given.'), findsOneWidget);
      expect((await logs(tester, h)).where((l) => l.planItemId == 'p-joint-pm' && l.dueOn == today), isEmpty);

      await tapVisible(tester, find.byKey(const Key('dose-not-given')));
      final saved = (await logs(tester, h)).where((l) => l.planItemId == 'p-joint-pm' && l.dueOn == today).single;
      expect(saved.status, CareLogStatus.skipped);
      expect(saved.doneAt, isNull);
    });

    testWidgets('a reminder needing review takes Given, Not given or Not sure', (tester) async {
      final h = await openSchedule(tester);
      const tag = 'p-joint-pm-09.06.25';

      await tapVisible(tester, find.byKey(const ValueKey('review-not-sure-$tag')));
      expect(find.text('Needs review'), findsNothing);
      var saved = (await logs(tester, h)).where((l) => l.planItemId == 'p-joint-pm' && l.dueOn == yesterday).single;
      // "Not sure" stops the question without claiming anything about the dose.
      expect(saved.status, CareLogStatus.unknown);
      expect(saved.doneAt, isNull);
    });

    testWidgets('a past reminder can be answered with the time it was given', (tester) async {
      final h = await openSchedule(tester);

      // The row itself (not one of its three buttons) opens the full sheet.
      await tapVisible(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('review-p-joint-pm-09.06.25')),
          matching: find.text('Joint tablets'),
        ),
      );
      expect(find.text('Reminder for yesterday · 20:00'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('dose-given-other')));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Needs review'), findsNothing);
      final saved = (await logs(tester, h)).where((l) => l.planItemId == 'p-joint-pm' && l.dueOn == yesterday).single;
      expect(saved.status, CareLogStatus.done);
      expect(saved.doneAt, DateTime(2025, 6, 9, 20));
      expect(saved.loggedAt, fixedNow);
    });

    testWidgets('the Overview leads with the next dose and records it', (tester) async {
      final h = HealthHarness()..now = DateTime(2025, 6, 10, 19, 45);
      await pumpHealth(tester, harness: h);

      expect(find.text('Today · 20:00'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('overview-record-dose')));
      await tapVisible(tester, find.byKey(const Key('dose-given-now')));

      final saved = (await logs(tester, h)).where((l) => l.planItemId == 'p-joint-pm' && l.dueOn == today).single;
      expect(saved.doneAt, DateTime(2025, 6, 10, 19, 45));
      expect(find.byKey(const Key('overview-record-dose')), findsNothing);
    });
  });

  group('Medicines', () {
    const folded = ['medicine-strength', 'route-By mouth', 'medicine-end', 'medicine-prescribed-by'];

    testWidgets('a new medicine shows the short set, and More details the rest', (tester) async {
      await openSchedule(tester);
      await tapVisible(tester, find.byKey(const Key('add-fab')));
      await tapVisible(tester, find.byKey(const ValueKey('add-medicine')));
      for (final key in ['medicine-name', 'medicine-dose', 'medicine-frequency', 'medicine-start', 'medicine-add-time']) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      for (final key in folded) {
        expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
      }
      expect(find.text('How it is given'), findsNothing);

      await tapVisible(tester, find.text('More details'));
      for (final key in folded) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      }
      expect(find.text('Fewer details'), findsOneWidget);
    });

    testWidgets('editing a medicine with a strength opens More details', (tester) async {
      await openSchedule(tester);
      await openRoutinesPage(tester);
      await tapVisible(tester, find.byKey(const ValueKey('medicine-m-joint')));
      expect(find.text('Fewer details'), findsOneWidget);
      expect(find.byKey(const Key('medicine-strength')), findsOneWidget);
      // The dose log stays below, whatever the fold.
      expect(find.text('Dose log'), findsOneWidget);
      await tapVisible(tester, find.text('Fewer details'));
      expect(find.text('Dose log'), findsOneWidget);
    });

    testWidgets('a last day before the first day opens More details', (tester) async {
      await openSchedule(tester);
      await tapVisible(tester, find.byKey(const Key('add-fab')));
      await tapVisible(tester, find.byKey(const ValueKey('add-medicine')));
      await tester.enterText(find.byKey(const Key('medicine-name')), 'Ear drops');
      // The last day today, with the fold closed again; then the first
      // day moves to the 12th.
      await tapVisible(tester, find.text('More details'));
      await tapVisible(tester, find.byKey(const Key('medicine-end')));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Fewer details'));
      await tapVisible(tester, find.byKey(const Key('medicine-start')));
      await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('12')));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.text('Save medicine'));
      expect(find.text('New medicine'), findsOneWidget);
      expect(find.text('The last day should not be before the first day.'), findsOneWidget);
      expect(find.text('Fewer details'), findsOneWidget);
      expect(find.byKey(const Key('medicine-end')), findsOneWidget);
    });

    testWidgets('a medicine is added with its instructions and a reminder time', (tester) async {
      final h = await openSchedule(tester);
      await tapVisible(tester, find.byKey(const Key('add-fab')));
      await tapVisible(tester, find.byKey(const ValueKey('add-medicine')));
      expect(find.text('New medicine'), findsOneWidget);

      // Only the name is required.
      await tapVisible(tester, find.text('Save medicine'));
      expect(find.text('Enter the name of the medicine.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('medicine-name')), 'Ear drops');
      await tester.enterText(find.byKey(const Key('medicine-dose')), '3 drops');
      await openMoreDetails(tester);
      await tapVisible(tester, find.byKey(const ValueKey('route-In the ear')));
      await tester.enterText(find.byKey(const Key('medicine-frequency')), 'Once a day for ten days');
      expect(find.text('No reminder times: a medicine given only when needed.'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('medicine-add-time')));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('time-08:00')), findsOneWidget);
      expect(find.text('Every day'), findsOneWidget);

      await tapVisible(tester, find.text('Save medicine'));
      expect(find.text('New medicine'), findsNothing);
      // Its reminder of this morning is open, waiting for an answer.
      expect(find.text('3 drops · due 08:00'), findsOneWidget);
      await openRoutinesPage(tester);
      expect(find.text('3 drops in the ear, once a day for ten days'), findsOneWidget);
      expect(find.text('08:00 · Every day'), findsOneWidget);

      final medications = await real(tester, () => h.repository.fetchMedications(kelly));
      final saved = medications.firstWhere((m) => m.name == 'Ear drops');
      expect(saved.route, 'In the ear');
      expect(saved.startsOn, today);
      final items = await real(tester, () => h.repository.fetchPlanItems(kelly));
      final reminder = items.where((i) => i.medicationId == saved.id).single;
      expect(reminder.time, const TimeOfDay(hour: 8, minute: 0));
      // Reminders count from the day they are set up: nothing to review.
      expect(reminder.startsOn, today);
      // The reminder hook received the new plan.
      expect(h.scheduler.last.items.map((i) => i.id), contains(reminder.id));
    });

    testWidgets('a medicine without reminder times is recorded when needed', (tester) async {
      final h = await openSchedule(tester);
      await tapVisible(tester, find.byKey(const Key('add-fab')));
      await tapVisible(tester, find.byKey(const ValueKey('add-medicine')));
      await tester.enterText(find.byKey(const Key('medicine-name')), 'Calming drops');
      await tapVisible(tester, find.text('Save medicine'));

      await openRoutinesPage(tester);
      expect(find.text('Only when needed'), findsOneWidget);
      final saved = (await real(
        tester,
        () => h.repository.fetchMedications(kelly),
      )).firstWhere((m) => m.name == 'Calming drops');
      await tapVisible(tester, find.byKey(ValueKey('record-as-needed-${saved.id}')));
      expect(find.text('Given when needed · Kelly'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('dose-given-now')));

      final log = (await logs(tester, h)).where((l) => l.medicationId == saved.id).single;
      expect(log.planItemId, isNull);
      expect(log.status, CareLogStatus.done);
      expect(log.doneAt, fixedNow);
    });

    testWidgets('editing a medicine shows its dose log and changes its reminders', (tester) async {
      final h = await openSchedule(tester);
      await openRoutinesPage(tester);
      await tapVisible(tester, find.byKey(const ValueKey('medicine-m-joint')));

      expect(find.text('Edit medicine'), findsOneWidget);
      expect(find.text('Dose log'), findsOneWidget);
      expect(find.text('Given 08:05'), findsWidgets);
      expect(find.text('10.06.25 · reminder 08:00 · logged by Alex'), findsOneWidget);
      expect(find.byKey(const ValueKey('time-08:00')), findsOneWidget);
      expect(find.byKey(const ValueKey('time-20:00')), findsOneWidget);

      // Remove the evening reminder.
      await tester.ensureVisible(find.byKey(const ValueKey('time-20:00')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove 20:00'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('medicine-frequency')), 'Once a day with food');
      await tapVisible(tester, find.text('Save medicine'));

      expect(find.text('Edit medicine'), findsNothing);
      expect(find.text('08:00 · Every day'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('today-p-joint-pm')), findsNothing);
      final items = await real(tester, () => h.repository.fetchPlanItems(kelly));
      expect(items.where((i) => i.medicationId == 'm-joint').map((i) => i.id), ['p-joint-am']);
    });

    testWidgets('a medicine is deleted only after a confirmation', (tester) async {
      final h = await openSchedule(tester);
      await openRoutinesPage(tester);
      await tapVisible(tester, find.byKey(const ValueKey('medicine-m-joint')));

      await tester.tap(find.byTooltip('Delete medicine'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this medicine?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Edit medicine'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete medicine'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Edit medicine'), findsNothing);
      expect(find.byKey(const ValueKey('medicine-m-joint')), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Upcoming'), findsOneWidget);
      expect(find.text('Needs review'), findsNothing);
      expect(await real(tester, () => h.repository.fetchMedications(kelly)), isEmpty);
      final items = await real(tester, () => h.repository.fetchPlanItems(kelly));
      expect(items.where((i) => i.isMedication), isEmpty);
    });
  });

  group('Routines', () {
    testWidgets('a routine is added with a kind, a time and days', (tester) async {
      final h = await openSchedule(tester);
      await tapVisible(tester, find.byKey(const Key('add-fab')));
      await tapVisible(tester, find.byKey(const ValueKey('add-routine')));
      expect(find.text('New routine'), findsOneWidget);

      await tapVisible(tester, find.text('Save routine'));
      expect(find.text('Give the routine a title.'), findsOneWidget);

      // The title follows the kind until the owner types one.
      await tapVisible(tester, find.byKey(const ValueKey('routine-kind-walk')));
      expect(find.widgetWithText(TextFormField, 'Walk'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('routine-title')), 'Morning walk');

      await tapVisible(tester, find.byKey(const Key('routine-time')));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      // Weekdays only. The week is the owner's (Settings); unless they chose
      // another one it is the Israeli week: Sunday to Thursday.
      await tapVisible(tester, find.byKey(const ValueKey('day-5')));
      await tapVisible(tester, find.byKey(const ValueKey('day-6')));
      expect(find.text('Weekdays'), findsOneWidget);

      await tapVisible(tester, find.text('Save routine'));
      expect(find.text('New routine'), findsNothing);
      // A routine nobody ticked never needs review.
      expect(find.text('Needs review'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Morning walk.*no answer')), findsNothing);
      await openRoutinesPage(tester);
      expect(find.text('08:00 · Weekdays'), findsOneWidget);

      final items = await real(tester, () => h.repository.fetchPlanItems(kelly));
      final saved = items.firstWhere((i) => i.title == 'Morning walk');
      expect(saved.kind, CareKind.walk);
      expect(saved.days, {1, 2, 3, 4, 7});
      expect(saved.active, isTrue);
    });

    testWidgets('a routine can be paused and deleted', (tester) async {
      final h = await openSchedule(tester);
      await openRoutinesPage(tester);
      await tapVisible(tester, find.byKey(const ValueKey('routine-p-dinner')));
      expect(find.text('Edit routine'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('routine-active')));
      expect(find.text('Paused: kept here, but not due'), findsOneWidget);
      await tapVisible(tester, find.text('Save routine'));

      expect(find.text('Paused'), findsOneWidget);
      // A paused routine is not handed to the reminder hook.
      expect(h.scheduler.last.items.map((i) => i.id), isNot(contains('p-dinner')));

      await tapVisible(tester, find.byKey(const ValueKey('routine-p-dinner')));
      await tester.tap(find.byTooltip('Delete routine'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this routine?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('routine-p-dinner')), findsNothing);
      final items = await real(tester, () => h.repository.fetchPlanItems(kelly));
      expect(items.map((i) => i.id), isNot(contains('p-dinner')));
    });
  });
}
