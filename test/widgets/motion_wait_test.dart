import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/features/care/care.dart';
import 'package:pet_companion/features/today/all_done_moment.dart';
import 'package:pet_companion/features/today/today_card.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/theme/app_theme.dart';
import 'package:pet_companion/widgets/app_loader.dart';
import 'package:pet_companion/widgets/card_skeleton.dart';
import 'package:pet_companion/widgets/pulse_dot.dart';

import '../helpers.dart';

/// The motion of batch 3: the brand loader, the card skeleton, the running
/// walk's pulse and the all-done moment behind its flag, and that all of
/// it collapses under reduced motion.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  /// Asks for reduced motion for the rest of the test.
  void reduceMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  Future<void> pumpAlone(WidgetTester tester, Widget child) =>
      tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: Center(child: child)),
        ),
      );

  group('loader', () {
    /// The vertical offsets of the four toes right now.
    List<double> toes(WidgetTester tester) => tester
        .widgetList<Transform>(
          find.descendant(
            of: find.byType(AppLoader),
            matching: find.byType(Transform),
          ),
        )
        .map((t) => t.transform.getTranslation().y)
        .toList();

    testWidgets('the toes hop one after another while the loop breathes', (
      tester,
    ) async {
      await pumpAlone(tester, const AppLoader());
      expect(toes(tester), everyElement(0));
      await tester.pump(AppLoader.cycle ~/ 4);
      final hopping = toes(tester);
      // The loop (first transform) stays put; the first toe is highest,
      // the last has barely left the ground.
      expect(hopping.first, 0);
      expect(hopping[1], lessThan(-2));
      expect(hopping[1], lessThan(hopping[4]));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('is the still mark under reduced motion', (tester) async {
      reduceMotion(tester);
      await pumpAlone(tester, const AppLoader());
      await tester.pump(AppLoader.cycle ~/ 4);
      expect(toes(tester), everyElement(0));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('card skeleton', () {
    testWidgets('stays blank for a moment, then shows shining bars', (
      tester,
    ) async {
      await pumpAlone(
        tester,
        const SizedBox(width: 300, child: CardSkeleton()),
      );
      expect(find.byKey(CardSkeleton.barsKey), findsNothing);
      expect(tester.getSize(find.byType(CardSkeleton)).height, 56);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(CardSkeleton.barsKey), findsNothing);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(CardSkeleton.barsKey), findsOneWidget);
      expect(tester.hasRunningAnimations, isTrue);
      // Three passes of the shine, then the bars rest.
      await tester.pump();
      await tester.pump(
        CardSkeleton.sweep * 3 + const Duration(milliseconds: 16),
      );
      await tester.pump();
      expect(find.byKey(CardSkeleton.barsKey), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('shows still bars under reduced motion', (tester) async {
      reduceMotion(tester);
      await pumpAlone(
        tester,
        const SizedBox(width: 300, child: CardSkeleton()),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(CardSkeleton.barsKey), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('running walk', () {
    testWidgets(
      'breathes three times, then rests; still under reduced motion',
      (tester) async {
        await pumpAlone(tester, const PulseDot());
        expect(tester.hasRunningAnimations, isTrue);
        // The first frame starts the clock; the breaths end 4.8 s later.
        await tester.pump();
        await tester.pump(
          PulseDot.cycle * 3 + const Duration(milliseconds: 16),
        );
        await tester.pump();
        expect(tester.hasRunningAnimations, isFalse);

        reduceMotion(tester);
        await pumpAlone(tester, const PulseDot());
        await tester.pump(PulseDot.cycle ~/ 4);
        expect(tester.hasRunningAnimations, isFalse);
      },
    );

    testWidgets('a walk started now gets the pulse until Finish', (
      tester,
    ) async {
      await pumpApp(tester, now: DateTime(2025, 6, 10, 15));
      await signInAsDemo(tester);
      Future<void> tapVisible(Finder finder) async {
        await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      expect(find.byType(PulseDot), findsNothing);
      await tapVisible(find.byKey(TodayCard.rowKey('kelly:p-walk')));
      await tapVisible(find.byKey(WalkSheet.startKey));
      expect(find.textContaining('Walking ·'), findsOneWidget);
      expect(find.byType(PulseDot), findsOneWidget);
      await tapVisible(find.byKey(RunningWalkBox.finishKey));
      expect(find.byType(PulseDot), findsNothing);
    });
  });

  group('all done', () {
    // The sample day in the afternoon: breakfast and the morning dose are
    // done; the walk, dinner and the evening dose are still to do.
    final afternoon = DateTime(2025, 6, 10, 15);
    final en = lookupTodayL10n(const Locale('en'));
    Finder tick(String id) => find.byKey(TodayCard.tickKey(id));
    Finder inCard(String text) => find.descendant(
      of: find.byKey(TodayCard.cardKey),
      matching: find.text(text),
    );

    Future<void> pumpHome(
      WidgetTester tester, {
      required bool celebrate,
      MemorySettingsStore? settings,
    }) async {
      await pumpApp(
        tester,
        now: afternoon,
        settings: settings,
        overrides: <Override>[
          celebrateAllDoneProvider.overrideWithValue(celebrate),
        ],
      );
      await signInAsDemo(tester);
    }

    Future<void> tapTick(WidgetTester tester, String id) async {
      await Scrollable.ensureVisible(tester.element(tick(id)), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(tick(id));
    }

    Future<void> tickAllButLast(WidgetTester tester) async {
      await tapTick(tester, 'kelly:p-walk');
      await tester.pumpAndSettle();
      await tapTick(tester, 'kelly:p-dinner');
      await tester.pumpAndSettle();
      expect(inCard(en.headerDone('Tue 10 June', 4, 5)), findsOneWidget);
      expect(find.byType(AllDoneDisc), findsNothing);
    }

    testWidgets('the last tick brings the disc and the flecks, once a day', (
      tester,
    ) async {
      final settings = MemorySettingsStore();
      await pumpHome(tester, celebrate: true, settings: settings);
      await tickAllButLast(tester);

      await tapTick(tester, 'kelly:p-joint-pm');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(inCard(en.allDone), findsOneWidget);
      expect(find.byType(AllDoneDisc), findsOneWidget);
      expect(find.byKey(AllDoneMoment.flecksKey), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(AllDoneMoment.flecksKey), findsNothing);
      expect(settings.values[AllDoneMoment.settingsKey], '2025-06-10');

      // Undone and done again within the day: the disc, no flecks.
      await tapTick(tester, 'kelly:p-joint-pm');
      await tester.pumpAndSettle();
      expect(find.byType(AllDoneDisc), findsNothing);
      await tapTick(tester, 'kelly:p-joint-pm');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AllDoneDisc), findsOneWidget);
      expect(find.byKey(AllDoneMoment.flecksKey), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('under reduced motion the disc is there and nothing flies', (
      tester,
    ) async {
      reduceMotion(tester);
      await pumpHome(tester, celebrate: true);
      await tickAllButLast(tester);
      await tapTick(tester, 'kelly:p-joint-pm');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AllDoneDisc), findsOneWidget);
      expect(find.byKey(AllDoneMoment.flecksKey), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('with the flag off (the default) the count stays', (
      tester,
    ) async {
      await pumpHome(tester, celebrate: false);
      await tickAllButLast(tester);
      await tapTick(tester, 'kelly:p-joint-pm');
      await tester.pumpAndSettle();
      expect(inCard(en.headerDone('Tue 10 June', 5, 5)), findsOneWidget);
      expect(find.byType(AllDoneDisc), findsNothing);
      expect(find.byType(AllDoneMoment), findsNothing);
    });
  });
}
