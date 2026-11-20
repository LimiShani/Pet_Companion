import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Turns a horizontal swipe over [child] into a step to the neighbour on
/// that side: a swipe towards the start of the screen (to the left in
/// English, to the right in Hebrew) calls [onPrevious], the neighbour on
/// the start side; a swipe towards the end calls [onNext]. The tabs of the
/// bottom bar and Home's pets are ordered start to end, so the swipe goes
/// the way the finger points.
///
/// Every swipe in the app goes round: the first item's neighbour on the
/// start side is the last one ([looped]).
///
/// A list that scrolls sideways inside [child] keeps its own drags: it is
/// deeper in the tree, so it wins the gesture. A short or slow movement
/// does nothing. Pass `null` for a side with no neighbour. The gesture is
/// left out of the semantics: everything it reaches has its own button.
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

  /// For a row of chips that scrolls sideways under a page with a swipe.
  /// A row that fits would otherwise have nothing to scroll and let the
  /// finger through, so a swipe on its chips would change the page.
  static const chipRowPhysics = AlwaysScrollableScrollPhysics();

  /// The place [steps] away from [index] among [count] items, going round
  /// at either end, or null when there is nowhere else to go.
  static int? looped(int index, int count, int steps) =>
      index < 0 || count < 2 ? null : (index + steps) % count;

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
      excludeFromSemantics: true,
      onHorizontalDragStart: (_) => _dx = 0,
      onHorizontalDragUpdate: (details) => _dx += details.delta.dx,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: () => _dx = 0,
      child: widget.child,
    );
  }
}
