import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/features/today/today_card.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/notifications/notification_done.dart';
import 'package:pet_companion/platform/home_widget/today_widget.dart';
import 'package:pet_companion/services/today/today_providers.dart';

import '../helpers.dart';

/// Keeps what the app hands to the home screen widget.
class _FakeBridge implements TodayWidgetBridge {
  final shown = <String>[];
  final refreshes = <List<DateTime>>[];

  TodayWidgetSnapshot get last => TodayWidgetSnapshot.decode(shown.last)!;

  @override
  Future<void> show(String snapshot, List<DateTime> refreshAt) async {
    shown.add(snapshot);
    refreshes.add(refreshAt);
  }
}

/// A queue that cannot be written (the phone's storage failed).
class _BrokenStore implements DoneQueueStore {
  @override
  Future<Map<String, String>> readAll(String prefix) async => {};

  @override
  Future<void> write(String key, String value) async => throw StateError('full');

  @override
  Future<void> remove(String key) async {}
}

void main() {
  // The sample day, in the afternoon: Kelly's breakfast and morning dose
  // are logged, the evening walk, dinner and evening dose are still to do.
  final afternoon = DateTime(2025, 6, 10, 15);
  final en = lookupTodayL10n(englishLocale);
  final he = lookupTodayL10n(hebrewLocale);

  Future<_FakeBridge> pumpWidgetApp(
    WidgetTester tester, {
    DateTime? phone,
    AppLanguage? language,
    bool signIn = true,
  }) async {
    final bridge = _FakeBridge();
    await pumpApp(
      tester,
      now: afternoon,
      language: language,
      overrides: [
        todayWidgetBridgeProvider.overrideWithValue(bridge),
        todayWidgetClockProvider.overrideWithValue(() => phone ?? afternoon),
      ],
    );
    if (signIn) await signInAsDemo(tester);
    return bridge;
  }

  TodayWidgetRow rowOf(TodayWidgetSnapshot snapshot, String key) =>
      snapshot.rows.singleWhere((row) => row.key == key);

  group('the app keeps the widget in step', () {
    testWidgets('signed out, the widget asks to sign in', (tester) async {
      final bridge = await pumpWidgetApp(tester, signIn: false);

      expect(bridge.last.state, TodayWidgetState.signedOut);
      expect(bridge.last.message, en.widgetSignedOut);
      expect(bridge.last.rows, isEmpty);
    });

    testWidgets('signed in, it gets the day of both pets, in the list order', (tester) async {
      final bridge = await pumpWidgetApp(tester);
      final snapshot = bridge.last;

      expect(snapshot.state, TodayWidgetState.ok);
      expect(snapshot.rtl, isFalse);
      // Two pets: the title is plain, each row names its pet.
      expect(snapshot.title, en.title);
      expect(snapshot.summary, en.headerDone('10.06', 2, 5));
      // Only the rows with a tick; what is still to do comes first.
      expect(snapshot.rows.map((row) => row.key), [
        'kelly:p-walk',
        'kelly:p-dinner',
        'kelly:p-joint-pm',
        'kelly:p-breakfast',
        'kelly:p-joint-am',
      ]);
      final walk = rowOf(snapshot, 'kelly:p-walk');
      expect(walk.title, en.withPet('Evening walk', 'Kelly'));
      expect(walk.line, '18:30');
      expect(walk.status, TodayWidgetStatus.todo);
      expect(walk.done, isNull, reason: '"Fed" only feeds meals');

      final breakfast = rowOf(snapshot, 'kelly:p-breakfast');
      expect(breakfast.status, TodayWidgetStatus.done);
      expect(breakfast.line, en.doneBy('07:35', en.you));
      expect(breakfast.done, isNull);

      final dinner = rowOf(snapshot, 'kelly:p-dinner');
      expect(dinner.at, DateTime(2025, 6, 10, 19, 30));
      expect(dinner.fedLabel, en.withPet('Fed', 'Kelly'));
      expect(
        dinner.done,
        CareDone(
          petId: 'kelly',
          itemId: 'p-dinner',
          kind: CareDoneKind.meal,
          dueOn: DateTime(2025, 6, 10),
          dueMinutes: 19 * 60 + 30,
        ),
      );

      // At 15:00 dinner (19:30) is too far off for "Fed".
      expect(snapshot.fedTarget(afternoon), isNull);
      expect(snapshot.fedTarget(DateTime(2025, 6, 10, 18, 45))?.key, 'kelly:p-dinner');
      // Redrawn at midnight, when the list goes stale.
      expect(bridge.refreshes.last, contains(DateTime(2025, 6, 11, 0, 0, 1)));
    });

    testWidgets('a tick on Home reaches the widget at once', (tester) async {
      final bridge = await pumpWidgetApp(tester);
      final before = bridge.shown.length;

      final tick = find.byKey(TodayCard.tickKey('kelly:p-walk'));
      await Scrollable.ensureVisible(tester.element(tick), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(tick);
      await tester.pumpAndSettle();

      expect(bridge.shown.length, greaterThan(before));
      final walk = rowOf(bridge.last, 'kelly:p-walk');
      expect(walk.status, TodayWidgetStatus.done);
      expect(walk.line, en.doneBy('15:00', en.you));
      expect(bridge.last.summary, en.headerDone('10.06', 3, 5));
    });

    testWidgets('in Hebrew, the widget is worded in Hebrew', (tester) async {
      final bridge = await pumpWidgetApp(tester, language: AppLanguage.hebrew);

      // Laid out right to left even on a phone set to English.
      expect(bridge.last.rtl, isTrue);
      expect(bridge.last.title, he.title);
      expect(bridge.last.summary, he.headerDone('10.06', 2, 5));
      expect(rowOf(bridge.last, 'kelly:p-breakfast').line, he.doneBy('07:35', he.you));
    });

    testWidgets("the demo's sample day is shown on the phone's day", (tester) async {
      final phone = DateTime(2026, 12, 15, 9);
      final bridge = await pumpWidgetApp(tester, phone: phone);
      final dinner = rowOf(bridge.last, 'kelly:p-dinner');

      expect(dinner.at, DateTime(2026, 12, 15, 19, 30));
      expect(dinner.done!.dueOn, DateTime(2025, 6, 10), reason: 'recorded on the sample day');
      expect(dinner.done!.shiftDays, DateTime(2026, 12, 15).difference(DateTime(2025, 6, 10)).inDays);
      expect(bridge.last.until, DateTime(2026, 12, 16));
    });
  });

  group('the widget on its own', () {
    final day = DateTime(2025, 6, 10);
    final dinnerDone = CareDone(
      petId: 'kelly',
      itemId: 'p-dinner',
      kind: CareDoneKind.meal,
      dueOn: day,
      dueMinutes: 19 * 60 + 30,
    );
    final snapshot = TodayWidgetSnapshot(
      state: TodayWidgetState.ok,
      until: DateTime(2025, 6, 11),
      staleText: en.widgetOpenApp,
      title: en.title,
      summaries: [
        en.headerDone('10.06', 0, 3),
        en.headerDone('10.06', 1, 3),
        en.headerDone('10.06', 2, 3),
        en.allDone,
      ],
      doneCount: 1,
      doneLine: en.doneBy(todayWidgetTimeSlot, en.you),
      rows: [
        TodayWidgetRow(
          key: 'kelly:p-walk',
          kind: TodayKind.walk,
          title: 'Evening walk',
          line: '18:30',
          at: DateTime(2025, 6, 10, 18, 30),
          status: TodayWidgetStatus.todo,
        ),
        TodayWidgetRow(
          key: 'kelly:p-dinner',
          kind: TodayKind.meal,
          title: 'Dinner',
          line: '19:30',
          at: DateTime(2025, 6, 10, 19, 30),
          status: TodayWidgetStatus.todo,
          done: dinnerDone,
          fedLabel: 'Fed',
        ),
        TodayWidgetRow(
          key: 'kelly:p-breakfast',
          kind: TodayKind.meal,
          title: 'Breakfast',
          line: en.doneBy('07:35', 'Dana'),
          at: DateTime(2025, 6, 10, 7, 30),
          status: TodayWidgetStatus.done,
        ),
      ],
    );

    test('"Fed" offers the meal from an hour before its time until midnight', () {
      expect(snapshot.fedTarget(DateTime(2025, 6, 10, 18, 29)), isNull);
      expect(snapshot.fedTarget(DateTime(2025, 6, 10, 18, 30))?.key, 'kelly:p-dinner');
      expect(snapshot.fedTarget(DateTime(2025, 6, 10, 23, 59))?.key, 'kelly:p-dinner');
      expect(snapshot.fedTarget(DateTime(2025, 6, 11)), isNull, reason: 'stale');
    });

    test('"Fed" records the meal like a reminder\'s "Done" and shows it done', () {
      final pressed = DateTime(2025, 6, 10, 19, 5);
      final fed = snapshot.fed('kelly:p-dinner', pressed)!;

      expect(fed.action.done, dinnerDone);
      expect(fed.action.actedAt, pressed);
      // The meal's reminder, which the app then takes off the phone.
      expect(fed.action.group, 'health:kelly');
      expect(fed.action.key, 'item:p-dinner@2025-06-10');

      final dinner = fed.snapshot.rows[1];
      expect(dinner.status, TodayWidgetStatus.done);
      expect(dinner.line, en.doneBy('19:05', en.you));
      expect(dinner.canFeed, isFalse);
      expect(fed.snapshot.summary, en.headerDone('10.06', 2, 3));
      expect(fed.snapshot.fedTarget(pressed), isNull);

      expect(fed.snapshot.fed('kelly:p-dinner', pressed), isNull, reason: 'fed once');
      expect(snapshot.fed('kelly:p-walk', pressed), isNull, reason: 'not a meal');
      expect(snapshot.fed('gone', pressed), isNull);
    });

    test('it is redrawn when a row becomes late, a meal comes near, and at midnight', () {
      expect(snapshot.refreshTimes(DateTime(2025, 6, 10, 15)), [
        DateTime(2025, 6, 10, 18, 30), // dinner within the hour
        DateTime(2025, 6, 10, 18, 31), // the walk late
        DateTime(2025, 6, 10, 19, 31), // dinner late
        DateTime(2025, 6, 11, 0, 0, 1),
      ]);
      expect(snapshot.refreshTimes(DateTime(2025, 6, 10, 19)), [
        DateTime(2025, 6, 10, 19, 31),
        DateTime(2025, 6, 11, 0, 0, 1),
      ]);
    });

    test('the snapshot survives the trip to the widget and back', () {
      final text = snapshot.encode();
      expect(TodayWidgetSnapshot.decode(text)!.encode(), text);
      final rtl = TodayWidgetSnapshot(
        state: TodayWidgetState.signedOut,
        until: DateTime.utc(9999),
        staleText: he.widgetOpenApp,
        message: he.widgetSignedOut,
        rtl: true,
      );
      expect(TodayWidgetSnapshot.decode(rtl.encode())!.rtl, isTrue);
      expect(TodayWidgetSnapshot.decode('not json'), isNull);
      expect(TodayWidgetSnapshot.decode('{"v":2}'), isNull);
      expect(TodayWidgetSnapshot.decode(null), isNull);
    });

    test('only the widget\'s own "Fed" link is answered', () {
      expect(fedRowOf(Uri.parse('wegotpets-widget://fed?row=kelly%3Ap-dinner')), 'kelly:p-dinner');
      expect(fedRowOf(Uri.parse('wegotpets-widget://fed')), isNull);
      expect(fedRowOf(Uri.parse('wegotpets-widget://other?row=x')), isNull);
      expect(fedRowOf(Uri.parse('https://example.com/fed?row=x')), isNull);
      expect(fedRowOf(null), isNull);
    });

    test('pressed in the background, the meal waits in the "Done" queue', () async {
      final store = MemoryDoneQueueStore();
      String? written;
      final pressed = DateTime(2025, 6, 10, 19, 5);

      final action = await feedFromWidget(
        'kelly:p-dinner',
        pressed,
        read: () async => snapshot.encode(),
        write: (text) async => written = text,
        queue: DoneQueue(store),
      );

      expect(action!.done, dinnerDone);
      final waiting = await DoneQueue(store).pending();
      expect(waiting.single.occurrenceKey, action.occurrenceKey);
      expect(waiting.single.actedAt, pressed);
      final shown = TodayWidgetSnapshot.decode(written)!;
      expect(shown.rows[1].status, TodayWidgetStatus.done);
    });

    test('a press that cannot be kept anywhere leaves the widget as it was', () async {
      var wrote = false;
      final action = await feedFromWidget(
        'kelly:p-dinner',
        DateTime(2025, 6, 10, 19, 5),
        read: () async => snapshot.encode(),
        write: (_) async => wrote = true,
        queue: DoneQueue(_BrokenStore()),
      );

      expect(action, isNull);
      expect(wrote, isFalse);
    });
  });
}
