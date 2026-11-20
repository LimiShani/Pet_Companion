import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

/// Pops [child] once (1 → [peak] → 1) each time [on] turns true: a heart
/// filling, a tick landing, a deal saved. Nothing plays on the first
/// build, so a list of already liked posts stays still, and nothing plays
/// under reduced motion.
class PopScale extends StatefulWidget {
  const PopScale({
    super.key,
    required this.on,
    required this.child,
    this.peak = 1.1,
    this.duration = AppMotion.short,
  });

  /// The state that pops when it turns true.
  final bool on;
  final Widget child;

  /// How big the child gets at the top of the pop.
  final double peak;

  /// How long the whole pop takes (up fast, back down gently).
  final Duration duration;

  @override
  State<PopScale> createState() => _PopScaleState();
}

class _PopScaleState extends State<PopScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didUpdateWidget(PopScale old) {
    super.didUpdateWidget(old);
    _controller.duration = widget.duration;
    if (!old.on && widget.on && !AppMotion.reduced(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeOut.transform(_controller.value);
        final scale = _controller.isAnimating
            ? 1 + (widget.peak - 1) * math.sin(math.pi * t)
            : 1.0;
        return Transform.scale(scale: scale, child: child);
      },
    );
  }
}
