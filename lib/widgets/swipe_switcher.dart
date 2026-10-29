import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Turns a horizontal swipe over [child] into a step to the neighbour on
/// that side: a swipe towards the start of the screen (to the left in
/// English, to the right in Hebrew) calls [onPrevious], the neighbour on
/// the start side; a swipe towards the end calls [onNext]. The tabs of the
/// bottom bar and Home's pets are ordered start to end, so the swipe goes
/// the way the finger points.
///
/// A list that scrolls sideways inside [child] keeps its own drags: it is
/// deeper in the tree, so it wins the gesture. A short or slow movement
/// does nothing. Pass `null` for a side with no neighbour.
class SwipeSwitcher extends StatefulWidget {
  const SwipeSwitcher({
    super.key,
    required this.child,
    this.onPrevious,
    this.onNext,
  });

  final Widget child;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  /// How far the finger must travel (px), or how fast it must be going
  /// (px/s), for the movement to count.
  static const distance = 72.0;
  static const velocity = 400.0;

  @override
  State<SwipeSwitcher> createState() => _SwipeSwitcherState();
}

class _SwipeSwitcherState extends State<SwipeSwitcher> {
  double _dx = 0;

  void _end(DragEndDetails details) {
    final dx = _dx;
    _dx = 0;
    final speed = details.primaryVelocity ?? 0;
    final leftwards = dx.abs() >= SwipeSwitcher.distance
        ? dx < 0
        : speed.abs() >= SwipeSwitcher.velocity
        ? speed < 0
        : null;
    if (leftwards == null) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final towardsStart = leftwards != rtl;
    final action = towardsStart ? widget.onPrevious : widget.onNext;
    if (action == null) return;
    HapticFeedback.selectionClick();
    action();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onPrevious == null && widget.onNext == null) {
      return widget.child;
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _dx = 0,
      onHorizontalDragUpdate: (details) => _dx += details.delta.dx,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: () => _dx = 0,
      child: widget.child,
    );
  }
}
