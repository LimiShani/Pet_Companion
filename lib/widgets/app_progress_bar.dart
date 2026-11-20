import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

/// A progress bar that settles on its [value]: it fills to it when it
/// first appears and grows (or shrinks) to a new value instead of jumping.
/// Drawn by the theme's [LinearProgressIndicator]; under reduced motion it
/// shows the value at once.
class AppProgressBar extends StatelessWidget {
  const AppProgressBar({
    super.key,
    required this.value,
    this.minHeight = 8,
    this.semanticsLabel,
    this.semanticsValue,
  });

  /// 0 to 1; anything above 1 shows a full bar.
  final double value;
  final double minHeight;
  final String? semanticsLabel;
  final String? semanticsValue;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: AppMotion.of(context, AppMotion.settle),
      curve: AppMotion.curve,
      builder: (context, shown, _) => LinearProgressIndicator(
        value: shown,
        minHeight: minHeight,
        borderRadius: BorderRadius.circular(minHeight / 2),
        semanticsLabel: semanticsLabel,
        semanticsValue: semanticsValue,
      ),
    );
  }
}
