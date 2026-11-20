import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';

/// The body of a dashboard card while its data loads: two soft bars in
/// the card's own colour with a slow shine passing over them [sweeps]
/// times, after which the bars simply wait. It only shows after [delay],
/// so a card whose data is there in a moment (the usual case) stays a
/// quiet blank instead of flickering. Under reduced motion the bars are
/// still from the start.
///
/// The shine ends, rather than looping, so a page whose card is slow to
/// load can still settle.
class CardSkeleton extends StatefulWidget {
  const CardSkeleton({
    super.key,
    this.height = 56,
    this.delay = const Duration(milliseconds: 250),
    this.sweeps = 3,
  });

  /// The height of the card body it stands in for.
  final double height;

  /// How long the blank lasts before the bars show.
  final Duration delay;

  /// How many times the shine passes before the bars rest.
  final int sweeps;

  /// One pass of the shine.
  static const sweep = Duration(milliseconds: 1400);

  /// The bars, for tests.
  static const barsKey = Key('card-skeleton-bars');

  @override
  State<CardSkeleton> createState() => _CardSkeletonState();
}

class _CardSkeletonState extends State<CardSkeleton>
    with SingleTickerProviderStateMixin {
  // Made up front: a skeleton that is gone before its delay is up must
  // still have something to dispose.
  late final AnimationController _shine;
  Timer? _timer;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _shine = AnimationController(
      vsync: this,
      duration: CardSkeleton.sweep * widget.sweeps,
    );
    _timer = Timer(widget.delay, () {
      if (!mounted) return;
      setState(() => _shown = true);
      if (!AppMotion.reduced(context)) _shine.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return SizedBox(height: widget.height);
    final bar = AppColors.white.withValues(alpha: 0.45);
    Widget line(double widthFactor, double height) => FractionallySizedBox(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: bar,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    );
    final bars = Column(
      key: CardSkeleton.barsKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [line(0.38, 12), const SizedBox(height: 10), line(0.62, 22)],
    );
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _shine,
        child: bars,
        builder: (context, child) {
          if (!_shine.isAnimating) return child!;
          final t = (_shine.value * widget.sweeps) % 1;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment(-1 + 4 * t - 2, 0),
              end: Alignment(1 + 4 * t - 2, 0),
              colors: [
                AppColors.white.withValues(alpha: 0),
                AppColors.white.withValues(alpha: 0.55),
                AppColors.white.withValues(alpha: 0),
              ],
              stops: const [0.2, 0.5, 0.8],
            ).createShader(bounds),
            child: child,
          );
        },
      ),
    );
  }
}
