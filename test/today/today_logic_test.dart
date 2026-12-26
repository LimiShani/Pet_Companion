import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/models/pet.dart';
import 'package:pet_companion/services/care/data/care_models.dart';
import 'package:pet_companion/services/household/data/household_models.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';
import 'package:pet_companion/services/pet_records/state/schedule_logic.dart';
import 'package:pet_companion/services/today/today_logic.dart';

final _day = DateTime(2025, 6, 10);
DateTime _at(int hour, [int minute = 0]) => DateTime(2025, 6, 10, hour, minute);

const _kelly = Pet(id: 'kelly', name: 'Kelly', species: PetSpecies.dog);
const _soya = Pet(id: 'soya', name: 'Soya', species: PetSpecies.dog);

CarePlanItem _item(
  String id,
  CareKind kind,
  int hour, {
  String pet = 'kelly',
  String? title,
  String? medicationId,
}) => CarePlanItem(
  id: id,
  petId: pet,
  kind: kind,
  title: title ?? id,
  time: TimeOfDay(hour: hour, minute: 0),
  medicationId: medicationId,
);

CareLog _log(
  CarePlanItem item, {
  required DateTime at,
  String? by,
  String name = '',
  CareLogStatus status = CareLogStatus.done,
}) => CareLog(
  id: 'log-${item.id}',
  petId: item.petId,
  planItemId: item.id,
  title: item.title,
  dueOn: _day,
  dueTime: item.time,
  status: status,
  doneAt: status == CareLogStatus.done ? at : null,
  loggedAt: at,
  loggedBy: by,
  loggedByName: name,
);

TodayItem _row(
  String id, {
  DateTime? time,
  bool done = false,
  String pet = 'kelly',
  TodayKind kind = TodayKind.meal,
}) {
  final item = _item(id, CareKind.feeding, time?.hour ?? 8, pet: pet);
  return TodayItem(
    id: id,
    kind: kind,
    petId: pet,
    title: id,
    time: time,
    entry: time == null
        ? null
        : ScheduleEntry(
            item: item,
            due: time,
            log: done ? _log(item, at: time) : null,
          ),
  );
}

List<String> _ids(List<TodayItem> items) => [for (final i in items) i.id];

void main() {
  group('orderToday', () {
    test('what is to do comes first by time (overdue first), then the undated rows, then what is done', () {
      final ordered = orderToday([
        _row('done-early', time: _at(7), done: true),
        _row('runs-out', kind: TodayKind.runsOut),
        _row('evening', time: _at(19)),
        _row('overdue', time: _at(8)),
        _row('essentials', kind: TodayKind.essentials),
        _row('first-days', kind: TodayKind.firstDays),
        _row('done-late', time: _at(12), done: true),
        _row('noon', time: _at(12)),
      ]);
      expect(_ids(ordered), [
        'overdue',
        'noon',
        'evening',
        'runs-out',
        'first-days',
        'essentials',
        'done-early',
        'done-late',
      ]);
    });

    test('rows at the same time go by the pets\' order, then by title', () {
      final ordered = orderToday([
        _row('b', time: _at(8), pet: 'soya'),
        _row('c', time: _at(8)),
        _row('a', time: _at(8), pet: 'soya'),
      ], petOrder: ['kelly', 'soya']);
      expect(_ids(ordered), ['c', 'a', 'b']);
    });

    test('a row is overdue once its time has passed and nobody answered it', () {
      final open = _row('open', time: _at(8));
      final done = _row('done', time: _at(8), done: true);
      expect(open.isOverdue(_at(9)), isTrue);
      expect(open.isOverdue(_at(7)), isFalse);
      expect(done.isOverdue(_at(9)), isFalse);
    });
  });

  group('todayItems', () {
    final breakfast = _item('breakfast', CareKind.feeding, 7, title: 'Breakfast');
    final walk = _item('walk', CareKind.walk, 18, title: 'Evening walk');
    final brush = _item('brush', CareKind.grooming, 10, title: 'Brush coat');
    final dose = _item(
      'dose',
      CareKind.medication,
      20,
      title: 'Joint tablets',
      medicationId: 'm',
    );
    final soyaDinner = _item('dinner', CareKind.feeding, 19, pet: 'soya', title: 'Dinner');
    final medication = Medication(
      id: 'm',
      petId: 'kelly',
      name: 'Joint tablets',
      startsOn: DateTime(2025, 5, 1),
    );

    test('every pet\'s meals, walks, routines and doses, with the usual portion on a meal', () {
      final items = todayItems(
        pets: [_kelly, _soya],
        now: _at(9),
        plans: {
          'kelly': CarePlan(
            medications: [medication],
            items: [breakfast, walk, brush, dose],
            logs: [_log(breakfast, at: _at(7, 40))],
          ),
          'soya': CarePlan(items: [soyaDinner]),
        },
        settings: {
          'kelly': const CareSettings(petId: 'kelly', kcalPer100g: 360, portionGrams: 140),
        },
      );
      expect(_ids(items), [
        'kelly:brush',
        'kelly:walk',
        'soya:dinner',
        'kelly:dose',
        'kelly:breakfast',
      ]);
      final kinds = {for (final i in items) i.id: i.kind};
      expect(kinds['kelly:brush'], TodayKind.routine);
      expect(kinds['kelly:walk'], TodayKind.walk);
      expect(kinds['kelly:dose'], TodayKind.dose);
      expect(kinds['kelly:breakfast'], TodayKind.meal);
      final done = items.last;
      expect(done.isDone, isTrue);
      expect(done.portionGrams, 140);
      expect(done.portionCalories, 504);
      expect(todayProgress(items), (done: 1, total: 5));
    });

    test('a pet without its plan yet adds nothing', () {
      final items = todayItems(
        pets: [_kelly, _soya],
        now: _at(9),
        plans: {'kelly': CarePlan(items: [breakfast])},
      );
      expect(_ids(items), ['kelly:breakfast']);
    });
  });

  group('who did it', () {
    final breakfast = _item('breakfast', CareKind.feeding, 7);
    final maya = HouseholdMember(
      userId: 'maya',
      name: 'Maya',
      role: HouseholdRole.carer,
      joinedAt: DateTime(2025, 1, 1),
    );

    test('the signed-in account, or a log that names no account, is "you"', () {
      expect(todayWhoDid(_log(breakfast, at: _at(7), by: 'me'), 'me', [maya]), (null, true));
      expect(todayWhoDid(_log(breakfast, at: _at(7), name: 'Alex'), 'me', [maya]), (null, true));
    });

    test('another member is named as the household knows them, else as stored', () {
      expect(todayWhoDid(_log(breakfast, at: _at(7), by: 'maya', name: 'M.'), 'me', [maya]), ('Maya', false));
      expect(todayWhoDid(_log(breakfast, at: _at(7), by: 'noa', name: 'Noa'), 'me', [maya]), ('Noa', false));
    });
  });

  group('undo', () {
    test('a done row can be taken back within the hour, and only by whoever logged it', () {
      final row = _row('meal', time: _at(8), done: true);
      expect(row.canUndo(_at(8, 30)), isTrue);
      expect(row.canUndo(_at(9, 1)), isFalse);
      final theirs = TodayItem(
        id: row.id,
        kind: row.kind,
        petId: row.petId,
        time: row.time,
        entry: row.entry,
        doneBy: 'Maya',
        doneByMe: false,
      );
      expect(theirs.canUndo(_at(8, 30)), isFalse);
      expect(_row('open', time: _at(8)).canUndo(_at(8, 30)), isFalse);
    });
  });

  group('todayLayout', () {
    TodayItem dose(String id, int hour, [int minute = 0]) =>
        _row(id, time: _at(hour, minute), kind: TodayKind.dose);
    List<String> fold(TodayLayout layout, TodayFold fold) => _ids(layout.folds[fold]!);

    test('four rows to do or fewer all stay in view', () {
      final layout = todayLayout([
        for (final hour in [7, 12, 18, 21]) _row('$hour', time: _at(hour)),
      ], _at(15));
      expect(_ids(layout.open), ['7', '12', '18', '21']);
      expect(fold(layout, TodayFold.earlier), isEmpty);
      expect(fold(layout, TodayFold.later), isEmpty);
    });

    test('a busy day keeps the four rows nearest to now, and folds the others by side', () {
      final layout = todayLayout([
        for (final hour in [6, 7, 8, 13, 14, 16, 17, 20, 21, 22]) _row('$hour', time: _at(hour)),
      ], _at(15));
      expect(_ids(layout.open), ['13', '14', '16', '17']);
      expect(fold(layout, TodayFold.earlier), ['6', '7', '8']);
      expect(fold(layout, TodayFold.later), ['20', '21', '22']);
    });

    test('a dose that is due or nearly due is never folded, even past four', () {
      final layout = todayLayout(
        orderToday([
          for (final hour in [6, 7, 8, 9, 10]) dose('dose-$hour', hour),
          dose('soon', 16),
          dose('evening', 20),
          _row('walk', time: _at(15)),
          _row('dinner', time: _at(19)),
        ]),
        _at(15),
      );
      expect(_ids(layout.open), ['dose-6', 'dose-7', 'dose-8', 'dose-9', 'dose-10', 'soon']);
      expect(fold(layout, TodayFold.later), ['walk', 'dinner', 'evening']);
      // The folded evening dose is the one its line names.
      expect(todayFoldPreview(TodayFold.later, layout.folds[TodayFold.later]!).id, 'evening');
    });

    test('a line is never drawn for a single row', () {
      final layout = todayLayout([
        for (final hour in [6, 13, 14, 16, 17]) _row('$hour', time: _at(hour)),
      ], _at(15));
      expect(_ids(layout.open), ['6', '13', '14', '16', '17']);
      expect(fold(layout, TodayFold.earlier), isEmpty);
    });

    test('notices and what is done have their own lines; the row just answered stays out', () {
      final items = orderToday([
        _row('walk', time: _at(18)),
        _row('runs-out', kind: TodayKind.runsOut),
        _row('essentials', kind: TodayKind.essentials),
        _row('early', time: _at(7), done: true),
        _row('late', time: _at(12), done: true),
        _row('now', time: _at(14), done: true),
      ]);
      final layout = todayLayout(items, _at(15), justDone: const ['now']);
      expect(_ids(layout.open), ['walk']);
      expect(fold(layout, TodayFold.notices), ['runs-out', 'essentials']);
      expect(fold(layout, TodayFold.done), ['early', 'late']);
      expect(layout.justDone?.id, 'now');
      expect(todayFoldPreview(TodayFold.done, layout.folds[TodayFold.done]!).id, 'late');
      // Taken back, it is open again and nothing else changes.
      final undone = todayLayout([
        for (final item in items)
          if (item.id != 'now') item,
        _row('now', time: _at(14)),
      ], _at(15), justDone: const ['now']);
      expect(undone.justDone, isNull);
      expect(_ids(undone.open), containsAll(['walk', 'now']));
    });

    test('every row of the day is somewhere, once', () {
      final items = orderToday([
        for (var hour = 5; hour < 23; hour++)
          _row('r$hour', time: _at(hour), done: hour % 5 == 0, kind: hour.isEven ? TodayKind.dose : TodayKind.meal),
        _row('runs-out', kind: TodayKind.runsOut),
      ]);
      for (var hour = 0; hour < 24; hour++) {
        final layout = todayLayout(items, _at(hour), justDone: const ['r10']);
        final placed = [
          ..._ids(layout.open),
          for (final rows in layout.folds.values) ..._ids(rows),
          ?layout.justDone?.id,
        ];
        expect(placed..sort(), _ids(items)..sort(), reason: 'at $hour');
      }
    });
  });

  group('mergeToday', () {
    TodayItem routine(
      String pet,
      String title,
      DateTime at, {
      CareKind kind = CareKind.feeding,
      bool done = false,
    }) {
      final item = _item('$pet-$title-${at.hour}', kind, at.hour, pet: pet, title: title);
      return TodayItem(
        id: item.id,
        kind: switch (kind) {
          CareKind.feeding => TodayKind.meal,
          CareKind.walk => TodayKind.walk,
          CareKind.medication => TodayKind.dose,
          _ => TodayKind.routine,
        },
        petId: pet,
        title: title,
        time: at,
        entry: ScheduleEntry(item: item, due: at, log: done ? _log(item, at: at) : null),
      );
    }

    List<List<String>> pets(List<TodayItem> rows) => [for (final row in rows) row.petIds];

    test('the same meal of several pets is one row, in the order of their times', () {
      final rows = mergeToday([
        routine('soya', 'Dinner', _at(19)),
        routine('mimi', 'dinner ', _at(19)),
        routine('kelly', 'Dinner', _at(20)),
      ]);
      expect(pets(rows), [['soya', 'mimi', 'kelly']]);
      expect(rows.single.time, _at(19));
      expect(rows.single.lastTime, _at(20));
      expect(rows.single.isTickable, isTrue);
      expect(rows.single.isDone, isFalse);
    });

    test('more than an hour apart, another name, another kind, or two of one pet stay apart', () {
      for (final other in [
        routine('kelly', 'Dinner', _at(20, 1)),
        routine('kelly', 'Supper', _at(19)),
        routine('kelly', 'Dinner', _at(19), kind: CareKind.walk),
        routine('soya', 'Dinner', _at(19, 30)),
        routine('kelly', 'Dinner', _at(19), done: true),
      ]) {
        expect(mergeToday([routine('soya', 'Dinner', _at(19)), other]), hasLength(2), reason: '${other.id} ${other.time}');
      }
      // Two routines that are both "other care" to Today, but not the same.
      expect(
        mergeToday([
          routine('soya', 'Weekly', _at(10), kind: CareKind.grooming),
          routine('kelly', 'Weekly', _at(10), kind: CareKind.cleaning),
        ]),
        hasLength(2),
      );
    });

    test('a medicine never merges, even the same one at the same time', () {
      final rows = mergeToday([
        routine('soya', 'Drops', _at(20), kind: CareKind.medication),
        routine('kelly', 'Drops', _at(20), kind: CareKind.medication),
      ]);
      expect(pets(rows), [['soya'], ['kelly']]);
    });

    test('a row being answered stays whole while its pets are saved one by one', () {
      TodayItem dinner(String pet, {bool done = false}) => routine(pet, 'Dinner', _at(19), done: done);
      final whole = mergeToday([dinner('soya'), dinner('mimi'), dinner('kelly')]).single;
      final together = [for (final member in whole.members) member.id];

      final half = todayLayout([dinner('mimi'), dinner('kelly'), dinner('soya', done: true)], _at(19), justDone: together);
      expect(half.open.single.id, whole.id);
      expect(half.open.single.petIds, ['soya', 'mimi', 'kelly']);
      expect(half.folds[TodayFold.done], isEmpty);

      final all = todayLayout([for (final p in ['soya', 'mimi', 'kelly']) dinner(p, done: true)], _at(19), justDone: together);
      expect(all.open, isEmpty);
      expect(all.justDone?.id, whole.id);
      expect(all.justDone?.isDone, isTrue);
      expect(all.folds[TodayFold.done], isEmpty);
    });

    test('a merged row takes one of the four places', () {
      final layout = todayLayout([
        for (final (hour, title) in [(16, 'Snack'), (17, 'Walk'), (18, 'Play'), (19, 'Dinner'), (21, 'Late'), (22, 'Last')])
          for (final pet in ['soya', 'mimi', 'kelly']) routine(pet, title, _at(hour)),
      ], _at(15));
      expect([for (final row in layout.open) row.title], ['Snack', 'Walk', 'Play', 'Dinner']);
      expect(layout.folds[TodayFold.later], hasLength(2));
      expect(layout.open.every((row) => row.members.length == 3), isTrue);
    });
  });
}
