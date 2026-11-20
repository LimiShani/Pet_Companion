import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

/// Sinks its child a little while [pressed] is true: the press feel of a
/// card or a button ([AppMotion.pressScale] over [AppMotion.quick]).
///
/// The parent decides what "pressed" means (an InkWell's highlight, a
/// button's pressed state), so a scroll that merely passes over the
/// widget never sinks it.
///
/// The repaint boundary keeps the sinking card's repaint to itself, and
/// gives the widget a render box that hit tests can find (a bare
/// `Transform` never reports itself hit, which makes `tester.tap` on the
/// card or button warn).
class PressScale extends StatelessWidget {
  const PressScale({super.key, required this.pressed, required this.child});

  final bool pressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedScale(
        scale: pressed ? AppMotion.pressScale : 1,
        duration: AppMotion.of(context, AppMotion.quick),
        curve: AppMotion.curve,
        child: child,
      ),
    );
  }
}
