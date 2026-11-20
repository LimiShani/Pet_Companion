import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';

/// A 12 px coral dot for something that is running (a walk). When it
/// appears it breathes [breaths] times, 1.6 s each, with a ring widening
/// out of it and fading, then rests as a plain dot while the clock beside
/// it goes on ticking. Under reduced motion it is the plain dot from the
/// start.
///
/// The breathing ends, rather than looping, so the rest of the screen can
/// settle while a walk runs.
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, this.size = 12, this.breaths = 3});

  final double size;

  /// How many times the dot breathes before it rests.
  final int breaths;

  /// One breath.
  static const cycle = Duration(milliseconds: 1600);

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PulseDot.cycle * widget.breaths,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!AppMotion.reduced(context)) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    // Room for the ring at its widest (2.6 times the dot).
    final box = size * 2.6;
    return SizedBox(
      width: size,
      height: size,
      child: OverflowBox(
        maxWidth: box,
        maxHeight: box,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final breathing = _controller.isAnimating;
            // Where in the current breath we are, 0 to 1.
            final t = breathing
                ? (_controller.value * widget.breaths) % 1
                : 0.0;
            final breath = math.sin(math.pi * t);
            final ring = Curves.easeOut.transform(t);
            return Stack(
              alignment: Alignment.center,
              children: [
                if (breathing)
                  Transform.scale(
                    scale: 1 + 1.6 * ring,
                    child: Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.coral.withValues(
                            alpha: 0.5 * (1 - ring),
                          ),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                Transform.scale(
                  scale: 1 + 0.25 * breath,
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.coral.withValues(
                        alpha: 1 - 0.45 * breath,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
