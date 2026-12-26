import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_companion/features/today/today_card.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/services/pet_records/data/fake_health_repository.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';
import 'package:pet_companion/theme/app_fonts.dart';

import '../helpers.dart';

// One row for the same meal or walk of several pets: a tick for all of
// them, a row for each when it is opened.

/// The sample day at 15:00, with Kelly's dinner (19:30) and evening walk
/// (18:30), and the same for Soya half an hour earlier.
final _afternoon = DateTime(2025, 6, 10, 15);

class _Health extends FakeHealthRepository {
  _Health() : super(latency: Duration.zero, now: () => _afternoon);

  /// The pet whose answers cannot be stored.
  String? failsFor;

  @override
  Future<CareLog> saveLog(CareLog log) {
    if (log.petId == failsFor) throw const HealthException('Could not save. Please try again.');
    return super.saveLog(log);
  }
}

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

  final en = lookupTodayL10n(englishLocale);
  late _Health health;
  late String soyaDinner;

  Future<void> pumpHome(WidgetTester tester, {AppLanguage? language, Size size = const Size(390, 844)}) async {
    health = _Health();
    await tester.runAsync(() async {
      Future<CarePlanItem> add(CareKind kind, String title, int hour) => health.savePlanItem(
        CarePlanItem(id: '', petId: 'soya', kind: kind, title: title, time: TimeOfDay(hour: hour, minute: 0)),
      );
      soyaDinner = 'soya:${(await add(CareKind.feeding, 'Dinner', 19)).id}';
      await add(CareKind.walk, 'Evening walk', 18);
    });
    await pumpApp(tester, now: _afternoon, language: language, size: size, health: health);
    await signInAsDemo(tester);
  }

  Future<List<CareLog>> dinnersToday(WidgetTester tester) async => [
    for (final pet in ['soya', 'kelly'])
      for (final log in (await tester.runAsync(() => health.fetchLogs(pet, from: DateTime(2025, 6, 10))))!)
        if (log.title == 'Dinner') log,
  ];

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final card = find.byKey(TodayCard.cardKey);
  Finder merged(String title) =>
      find.byWidgetPredicate((w) => w is TodayRow && w.item.isMerged && w.item.title == title);
  Finder tickOf(WidgetTester tester, Finder row) =>
      find.byKey(TodayCard.tickKey(tester.widget<TodayRow>(row).item.id));
  Finder within(Finder of, String text) => find.descendant(of: of, matching: find.text(text));

  testWidgets('dinner of two pets is one row; one tick feeds both, another takes both back', (tester) async {
    await pumpHome(tester);
    final dinner = merged('Dinner');
    expect(dinner, findsOneWidget);
    expect(within(dinner, en.withPet('Dinner', 'Soya, Kelly')), findsOneWidget);
    expect(within(dinner, en.timeSpan('19:00', '19:30')), findsOneWidget);
    expect(merged('Evening walk'), findsOneWidget);
    // The day still counts every pet's.
    expect(within(card, en.headerDone('Tue 10 June', 2, 7)), findsOneWidget);
    // Kelly's evening dose is a row of its own.
    expect(find.byKey(TodayCard.rowKey('kelly:p-joint-pm')), findsOneWidget);

    await tapVisible(tester, tickOf(tester, dinner));
    final logs = await dinnersToday(tester);
    expect({for (final log in logs) log.petId}, {'soya', 'kelly'});
    expect(logs, hasLength(2));
    // Each with the food of its own pet.
    expect(logs.firstWhere((log) => log.petId == 'kelly').amountGrams, 140);
    // It stays one row, in view, to take back.
    expect(dinner, findsOneWidget);
    expect(within(dinner, en.doneBy('15:00', en.you)), findsOneWidget);
    expect(within(card, en.headerDone('Tue 10 June', 4, 7)), findsOneWidget);

    await tapVisible(tester, tickOf(tester, dinner));
    expect(await dinnersToday(tester), isEmpty);
    expect(within(dinner, en.timeSpan('19:00', '19:30')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the row opens to its pets, and one of them can be answered alone', (tester) async {
    await pumpHome(tester);
    final dinner = merged('Dinner');
    expect(find.byKey(TodayCard.rowKey(soyaDinner)), findsNothing);

    await tapVisible(tester, within(dinner, en.withPet('Dinner', 'Soya, Kelly')));
    final (soya, kelly) = (
      find.byKey(TodayCard.rowKey(soyaDinner)),
      find.byKey(TodayCard.rowKey('kelly:p-dinner')),
    );
    expect(within(soya, 'Soya'), findsOneWidget);
    expect(within(soya, '19:00'), findsOneWidget);
    expect(within(kelly, 'Kelly'), findsOneWidget);
    expect(within(kelly, '19:30'), findsOneWidget);
    // Read aloud, a pet's tick says what it is for.
    expect(
      find.bySemanticsLabel(en.markDone(en.withPet('Dinner', 'Soya'))),
      findsOneWidget,
    );

    await tapVisible(tester, find.byKey(TodayCard.tickKey(soyaDinner)));
    expect({for (final log in await dinnersToday(tester)) log.petId}, {'soya'});
    expect(dinner, findsNothing);
    // Both are rows of their own now, with their whole name.
    expect(within(soya, en.withPet('Dinner', 'Soya')), findsOneWidget);
    expect(within(kelly, en.withPet('Dinner', 'Kelly')), findsOneWidget);

    // Undone, they are one row again.
    await tapVisible(tester, find.byKey(TodayCard.tickKey(soyaDinner)));
    expect(dinner, findsOneWidget);

    // The names close it again.
    if (find.byKey(TodayCard.rowKey(soyaDinner)).evaluate().isEmpty) {
      await tapVisible(tester, within(dinner, en.withPet('Dinner', 'Soya, Kelly')));
    }
    expect(find.byKey(TodayCard.rowKey(soyaDinner)), findsOneWidget);
    await tapVisible(tester, within(dinner, en.withPet('Dinner', 'Soya, Kelly')));
    expect(find.byKey(TodayCard.rowKey(soyaDinner)), findsNothing);
  });

  testWidgets('when one pet cannot be saved the other is kept, and the row says who is left', (tester) async {
    await pumpHome(tester);
    health.failsFor = 'kelly';
    await tapVisible(tester, tickOf(tester, merged('Dinner')));

    expect(find.text('Could not save. Please try again.'), findsOneWidget);
    expect({for (final log in await dinnersToday(tester)) log.petId}, {'soya'});
    expect(merged('Dinner'), findsNothing);
    final kelly = find.byKey(TodayCard.rowKey('kelly:p-dinner'));
    expect(within(kelly, en.withPet('Dinner', 'Kelly')), findsOneWidget);
    expect(tester.widget<TodayRow>(kelly).item.isDone, isFalse);

    health.failsFor = null;
    await tapVisible(tester, find.byKey(TodayCard.tickKey('kelly:p-dinner')));
    expect(await dinnersToday(tester), hasLength(2));
  });

  for (final language in [AppLanguage.english, AppLanguage.hebrew]) {
    testWidgets('merged rows and their pets fit at 320 px (${language.name})', (tester) async {
      await pumpHome(tester, language: language, size: const Size(320, 640));
      final l10n = lookupTodayL10n(language == AppLanguage.hebrew ? hebrewLocale : englishLocale);
      expect(within(merged('Dinner'), l10n.timeSpan('19:00', '19:30')), findsOneWidget);
      await tapVisible(tester, within(merged('Dinner'), l10n.withPet('Dinner', 'Soya, Kelly')));
      expect(tester.takeException(), isNull);

      final rows = find.descendant(of: card, matching: find.byType(TodayRow));
      for (final element in rows.evaluate()) {
        final row = find.byWidget(element.widget);
        final box = tester.getRect(row);
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(320));
        expect(box.height, greaterThanOrEqualTo(48));
      }
      for (final text in find.descendant(of: card, matching: find.byType(RichText)).evaluate()) {
        final paragraph = text.renderObject! as RenderParagraph;
        expect(paragraph.didExceedMaxLines, isFalse, reason: paragraph.text.toPlainText());
      }
    });
  }
}
