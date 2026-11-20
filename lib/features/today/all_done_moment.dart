import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/settings_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../widgets/app_icon.dart';

/// Whether the Today card marks the moment the day's last item is ticked
/// (see [AllDoneMoment]). Off until it has been tried on a phone.
final celebrateAllDoneProvider = Provider<bool>((_) => false);

/// The one small celebration: when the Today card's last item is ticked,
/// a coral check disc springs in beside the header line and fourteen
/// flecks in the brand colours rise from it and drift down, over one
/// second. Once a day: the day is remembered in the settings store, so a
/// list that is already done when Home opens stays quiet. Nothing flies
/// under reduced motion; the disc is simply there.
class AllDoneMoment extends ConsumerStatefulWidget {
  const AllDoneMoment({
    super.key,
    required this.allDone,
    required this.dayKey,
    required this.child,
  });

  /// Every item of the day is done (and there is at least one).
  final bool allDone;

  /// The day the list is of, as `yyyy-mm-dd`: the moment plays once per
  /// day.
  final String dayKey;

  /// The Today card.
  final Widget child;

  /// The settings key under which the last celebrated day is kept.
  static const settingsKey = 'today.celebrated';

  /// How long the flecks fly.
  static const duration = Duration(seconds: 1);

  /// The flecks' painter, for tests.
  static const flecksKey = Key('all-done-flecks');

  @override
  ConsumerState<AllDoneMoment> createState() => _AllDoneMomentState();
}

class _AllDoneMomentState extends ConsumerState<AllDoneMoment>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flecks = AnimationController(
    vsync: this,
    duration: AllDoneMoment.duration,
  );

  @override
  void didUpdateWidget(AllDoneMoment old) {
    super.didUpdateWidget(old);
    if (!old.allDone && widget.allDone) _celebrate();
  }

  void _celebrate() {
    final store = ref.read(settingsStoreProvider);
    if (store.read(AllDoneMoment.settingsKey) == widget.dayKey) return;
    store.write(AllDoneMoment.settingsKey, widget.dayKey);
    if (AppMotion.reduced(context)) return;
    _flecks.forward(from: 0);
  }

  @override
  void dispose() {
    _flecks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _flecks,
              builder: (context, _) => _flecks.isAnimating
                  ? CustomPaint(
                      key: AllDoneMoment.flecksKey,
                      painter: _FlecksPainter(
                        progress: _flecks.value,
                        textDirection: Directionality.of(context),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }
}

/// The check disc of the header line once the day is done: springs in
/// from nothing with a little overshoot.
class AllDoneDisc extends StatelessWidget {
  const AllDoneDisc({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.of(context, AppMotion.emphasis),
      curve: AppMotion.emphasisCurve,
      builder: (context, t, child) =>
          Transform.scale(scale: math.max(0, t), child: child),
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.coralDark,
        ),
        alignment: Alignment.center,
        child: AppIcon(
          Icons.check_rounded,
          size: size * 0.7,
          color: AppColors.white,
        ),
      ),
    );
  }
}

/// One fleck: where it flies to (from the disc, in px), how far it turns,
/// its colour, whether it is a small square rather than a dot, and its
/// delay (a fraction of the second).
class _Fleck {
  const _Fleck(
    this.dx,
    this.dy,
    this.turn,
    this.color,
    this.square,
    this.delay,
  );

  final double dx;
  final double dy;
  final double turn;
  final Color color;
  final bool square;
  final double delay;
}

class _FlecksPainter extends CustomPainter {
  const _FlecksPainter({required this.progress, required this.textDirection});

  final double progress;
  final TextDirection textDirection;

  static const _flecks = [
    _Fleck(-96, -70, 120, AppColors.coral, false, 0),
    _Fleck(-70, -96, -200, AppColors.yellow, true, 0.03),
    _Fleck(-40, -110, 90, AppColors.sage, false, 0.06),
    _Fleck(-12, -120, 160, AppColors.peach, true, 0.02),
    _Fleck(18, -112, -120, AppColors.coral, false, 0.05),
    _Fleck(46, -96, 220, AppColors.yellow, true, 0.01),
    _Fleck(72, -70, -90, AppColors.sage, false, 0.07),
    _Fleck(-120, -30, 140, AppColors.peach, true, 0.04),
    _Fleck(-56, -60, -160, AppColors.yellow, false, 0.09),
    _Fleck(-24, -80, 100, AppColors.coral, true, 0.08),
    _Fleck(8, -86, -140, AppColors.sage, false, 0.1),
    _Fleck(36, -66, 180, AppColors.peach, true, 0.06),
    _Fleck(60, -40, -100, AppColors.yellow, false, 0.11),
    _Fleck(-84, -48, 200, AppColors.coral, true, 0.12),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // From the disc beside the header line: 28 px in from the end, 26 px
    // down.
    final origin = Offset(
      textDirection == TextDirection.rtl ? 28 : size.width - 28,
      26,
    );
    final mirror = textDirection == TextDirection.rtl ? -1 : 1;
    final paint = Paint();
    for (final fleck in _flecks) {
      final t = ((progress - fleck.delay) / (1 - fleck.delay)).clamp(0.0, 1.0);
      if (t == 0) continue;
      final eased = Curves.easeOutCubic.transform(t);
      // Up and out for the first 60%, then on a little further and down.
      final rise = math.min(eased / 0.6, 1.0);
      final fall = math.max((eased - 0.6) / 0.4, 0.0);
      final x = origin.dx + mirror * fleck.dx * (0.75 * rise + 0.25 * fall);
      final y = origin.dy + fleck.dy * rise + 70 * fall;
      final opacity = t < 0.08
          ? t / 0.08
          : t < 0.6
          ? 1.0
          : 1 - (t - 0.6) / 0.4;
      paint.color = fleck.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(fleck.turn * (1 + 0.6 * fall) * math.pi / 180);
      if (fleck.square) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-3.5, -5, 7, 10),
            const Radius.circular(2),
          ),
          paint,
        );
      } else {
        canvas.drawCircle(Offset.zero, 4, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_FlecksPainter old) =>
      old.progress != progress || old.textDirection != textDirection;
}
