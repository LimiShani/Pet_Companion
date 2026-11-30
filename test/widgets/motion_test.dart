import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/presentation/dashboard_card.dart';
import 'package:pet_companion/theme/app_colors.dart';
import 'package:pet_companion/theme/app_motion.dart';
import 'package:pet_companion/theme/app_theme.dart';
import 'package:pet_companion/widgets/app_bottom_nav.dart';
import 'package:pet_companion/widgets/app_toast.dart';
import 'package:pet_companion/widgets/coral_segmented_control.dart';
import 'package:pet_companion/widgets/wegotpets_icon.dart';
import 'package:pet_companion/widgets/primary_button.dart';

import '../helpers.dart';

/// The motion of batch 1: the two gliding pills, the press feel and the
/// toasts, and that all of it collapses under reduced motion.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  /// Asks for reduced motion for the rest of the test.
  void reduceMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  Future<void> pumpSegments(
    WidgetTester tester, {
    TextDirection direction = TextDirection.ltr,
  }) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Directionality(
            textDirection: direction,
            child: Center(
              child: SizedBox(
                width: 300,
                child: StatefulBuilder(
                  builder: (context, setState) => CoralSegmentedControl(
                    labels: const ['Feed', 'Chat', 'Guides'],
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
  }

  Rect pill(WidgetTester tester) =>
      tester.getRect(find.byKey(CoralSegmentedControl.selectedPillKey));
  Rect track(WidgetTester tester) =>
      tester.getRect(find.byType(CoralSegmentedControl));

  group('segmented control', () {
    testWidgets('the pill glides to the tapped segment', (tester) async {
      await pumpSegments(tester);
      final start = pill(tester);
      expect(start.left, track(tester).left + 4);
      expect(start.width, closeTo((300 - 8) / 3, 0.5));

      await tester.tap(find.text('Guides'));
      await tester.pump();
      await tester.pump(AppMotion.base ~/ 4);
      final midway = pill(tester);
      expect(midway.left, greaterThan(start.left + 20));
      expect(midway.right, lessThan(track(tester).right - 20));

      await tester.pumpAndSettle();
      expect(pill(tester).right, closeTo(track(tester).right - 4, 0.5));
      // The labels did not move.
      expect(
        tester.getCenter(find.text('Guides')).dx,
        closeTo(pill(tester).center.dx, 0.5),
      );
    });

    testWidgets('right to left, the first segment is at the right edge', (
      tester,
    ) async {
      await pumpSegments(tester, direction: TextDirection.rtl);
      expect(pill(tester).right, closeTo(track(tester).right - 4, 0.5));
      await tester.tap(find.text('Guides'));
      await tester.pumpAndSettle();
      expect(pill(tester).left, closeTo(track(tester).left + 4, 0.5));
    });

    testWidgets('under reduced motion the pill is there at once', (
      tester,
    ) async {
      reduceMotion(tester);
      await pumpSegments(tester);
      await tester.tap(find.text('Guides'));
      await tester.pump();
      await tester.pump();
      expect(pill(tester).right, closeTo(track(tester).right - 4, 0.5));
    });
  });

  group('bottom navigation', () {
    testWidgets('one pill glides to the tapped tab and takes its colour', (
      tester,
    ) async {
      await pumpApp(tester);
      await signInAsDemo(tester);
      final nav = find.byType(AppBottomNav);
      Rect navPill() =>
          tester.getRect(find.byKey(AppBottomNav.selectedPillKey));
      Color? navPillColour() {
        final box = tester.widget<AnimatedContainer>(
          find.byKey(AppBottomNav.selectedPillKey),
        );
        return (box.decoration! as ShapeDecoration).color;
      }

      Finder icon(WeGotPetsGlyph glyph) => find.descendant(
        of: nav,
        matching: find.byWidgetPredicate(
          (w) => w is WeGotPetsIcon && w.glyph == glyph,
        ),
      );
      expect(find.byKey(AppBottomNav.selectedPillKey), findsOneWidget);
      expect(
        navPill().center.dx,
        closeTo(tester.getCenter(icon(WeGotPetsGlyph.home)).dx, 0.5),
      );

      await tester.tap(find.descendant(of: nav, matching: find.text('Health')));
      await tester.pump();
      await tester.pump(AppMotion.base ~/ 4);
      final midway = navPill().center.dx;
      expect(
        midway,
        greaterThan(tester.getCenter(icon(WeGotPetsGlyph.home)).dx + 10),
      );
      expect(
        midway,
        lessThan(tester.getCenter(icon(WeGotPetsGlyph.health)).dx - 10),
      );

      await tester.pumpAndSettle();
      expect(
        navPill().center.dx,
        closeTo(tester.getCenter(icon(WeGotPetsGlyph.health)).dx, 0.5),
      );
      expect(navPillColour(), AppColors.peach);
      expect(find.byKey(AppBottomNav.selectedPillKey), findsOneWidget);
    });
  });

  group('press feel', () {
    double cardScale(WidgetTester tester) => tester
        .widget<AnimatedScale>(
          find.descendant(
            of: find.byType(DashboardCard),
            matching: find.byType(AnimatedScale),
          ),
        )
        .scale;

    Future<void> pumpCard(WidgetTester tester, {VoidCallback? onTap}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(20),
                child: DashboardCard(
                  color: AppColors.sage,
                  iconAsset: 'assets/images/icon_feeding.svg',
                  title: 'Feeding',
                  onTap: onTap,
                  child: const Text('640 cal'),
                ),
              ),
            ),
          ),
        );

    testWidgets('a card that opens a page sinks under the finger', (
      tester,
    ) async {
      await pumpCard(tester, onTap: () {});
      expect(cardScale(tester), 1);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(DashboardCard)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(cardScale(tester), AppMotion.pressScale);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(cardScale(tester), 1);
    });

    testWidgets('a card with nothing to open stays still', (tester) async {
      await pumpCard(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(DashboardCard)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(cardScale(tester), 1);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('the primary button sinks while pressed', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: PrimaryButton(label: 'Save', onPressed: () => taps++),
            ),
          ),
        ),
      );
      double scale() =>
          tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
      expect(scale(), 1);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PrimaryButton)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(scale(), AppMotion.pressScale);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(scale(), 1);
      expect(taps, 1);
    });
  });

  group('toasts', () {
    testWidgets('a success toast shows the check disc and its action works', (
      tester,
    ) async {
      var undone = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showAppToast(
                    context,
                    'Walk saved',
                    kind: AppToastKind.success,
                    actionLabel: 'Undo',
                    onAction: () => undone = true,
                  ),
                  child: const Text('Save'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Walk saved'), findsOneWidget);
      expect(find.byKey(AppToastContent.successIconKey), findsOneWidget);
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.content, isA<AppToastContent>());
      // White on cream, ink text: the theme's toast look.
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(SnackBar),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, AppColors.white);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(undone, isTrue);
    });

    testWidgets('a plain toast is just the text', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showAppToast(context, 'Saved'),
                  child: const Text('Go'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Go'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Saved'), findsOneWidget);
      expect(find.byKey(AppToastContent.successIconKey), findsNothing);
    });
  });
}
