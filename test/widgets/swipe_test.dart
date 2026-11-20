import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/features/home/widgets/pet_hero.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/widgets/app_bottom_nav.dart';
import 'package:pet_companion/widgets/coral_segmented_control.dart';
import 'package:pet_companion/widgets/pet_selector.dart';
import 'package:pet_companion/widgets/swipe_switcher.dart';

import '../helpers.dart';

/// Swiping sideways: over the pets' pills or the hero it steps to the
/// neighbouring pet, over a pill menu to the neighbouring segment, on a
/// tab's root page to the neighbouring tab, always the way the finger
/// points (so mirrored in Hebrew), going round at either end, and never
/// from a page open inside a tab.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('SwipeSwitcher', () {
    Future<(List<String>, Finder)> pump(
      WidgetTester tester, {
      TextDirection direction = TextDirection.ltr,
    }) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: direction,
            child: SwipeSwitcher(
              onPrevious: () => calls.add('previous'),
              onNext: () => calls.add('next'),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      return (calls, find.byType(SwipeSwitcher));
    }

    testWidgets('a swipe goes to the neighbour on that side', (tester) async {
      final (calls, area) = await pump(tester);
      await tester.fling(area, const Offset(-200, 0), 800);
      await tester.pump();
      expect(calls, ['previous']);
      await tester.fling(area, const Offset(200, 0), 800);
      await tester.pump();
      expect(calls, ['previous', 'next']);
    });

    testWidgets('in Hebrew the sides are mirrored', (tester) async {
      final (calls, area) = await pump(tester, direction: TextDirection.rtl);
      await tester.fling(area, const Offset(-200, 0), 800);
      await tester.pump();
      expect(calls, ['next']);
      await tester.fling(area, const Offset(200, 0), 800);
      await tester.pump();
      expect(calls, ['next', 'previous']);
    });

    testWidgets('a short slow movement does nothing', (tester) async {
      final (calls, area) = await pump(tester);
      await tester.drag(area, const Offset(-30, 0));
      await tester.pump();
      expect(calls, isEmpty);
    });

    test('a step goes round at either end', () {
      expect(SwipeSwitcher.looped(2, 5, 1), 3);
      expect(SwipeSwitcher.looped(2, 5, -1), 1);
      expect(SwipeSwitcher.looped(4, 5, 1), 0);
      expect(SwipeSwitcher.looped(0, 5, -1), 4);
      // Nowhere else to go.
      expect(SwipeSwitcher.looped(0, 1, 1), isNull);
      expect(SwipeSwitcher.looped(-1, 5, 1), isNull);
    });
  });

  group('a pill menu', () {
    Future<int Function()> pumpMenu(
      WidgetTester tester, {
      List<String> labels = const ['Feed', 'Chat', 'Guides'],
      TextDirection direction = TextDirection.ltr,
    }) async {
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: direction,
              child: Center(
                child: SizedBox(
                  width: 300,
                  child: StatefulBuilder(
                    builder: (context, setState) => CoralSegmentedControl(
                      labels: labels,
                      selectedIndex: selected,
                      onChanged: (i) => setState(() => selected = i),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return () => selected;
    }

    Future<void> swipe(WidgetTester tester, double dx) async {
      await tester.fling(
        find.byType(CoralSegmentedControl),
        Offset(dx, 0),
        900,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a swipe steps along the menu and goes round', (tester) async {
      final selected = await pumpMenu(tester);
      await swipe(tester, 200);
      expect(selected(), 1);
      await swipe(tester, 200);
      expect(selected(), 2);
      await swipe(tester, 200);
      expect(selected(), 0);
      await swipe(tester, -200);
      expect(selected(), 2);
    });

    testWidgets('in Hebrew the menu is mirrored and so is the swipe', (
      tester,
    ) async {
      final selected = await pumpMenu(tester, direction: TextDirection.rtl);
      await swipe(tester, -200);
      expect(selected(), 1);
      await swipe(tester, 200);
      expect(selected(), 0);
      await swipe(tester, 200);
      expect(selected(), 2);
    });

    testWidgets('a menu of one has nowhere to go', (tester) async {
      final selected = await pumpMenu(tester, labels: const ['Feed']);
      await swipe(tester, 200);
      expect(selected(), 0);
    });
  });

  group('in the app', () {
    /// The middle of the current tab's page, clear of the header and bar.
    Offset middle(WidgetTester tester) {
      final size = tester.getSize(find.byType(MaterialApp));
      return Offset(size.width / 2, size.height * 0.55);
    }

    Future<void> swipe(WidgetTester tester, double dx) async {
      await tester.flingFrom(middle(tester), Offset(dx, 0), 900);
      await tester.pumpAndSettle();
    }

    int tab(WidgetTester tester) =>
        tester.widget<AppBottomNav>(find.byType(AppBottomNav)).currentIndex;

    /// The tabs in the bar, Home first.
    const lastTab = 4;

    testWidgets('on a root page a swipe goes round the bar', (tester) async {
      await pumpApp(tester);
      await signInAsDemo(tester);
      expect(tab(tester), 0);

      // From Home, the first tab, round to Store, the last.
      await swipe(tester, -250);
      expect(tab(tester), lastTab);
      await swipe(tester, 250);
      expect(tab(tester), 0);
      await swipe(tester, 250);
      expect(tab(tester), 1);
      await swipe(tester, -250);
      expect(tab(tester), 0);
    });

    testWidgets('in Hebrew the bar is mirrored and so is the swipe', (
      tester,
    ) async {
      await pumpApp(tester, language: AppLanguage.hebrew);
      await signInAsDemo(tester);
      await swipe(tester, 250);
      expect(tab(tester), lastTab);
      await swipe(tester, -250);
      expect(tab(tester), 0);
    });

    testWidgets('on every tab a swipe over the menu stays on the tab', (
      tester,
    ) async {
      await pumpApp(tester);
      await signInAsDemo(tester);
      final menu = find.byType(CoralSegmentedControl);
      CoralSegmentedControl shown() =>
          tester.widget<CoralSegmentedControl>(menu);

      for (var index = 1; index <= lastTab; index++) {
        final bar = tester.widget<AppBottomNav>(find.byType(AppBottomNav));
        bar.onSelect(index);
        await tester.pumpAndSettle();
        expect(tab(tester), index);
        expect(menu, findsOneWidget, reason: 'tab $index');
        final count = shown().labels.length;
        final first = shown().selectedIndex;

        await tester.fling(menu, const Offset(250, 0), 900);
        await tester.pumpAndSettle();
        expect(tab(tester), index, reason: 'tab $index');
        expect(shown().selectedIndex, (first + 1) % count);

        await tester.fling(menu, const Offset(-250, 0), 900);
        await tester.pumpAndSettle();
        expect(tab(tester), index, reason: 'tab $index');
        expect(shown().selectedIndex, first);
      }
    });

    testWidgets('a row of chips that fits does not change the tab', (
      tester,
    ) async {
      await pumpApp(tester, size: const Size(2400, 844));
      await signInAsDemo(tester);
      tester.widget<AppBottomNav>(find.byType(AppBottomNav)).onSelect(lastTab);
      await tester.pumpAndSettle();
      final row = find
          .ancestor(
            of: find.byType(ChoiceChip).first,
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: row, matching: find.byType(Scrollable)),
          )
          .position;
      expect(position.maxScrollExtent, 0);

      await tester.fling(row, const Offset(250, 0), 900);
      await tester.pumpAndSettle();
      expect(tab(tester), lastTab);
    });

    testWidgets('over the hero a swipe steps to the next pet', (tester) async {
      await pumpApp(tester);
      await signInAsDemo(tester);
      final hero = find.byType(PetHero);
      expect(tester.widget<PetHero>(hero).pet.name, 'Kelly');
      await tester.fling(hero, const Offset(250, 0), 900);
      await tester.pumpAndSettle();
      expect(tester.widget<PetHero>(hero).pet.name, 'Soya');
      // Soya is the last pet: round to Kelly.
      await tester.fling(hero, const Offset(250, 0), 900);
      await tester.pumpAndSettle();
      expect(tester.widget<PetHero>(hero).pet.name, 'Kelly');
      // And the other way, from Kelly round to Soya.
      await tester.fling(hero, const Offset(-250, 0), 900);
      await tester.pumpAndSettle();
      expect(tester.widget<PetHero>(hero).pet.name, 'Soya');
      await tester.fling(hero, const Offset(250, 0), 900);
      await tester.pumpAndSettle();
      expect(tester.widget<PetHero>(hero).pet.name, 'Kelly');
      // The tab did not change under the hero's swipe.
      expect(find.byType(PetHero), findsOneWidget);

      // The pill row above the hero switches pets too.
      await tester.fling(find.byType(PetSelector), const Offset(250, 0), 900);
      await tester.pumpAndSettle();
      expect(tester.widget<PetHero>(hero).pet.name, 'Soya');
      expect(find.byType(PetHero), findsOneWidget);
      // The fakes' own timers.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    });
  });
}
