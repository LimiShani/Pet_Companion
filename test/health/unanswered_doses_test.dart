import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_companion/features/health/schedule/unanswered_doses.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/services/pet_records/data/fake_health_repository.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';
import 'package:pet_companion/services/pet_records/state/schedule_logic.dart';
import 'package:pet_companion/theme/app_fonts.dart';

import 'health_test_helpers.dart';

/// Three days after the sample data's day: nobody answered the joint
/// tablets (08:00 and 20:00) since.
final _later = DateTime(2025, 6, 13, 9);
const _medicine = 'm-joint';

/// Fails to store a log from the [failFrom]th on.
class _FlakyRepository extends FakeHealthRepository {
  _FlakyRepository() : super(latency: Duration.zero, now: () => fixedNow);

  int? failFrom;
  int _saves = 0;

  @override
  Future<CareLog> saveLog(CareLog log) {
    _saves++;
    if (failFrom != null && _saves >= failFrom!) {
      throw const HealthException('Could not save. Please try again.');
    }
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
  final en = lookupHealthL10n(englishLocale);
  final card = find.byKey(UnansweredDosesCard.cardKey(_medicine));
  final allGiven = find.byKey(UnansweredDosesCard.allGivenKey(_medicine));
  final pickDays = find.byKey(UnansweredDosesCard.pickDaysKey(_medicine));
  final save = find.byKey(PickDosesSheet.saveKey);

  Future<(HealthHarness, List<ScheduleEntry>)> openSchedule(
    WidgetTester tester, {
    _FlakyRepository? repository,
  }) async {
    final h = HealthHarness(repository: repository)..now = _later;
    await pumpHealth(tester, harness: h);
    await openSection(tester, 'Schedule');
    final plan = await real(tester, () async {
      return CarePlan(
        medications: await h.repository.fetchMedications('kelly'),
        items: await h.repository.fetchPlanItems('kelly'),
        logs: await h.repository.fetchLogs('kelly', from: DateTime(2025, 5, 1)),
      );
    });
    return (h, entriesNeedingReview(plan, _later));
  }

  /// The stored answers to the medicine, given while the test ran.
  Future<List<CareLog>> answers(WidgetTester tester, HealthHarness h) async => [
    for (final log in await real(
      tester,
      () => h.repository.fetchLogs('kelly', from: DateTime(2025, 5, 1)),
    ))
      if (log.medicationId == _medicine && log.loggedAt == _later) log,
  ];

  String tag(ScheduleEntry dose) =>
      '${dose.item.id}-${AppFormat.forLocale(englishLocale).date(dose.due)}';

  testWidgets('one card asks about every unanswered dose of a medicine', (
    tester,
  ) async {
    final (_, doses) = await openSchedule(tester);
    expect(doses.length, greaterThan(3));
    expect(entriesByMedicine(doses), hasLength(1));

    expect(card, findsOneWidget);
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining(en.dosesWithoutAnswer(doses.length)),
      ),
      findsOneWidget,
    );
    // No card per day.
    for (final dose in doses) {
      expect(find.byKey(ValueKey('review-${tag(dose)}')), findsNothing);
    }
  });

  testWidgets(
    '"All given" records each dose at its own time, and Undo takes all back',
    (tester) async {
      final (h, doses) = await openSchedule(tester);

      await tapVisible(tester, allGiven);
      expect(card, findsNothing);
      final saved = await answers(tester, h);
      expect(saved, hasLength(doses.length));
      expect(saved.map((l) => l.status).toSet(), {CareLogStatus.done});
      expect(
        saved.map((l) => l.doneAt).toSet(),
        doses.map((d) => d.due).toSet(),
      );

      expect(find.text(en.answersSaved(doses.length)), findsOneWidget);
      await tester.tap(find.widgetWithText(SnackBarAction, en.undo));
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      expect(await answers(tester, h), isEmpty);
    },
  );

  testWidgets('"Not sure" stops the question without claiming a dose', (
    tester,
  ) async {
    final (h, doses) = await openSchedule(tester);
    await tapVisible(
      tester,
      find.byKey(UnansweredDosesCard.notSureKey(_medicine)),
    );
    expect(card, findsNothing);
    final saved = await answers(tester, h);
    expect(saved, hasLength(doses.length));
    expect(saved.every((l) => l.status == CareLogStatus.unknown), isTrue);
    expect(saved.every((l) => l.doneAt == null), isTrue);
  });

  testWidgets('"Pick days" stores only the doses that got an answer', (
    tester,
  ) async {
    final (h, doses) = await openSchedule(tester);
    await tapVisible(tester, pickDays);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tapVisible(
      tester,
      find.byKey(PickDosesSheet.answerKey(tag(doses[0]), CareLogStatus.done)),
    );
    await tapVisible(
      tester,
      find.byKey(
        PickDosesSheet.answerKey(tag(doses[1]), CareLogStatus.skipped),
      ),
    );
    // Chosen and cleared again: no answer.
    for (var i = 0; i < 2; i++) {
      await tapVisible(
        tester,
        find.byKey(PickDosesSheet.answerKey(tag(doses[2]), CareLogStatus.done)),
      );
    }
    expect(await answers(tester, h), isEmpty, reason: 'nothing before Save');

    await tapVisible(tester, save);
    expect(save, findsNothing);
    final saved = await answers(tester, h);
    expect(saved, hasLength(2));
    expect(
      saved
          .singleWhere(
            (l) =>
                l.planItemId == doses[0].item.id &&
                l.dueOn == dateOnly(doses[0].due),
          )
          .status,
      CareLogStatus.done,
    );
    expect(
      saved
          .singleWhere(
            (l) =>
                l.planItemId == doses[1].item.id &&
                l.dueOn == dateOnly(doses[1].due),
          )
          .status,
      CareLogStatus.skipped,
    );
    expect(
      find.textContaining(en.dosesWithoutAnswer(doses.length - 2)),
      findsOneWidget,
    );
  });

  testWidgets('a day opens the full dose sheet, for another time or a note', (
    tester,
  ) async {
    final (_, doses) = await openSchedule(tester);
    await tapVisible(tester, pickDays);
    await tapVisible(tester, find.byKey(PickDosesSheet.doseKey(tag(doses[0]))));
    await tapVisible(tester, find.byKey(const Key('dose-not-given')));
    // Back on the list, without the dose that was answered.
    expect(find.byKey(PickDosesSheet.doseKey(tag(doses[0]))), findsNothing);
    expect(find.byKey(PickDosesSheet.doseKey(tag(doses[1]))), findsOneWidget);
  });

  testWidgets('when saving stops half way, the others keep waiting', (
    tester,
  ) async {
    final repository = _FlakyRepository()..failFrom = 3;
    final (h, doses) = await openSchedule(tester, repository: repository);
    await tapVisible(tester, allGiven);

    expect(await answers(tester, h), hasLength(2));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text(en.answersSaved(2)), findsNothing);
    expect(
      find.textContaining(en.dosesWithoutAnswer(doses.length - 2)),
      findsOneWidget,
    );
    // Not stuck: the rest can be answered once saving works again.
    repository.failFrom = null;
    await tapVisible(tester, allGiven);
    expect(await answers(tester, h), hasLength(doses.length));
  });

  group('real fonts at 320 px', () {
    setUpAll(_loadAppFonts);
    for (final language in [AppLanguage.hebrew, AppLanguage.english]) {
      testWidgets('the card and the sheet fit (${language.name})', (
        tester,
      ) async {
        final h = HealthHarness(language: language)..now = _later;
        await pumpHealth(tester, harness: h, size: const Size(320, 640));
        final l10n = lookupHealthL10n(
          language == AppLanguage.hebrew ? hebrewLocale : englishLocale,
        );
        await openSection(tester, l10n.sectionSchedule);
        void whole(Finder within) {
          expect(tester.takeException(), isNull);
          for (final text
              in find
                  .descendant(of: within, matching: find.byType(RichText))
                  .evaluate()) {
            final paragraph = text.renderObject! as RenderParagraph;
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason: paragraph.text.toPlainText(),
            );
          }
        }

        whole(card);
        expect(tester.getSize(allGiven).height, greaterThanOrEqualTo(44));
        await tapVisible(tester, pickDays);
        whole(find.byType(PickDosesSheet));
      });
    }
  });
}
