import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/features/home/widgets/pet_hero.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/widgets/app_bottom_nav.dart';
import 'package:pet_companion/widgets/pet_selector.dart';
import 'package:pet_companion/widgets/swipe_switcher.dart';

import '../helpers.dart';

/// Swiping sideways: over the hero it steps to the neighbouring pet, on a
/// tab's root page to the neighbouring tab, always the way the finger
/// points (so mirrored in Hebrew), and never from a page open inside a
/// tab.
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
  });

  group('in the app', () {
    Finder navLabel(String label) => find.descendant(
      of: find.byType(AppBottomNav),
      matching: find.text(label),
    );

    /// The middle of the current tab's page, clear of the header and bar.
    Offset middle(WidgetTester tester) {
      final size = tester.getSize(find.byType(MaterialApp));
      return Offset(size.width / 2, size.height * 0.55);
    }

    Future<void> swipe(WidgetTester tester, double dx) async {
      await tester.flingFrom(middle(tester), Offset(dx, 0), 900);
      await tester.pumpAndSettle();
    }

    testWidgets('on a root page a swipe steps along the bar', (tester) async {
      await pumpApp(tester);
      await signInAsDemo(tester);
      final en = lookupAppL10n(const Locale('en'));

      // Home is the first tab: nothing on its start side.
      await swipe(tester, -250);
      expect(find.text(en.homeFeeding), findsOneWidget);
      await swipe(tester, 250);
      expect(find.text(en.homeFeeding), findsNothing);
      expect(navLabel(en.navHealth), findsOneWidget);
      // One more: Health to Community.
      await swipe(tester, 250);
      await swipe(tester, -250);
      expect(find.byType(AppBottomNav), findsOneWidget);
    });

    testWidgets('over the hero a swipe steps to the next pet', (tester) async {
      await pumpApp(tester);
      await signInAsDemo(tester);
      final hero = find.byType(PetHero);
      expect(tester.widget<PetHero>(hero).pet.name, 'Kelly');
      await tester.fling(hero, const Offset(250, 0), 900);
      await tester.pumpAndSettle();
      expect(tester.widget<PetHero>(hero).pet.name, 'Soya');
      // Soya is the last pet: nothing on the end side.
      await tester.fling(hero, const Offset(250, 0), 900);
      await tester.pumpAndSettle();
      expect(tester.widget<PetHero>(hero).pet.name, 'Soya');
      await tester.fling(hero, const Offset(-250, 0), 900);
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
