import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/notifications/notifications.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';
import 'package:pet_companion/services/pet_records/data/reminder_scheduler.dart';

import 'notification_test_helpers.dart';

// The same meal or walk of several pets rings once: what joins, the words,
// "Done" for every pet, and what happens to a joined notification when one
// pet is answered, turned off, gone or not loaded yet.

final _en = lookupNotificationsL10n(englishLocale);
final _he = lookupNotificationsL10n(hebrewLocale);

/// Saturday 3 October 2026, noon.
final _noon = DateTime(2026, 10, 3, 12);
DateTime _at(int hour, [int minute = 0, int day = 3]) => DateTime(2026, 10, day, hour, minute);

const _soya = 'health:soya';
const _kelly = 'health:kelly';
const _mimi = 'health:mimi';

PlannedNotification _n(
  String pet,
  String routine,
  DateTime at, {
  NotificationKind kind = NotificationKind.meal,
  bool joins = true,
}) => PlannedNotification(
  key: 'item:$pet-$routine@${at.day}',
  kind: kind,
  at: at,
  title: 'WeGotPets · $pet',
  body: routine,
  payload: 'feeding:${pet.toLowerCase()}',
  join: joins ? JoinAs(pet: pet, routine: routine) : null,
  done: CareDone(
    petId: pet.toLowerCase(),
    itemId: '$pet-$routine',
    kind: CareDoneKind.meal,
    dueOn: DateTime(at.year, at.month, at.day),
    dueMinutes: at.hour * 60 + at.minute,
  ),
);

void main() {
  late FakeNotificationPlatform phone;
  late DateTime now;

  LocalNotificationSink sinkOn(FakeNotificationPlatform phone, {NotificationsL10n? l10n}) => LocalNotificationSink(
    phone,
    now: () => now,
    chrome: notificationChromeOf(l10n ?? _en),
  );

  List<ScheduledNotification> waiting() => phone.scheduled.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  List<String> titles() => [for (final n in waiting()) n.title];

  setUp(() {
    phone = FakeNotificationPlatform();
    now = _noon;
  });

  group('what joins', () {
    test('the same meal of three pets rings once, at the first one\'s time', () async {
      final sink = sinkOn(phone);
      await sink.syncGroup(_kelly, [_n('Kelly', 'Dinner', _at(19, 30))]);
      await sink.syncGroup(_soya, [_n('Soya', 'Dinner', _at(19))]);
      await sink.syncGroup(_mimi, [_n('Mimi', ' dinner', _at(19))]);

      final n = waiting().single;
      expect(n.at, _at(19));
      expect(n.title, 'Dinner for Soya, Mimi and Kelly');
      expect(n.body, "Kelly's is at 19:30");
      expect(n.target, homeTarget);
      expect(n.doneLabel, 'All done');
      expect(n.hasDone, isTrue);
      expect(n.group, _soya);
    });

    test('30 minutes join, 31 do not, and the window does not chain', () async {
      final sink = sinkOn(phone);
      await sink.syncGroup(_soya, [_n('Soya', 'Walk', _at(18), kind: NotificationKind.walk)]);
      await sink.syncGroup(_kelly, [_n('Kelly', 'Walk', _at(18, 30), kind: NotificationKind.walk)]);
      await sink.syncGroup(_mimi, [_n('Mimi', 'Walk', _at(18, 31), kind: NotificationKind.walk)]);
      expect(titles(), ['Walk for Soya and Kelly', 'WeGotPets · Mimi']);
    });

    test('another name, another kind, or two of one pet stay apart', () async {
      final sink = sinkOn(phone);
      await sink.syncGroup(_soya, [
        _n('Soya', 'Dinner', _at(19)),
        _n('Soya', 'Dinner', _at(19, 10, 3)).withKey('second'),
      ]);
      await sink.syncGroup(_kelly, [_n('Kelly', 'Supper', _at(19))]);
      await sink.syncGroup(_mimi, [_n('Mimi', 'Dinner', _at(19), kind: NotificationKind.walk)]);
      expect(waiting(), hasLength(4));
      expect(waiting().every((n) => n.parts.isEmpty), isTrue);
    });

    test('a medicine never joins, whatever its name and time', () {
      CarePlanItem item(String pet, CareKind kind, String title) => CarePlanItem(
        id: '$pet-$title',
        petId: pet,
        kind: kind,
        title: title,
        time: const TimeOfDay(hour: 19, minute: 0),
        medicationId: kind == CareKind.medication ? 'm' : null,
      );
      List<PlannedNotification> plan(String pet) => planReminders(
        ReminderPlan(
          petId: pet,
          petName: pet,
          items: [item(pet, CareKind.medication, 'Drops'), item(pet, CareKind.feeding, 'Dinner')],
        ),
        now: _noon,
        l10n: _en,
        days: 1,
      );
      expect({for (final n in plan('Soya')) n.kind: n.join?.routine}, {
        NotificationKind.medicine: null,
        NotificationKind.meal: 'Dinner',
      });
      final sets = joinReminders([
        for (final pet in ['Soya', 'Kelly'])
          for (final n in plan(pet)) JoinedPart('health:$pet', n),
      ]);
      expect([for (final set in sets) set.length]..sort(), [1, 1, 2]);
    });
  });

  test('all at the same time: no list of times; in Hebrew the words are whole', () async {
    final sink = sinkOn(phone, l10n: _he);
    await sink.syncGroup(_kelly, [_n('Kelly', 'ארוחת ערב', _at(19)), _n('Kelly', 'טיול', _at(17, 30))]);
    await sink.syncGroup(_soya, [_n('Soya', 'ארוחת ערב', _at(19)), _n('Soya', 'טיול', _at(17))]);
    final [walk, dinner] = waiting();
    expect(dinner.title, _he.joinedTitle('ארוחת ערב', 'Kelly', 'Soya'));
    expect(dinner.body, 'הגיע הזמן');
    expect(walk.body, _he.joinedLater('Kelly', '17:30'));
    // A change of language says it in the other one.
    sink.chrome = notificationChromeOf(_en);
    await sink.syncGroup(_mimi, const []);
    expect(waiting().last.body, "It's time");
  });

  group('one of the pets', () {
    late LocalNotificationSink sink;
    final kelly = _n('Kelly', 'Dinner', _at(19, 30));
    final soya = _n('Soya', 'Dinner', _at(19));

    setUp(() async {
      sink = sinkOn(phone);
      await sink.syncGroup(_kelly, [kelly]);
      await sink.syncGroup(_soya, [soya]);
      expect(titles(), ['Dinner for Soya and Kelly']);
    });

    test('is answered: the other rings alone, at its own time', () async {
      await sink.syncGroup(_soya, const []);
      expect(waiting().single.title, 'WeGotPets · Kelly');
      expect(waiting().single.at, _at(19, 30));
      expect(waiting().single.target, 'feeding:kelly');
    });

    test('the same plans again change nothing', () async {
      phone.log.clear();
      await sink.syncGroup(_kelly, [kelly]);
      await sink.syncGroup(_soya, [soya]);
      expect(phone.log, isEmpty);
    });

    test('is still ahead when the joined one has rung: it rings at its own time', () async {
      // The phone showed the joined one at 19:00; the app opens at 19:05
      // and nobody was ticked.
      phone.scheduled.clear();
      now = _at(19, 5);
      await sink.syncGroup(_soya, [soya]);
      expect(waiting().single.title, 'WeGotPets · Kelly');
      expect(waiting().single.at, _at(19, 30));
    });

    test('is not loaded yet after a restart: nobody loses a reminder', () async {
      for (final (loaded, item) in [(_soya, soya), (_kelly, kelly)]) {
        // A new run of the app that has only one pet's plan so far.
        final restarted = sinkOn(phone);
        await restarted.syncGroup(loaded, [item]);
        expect(titles(), ['Dinner for Soya and Kelly'], reason: loaded);
        // Its pet was fed: the other one, not loaded, still rings.
        await restarted.syncGroup(loaded, const []);
        expect(waiting().single.parts, isEmpty, reason: loaded);
        expect(waiting().single.title, loaded == _soya ? 'WeGotPets · Kelly' : 'WeGotPets · Soya');
        // Both loaded again: one notification.
        await restarted.syncGroup(_soya, [soya]);
        await restarted.syncGroup(_kelly, [kelly]);
        expect(titles(), ['Dinner for Soya and Kelly'], reason: loaded);
      }
    });

    test('is gone: the first run without it plans the others alone', () async {
      final restarted = sinkOn(phone);
      await restarted.retainGroups('health:', {_kelly});
      expect(titles(), ['WeGotPets · Kelly']);
    });

    test('the kind turned off silences the joined one too, for pets not loaded as well', () async {
      final restarted = sinkOn(phone);
      await restarted.syncGroup(_soya, [soya]);
      restarted.settings = NotificationSettings.defaults.withKind(NotificationKind.meal, false);
      await restarted.syncGroup(_soya, [soya]);
      expect(phone.scheduled, isEmpty);
    });

    test('"In 15 min" goes on for the pets that still wait', () async {
      final copy = waiting().single.copyWith(at: _at(19, 15), snoozed: true);
      phone.scheduled.clear();
      phone.scheduled[copy.id] = copy;
      now = _at(19, 40);
      await sink.syncGroup(_kelly, [kelly]);
      expect(titles(), ['Dinner for Soya and Kelly']);

      await sink.syncGroup(_soya, const []);
      expect(waiting().single.snoozed, isTrue);
      expect(waiting().single.at, _at(19, 15));
      expect(waiting().single.title, 'WeGotPets · Kelly');

      await sink.syncGroup(_kelly, const []);
      expect(phone.scheduled, isEmpty);
    });
  });

  test('"All done" with the app closed keeps an answer for every pet', () async {
    final sink = sinkOn(phone);
    await sink.syncGroup(_kelly, [_n('Kelly', 'Dinner', _at(19, 30))]);
    await sink.syncGroup(_soya, [_n('Soya', 'Dinner', _at(19))]);
    final payload = waiting().single.encode();
    expect(ScheduledNotification.decode(payload)!.encode(), payload);

    final store = MemoryDoneQueueStore();
    await queueDoneInBackground(payload, store: store, now: _at(19, 2));
    final pending = await DoneQueue(store).pending();
    expect({for (final action in pending) action.done.petId}, {'soya', 'kelly'});
    expect({for (final action in pending) action.actedAt}, {_at(19, 2)});
    // The one notification they came from.
    expect({for (final action in pending) (action.group, action.key)}, {(_soya, 'item:Soya-Dinner@3')});
  });

  test('on a phone that keeps few, a joined one takes one place', () async {
    phone = FakeNotificationPlatform(maxPending: 2);
    final sink = sinkOn(phone);
    await sink.syncGroup(_soya, [_n('Soya', 'Dinner', _at(19)), _n('Soya', 'Dinner', _at(19, 0, 4))]);
    await sink.syncGroup(_kelly, [_n('Kelly', 'Dinner', _at(19)), _n('Kelly', 'Dinner', _at(19, 0, 4))]);
    expect([for (final n in waiting()) n.at.day], [3, 4]);
  });
}

extension on PlannedNotification {
  PlannedNotification withKey(String key) => PlannedNotification(
    key: key,
    kind: kind,
    at: at,
    title: title,
    body: body,
    payload: payload,
    done: done,
    join: join,
  );
}
