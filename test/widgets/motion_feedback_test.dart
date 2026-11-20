import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/features/community/feed/post_card.dart';
import 'package:pet_companion/features/home/widgets/pet_hero.dart';
import 'package:pet_companion/features/home/widgets/pet_hero_switcher.dart';
import 'package:pet_companion/features/today/today_card.dart';
import 'package:pet_companion/presentation/more_details.dart';
import 'package:pet_companion/theme/app_colors.dart';
import 'package:pet_companion/theme/app_motion.dart';
import 'package:pet_companion/theme/app_theme.dart';
import 'package:pet_companion/widgets/app_progress_bar.dart';
import 'package:pet_companion/widgets/pet_selector.dart';
import 'package:pet_companion/widgets/pop_scale.dart';

import '../community/community_helpers.dart';
import '../helpers.dart';
import '../store/store_test_helpers.dart';

/// The motion of batch 2: the pops (tick, heart, saved deal), the feeding
/// bar settling, the hero crossfading to the next pet and the fold of a
/// long form, and that all of it collapses under reduced motion.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  /// Asks for reduced motion for the rest of the test.
  void reduceMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  /// The scale a [PopScale] under [of] (the first one) draws right now.
  double popScale(WidgetTester tester, [Finder? of]) {
    final pop = of == null
        ? find.byType(PopScale)
        : find.descendant(of: of, matching: find.byType(PopScale));
    final transform = tester.widget<Transform>(
      find.descendant(of: pop.first, matching: find.byType(Transform)).first,
    );
    return transform.transform.getMaxScaleOnAxis();
  }

  group('PopScale', () {
    Future<void Function(bool)> pumpPop(
      WidgetTester tester, {
      bool on = false,
    }) async {
      var current = on;
      late void Function(void Function()) rebuild;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return PopScale(
                  on: current,
                  child: const SizedBox(width: 20, height: 20),
                );
              },
            ),
          ),
        ),
      );
      return (value) => rebuild(() => current = value);
    }

    testWidgets('pops once when it turns on, then rests at 1', (tester) async {
      final set = await pumpPop(tester);
      expect(popScale(tester), 1);
      set(true);
      await tester.pump();
      await tester.pump(AppMotion.short ~/ 4);
      expect(popScale(tester), greaterThan(1.02));
      expect(popScale(tester), lessThanOrEqualTo(1.1));
      await tester.pumpAndSettle();
      expect(popScale(tester), 1);
      // Turning off is quiet.
      set(false);
      await tester.pump();
      await tester.pump(AppMotion.short ~/ 4);
      expect(popScale(tester), 1);
    });

    testWidgets('does not pop on its first build', (tester) async {
      await pumpPop(tester, on: true);
      await tester.pump(AppMotion.short ~/ 4);
      expect(popScale(tester), 1);
    });

    testWidgets('does not pop under reduced motion', (tester) async {
      reduceMotion(tester);
      final set = await pumpPop(tester);
      set(true);
      await tester.pump();
      await tester.pump(AppMotion.short ~/ 4);
      expect(popScale(tester), 1);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('progress bar', () {
    double shown(WidgetTester tester) => tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value!;

    Future<void> pumpBar(WidgetTester tester, double value) =>
        tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 200,
                  child: AppProgressBar(value: value),
                ),
              ),
            ),
          ),
        );

    testWidgets('fills to its value when it appears and settles on a new one', (
      tester,
    ) async {
      await pumpBar(tester, 0.6);
      expect(shown(tester), 0);
      await tester.pump(AppMotion.settle ~/ 4);
      expect(shown(tester), greaterThan(0.1));
      expect(shown(tester), lessThan(0.6));
      await tester.pumpAndSettle();
      expect(shown(tester), 0.6);

      await pumpBar(tester, 0.9);
      await tester.pump(AppMotion.settle ~/ 4);
      expect(shown(tester), greaterThan(0.6));
      expect(shown(tester), lessThan(0.9));
      await tester.pumpAndSettle();
      expect(shown(tester), 0.9);
    });

    testWidgets('shows its value at once under reduced motion', (tester) async {
      reduceMotion(tester);
      await pumpBar(tester, 0.6);
      await tester.pump();
      expect(shown(tester), 0.6);
      await pumpBar(tester, 1.4);
      await tester.pump();
      expect(shown(tester), 1);
    });
  });

  group('Today tick', () {
    // The sample day in the afternoon: Kelly's dinner is still to do.
    final afternoon = DateTime(2025, 6, 10, 15);
    final tick = find.byKey(TodayCard.tickKey('kelly:p-dinner'));
    final row = find.byKey(TodayCard.rowKey('kelly:p-dinner'));

    Color? fill(WidgetTester tester) {
      final box = tester.widget<AnimatedContainer>(
        find.descendant(of: tick, matching: find.byType(AnimatedContainer)),
      );
      return (box.decoration! as BoxDecoration).color;
    }

    double rowOpacity(WidgetTester tester) => tester
        .widget<AnimatedOpacity>(
          find.descendant(of: row, matching: find.byType(AnimatedOpacity)),
        )
        .opacity;

    Future<void> pumpHomeAndScroll(WidgetTester tester) async {
      await pumpApp(tester, now: afternoon);
      await signInAsDemo(tester);
      await Scrollable.ensureVisible(tester.element(tick), alignment: 0.5);
      await tester.pumpAndSettle();
    }

    testWidgets('fills and pops as soon as it is tapped, and the row fades', (
      tester,
    ) async {
      await pumpHomeAndScroll(tester);
      expect(fill(tester), AppColors.coralDark.withValues(alpha: 0));
      expect(rowOpacity(tester), 1);

      await tester.tap(tick);
      await tester.pump();
      // Filled before the log is written, not once the list comes back.
      expect(fill(tester), AppColors.coralDark);
      await tester.pump(AppMotion.emphasis ~/ 4);
      expect(popScale(tester, tick), greaterThan(1.05));
      await tester.pumpAndSettle();
      expect(popScale(tester, tick), 1);
      expect(fill(tester), AppColors.coralDark);
      expect(rowOpacity(tester), TodayRow.doneOpacity);
    });

    testWidgets('under reduced motion it is done at once, without a pop', (
      tester,
    ) async {
      reduceMotion(tester);
      await pumpHomeAndScroll(tester);
      await tester.tap(tick);
      await tester.pump();
      await tester.pump(AppMotion.emphasis ~/ 4);
      expect(popScale(tester, tick), 1);
      expect(fill(tester), AppColors.coralDark);
      await tester.pumpAndSettle();
      expect(rowOpacity(tester), TodayRow.doneOpacity);
    });
  });

  group('pet switch', () {
    Finder pill(String name) => find.descendant(
      of: find.byType(PetSelector),
      matching: find.text(name),
    );

    Color pillColour(WidgetTester tester, String name) {
      final box = tester.widget<AnimatedContainer>(
        find.ancestor(of: pill(name), matching: find.byType(AnimatedContainer)),
      );
      return (box.decoration! as ShapeDecoration).color!;
    }

    testWidgets('the hero fades to the tapped pet; the pill glides', (
      tester,
    ) async {
      await pumpApp(tester);
      await signInAsDemo(tester);
      expect(find.byType(PetHero), findsOneWidget);
      expect(pillColour(tester, 'Kelly'), AppColors.yellow);
      expect(pillColour(tester, 'Soya'), AppColors.onCoralPill);

      await tester.tap(pill('Soya'));
      await tester.pump();
      await tester.pump(PetHeroSwitcher.duration ~/ 2);
      // Both heroes are up: the new one fading in over the old, which
      // stays solid (no Opacity of its own) until it is covered.
      expect(find.byType(PetHero), findsNWidgets(2));
      final fades = find.ancestor(
        of: find.byType(PetHero),
        matching: find.byType(Opacity),
      );
      expect(fades, findsOneWidget);
      final fade = tester.widget<Opacity>(fades).opacity;
      expect(fade, greaterThan(0));
      expect(fade, lessThan(1));
      await tester.pumpAndSettle();
      expect(find.byType(PetHero), findsOneWidget);
      expect(tester.widget<PetHero>(find.byType(PetHero)).pet.name, 'Soya');
      expect(pillColour(tester, 'Soya'), AppColors.yellow);
      expect(pillColour(tester, 'Kelly'), AppColors.onCoralPill);
    });

    testWidgets('under reduced motion the next pet is simply there', (
      tester,
    ) async {
      reduceMotion(tester);
      await pumpApp(tester);
      await signInAsDemo(tester);
      await tester.tap(pill('Soya'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(PetHero), findsOneWidget);
      expect(tester.widget<PetHero>(find.byType(PetHero)).pet.name, 'Soya');
      expect(pillColour(tester, 'Soya'), AppColors.yellow);
      // The fakes' own timers (a settle alone pumps no time without a
      // running animation).
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    });
  });

  group('hearts', () {
    testWidgets('a like pops the heart once', (tester) async {
      await pumpCommunity(tester);
      final card = find.widgetWithText(PostCard, 'Maya');
      final like = find.descendant(of: card, matching: find.byTooltip('Like'));
      expect(popScale(tester, like), 1);

      await tester.tap(like);
      await tester.pump();
      await tester.pump(AppMotion.short ~/ 4);
      final unlike = find.descendant(
        of: card,
        matching: find.byTooltip('Unlike'),
      );
      expect(popScale(tester, unlike), greaterThan(1.02));
      await tester.pumpAndSettle();
      expect(popScale(tester, unlike), 1);
      expect(
        find.descendant(
          of: card,
          matching: find.byIcon(Icons.favorite_rounded),
        ),
        findsOneWidget,
      );
    });

    testWidgets('saving a deal pops its heart once', (tester) async {
      await pumpStore(tester);
      final heart = find.byKey(const ValueKey('save-d-rope-tug-toy'));
      expect(popScale(tester, heart), 1);
      await tester.tap(heart);
      await tester.pump();
      await tester.pump(AppMotion.short ~/ 4);
      expect(popScale(tester, heart), greaterThan(1.02));
      await tester.pumpAndSettle();
      expect(popScale(tester, heart), 1);
    });
  });

  group('More details', () {
    Future<void> pumpFold(WidgetTester tester) async {
      var open = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => MoreDetails(
                expanded: open,
                onToggle: () => setState(() => open = !open),
                moreLabel: 'More details',
                fewerLabel: 'Fewer details',
                child: const SizedBox(height: 100, width: 100),
              ),
            ),
          ),
        ),
      );
    }

    /// The fold as drawn: the growing `AnimatedSize`, or under reduced
    /// motion (no `AnimatedSize`) the fold itself.
    double foldHeight(WidgetTester tester) {
      Finder inFold(Type type) => find.descendant(
        of: find.byType(MoreDetails),
        matching: find.byType(type),
      );
      final animated = inFold(AnimatedSize);
      final shown = animated.evaluate().isEmpty ? inFold(Offstage) : animated;
      return tester.getSize(shown).height;
    }

    testWidgets('opens over the base duration with the chevron turning', (
      tester,
    ) async {
      expect(MoreDetails.duration, AppMotion.base);
      await pumpFold(tester);
      expect(foldHeight(tester), 0);
      await tester.tap(find.byKey(MoreDetails.toggleKey));
      await tester.pump();
      await tester.pump(AppMotion.base ~/ 4);
      expect(foldHeight(tester), greaterThan(10));
      expect(foldHeight(tester), lessThan(100));
      await tester.pumpAndSettle();
      expect(foldHeight(tester), 100);
      expect(
        tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns,
        0.5,
      );
      expect(find.text('Fewer details'), findsOneWidget);
    });

    testWidgets('opens at once under reduced motion', (tester) async {
      reduceMotion(tester);
      await pumpFold(tester);
      await tester.tap(find.byKey(MoreDetails.toggleKey));
      await tester.pump();
      await tester.pump();
      expect(foldHeight(tester), 100);
    });
  });

  group('sheets', () {
    testWidgets('rise in 240 ms, drop in 180 ms, and not at all under reduced '
        'motion', (tester) async {
      late AnimationStyle style;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              style = AppMotion.sheetStyle(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(style.duration, const Duration(milliseconds: 240));
      expect(style.reverseDuration, AppMotion.short);

      reduceMotion(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              style = AppMotion.sheetStyle(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(style, AnimationStyle.noAnimation);
    });
  });
}
