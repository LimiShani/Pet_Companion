import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_motion.dart';
import 'brand.dart';

/// The WeGotPets mark as a loader: the loop breathes while the four toes hop
/// one after another, on a 1.6 s cycle. For a full-page wait (a tab's
/// first load, a sheet fetching its data); a card that is loading shows a
/// [CardSkeleton] instead. Under reduced motion it is the still mark.
///
/// Decorative, like the mark itself: the page around it says what loads.
class AppLoader extends StatefulWidget {
  const AppLoader({super.key, this.size = 56, this.tone = BrandTone.color});

  final double size;
  final BrandTone tone;

  /// One cycle of the breath and the hops.
  static const cycle = Duration(milliseconds: 1600);

  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppLoader.cycle,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final white = widget.tone == BrandTone.white;
    Widget part(String path, String fill) => SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="$_viewBox">'
      '<path fill="${white ? '#FFFFFF' : fill}" d="$path"/></svg>',
      width: size,
      height: size,
      excludeFromSemantics: true,
    );
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          return Stack(
            children: [
              Transform.scale(
                scale: 1 + 0.045 * math.sin(math.pi * t),
                child: part(_loop, '#F56F51'),
              ),
              for (var i = 0; i < _toes.length; i++)
                Transform.translate(
                  offset: Offset(0, _hop(t, i) * size),
                  child: part(_toes[i].$1, _toes[i].$2),
                ),
            ],
          );
        },
      ),
    );
  }

  /// How far toe [i] is off the ground at [t] (0 to 1 of the cycle), as a
  /// fraction of the mark's size: up and down within 60% of the cycle,
  /// each toe 0.12 s after the one before.
  static double _hop(double t, int i) {
    const delay = 0.12 / 1.6;
    const hop = 22 / 420;
    final phase = (t - i * delay) % 1;
    if (phase >= 0.6) return 0;
    return -hop * math.sin(math.pi * phase / 0.6);
  }

  static const _viewBox = '40 40 432 420';

  static const _loop =
      'M155.8 442.3c-7.9-1.1-23-5.5-30.3-8.8-22.7-10.3-43.2-32.7-51.6-56.6-4.1-11.7-5.1-30.4-2.2-41.8 6.1-23.9 24.8-47 63.1-77.7 22.2-17.8 39.7-29.8 53.1-36.2 47.5-22.9 96.9-18.3 140.6 12.9 16.3 11.7 44.8 41.9 42 44.5-.6.5-4.1 1.9-7.7 3.1-6.5 2.1-27.1 11.8-34.3 16.3l-3.7 2.2-9.5-9.6c-24.2-24.5-46.4-34.6-72.5-33.1-29.2 1.7-59.1 19-81.7 47.3-20.2 25.3-22.6 50.1-6.8 70.2 15.2 19.3 45.9 21.8 77.1 6.3 11.6-5.8 21.7-13.1 54.6-39.7 27.6-22.3 37.8-29.7 52.2-38.1 34.8-20.2 65.5-23.2 90.6-9 15.8 9 30.5 29.8 30.6 43.3.1 8.3-1.7 8.4-14 .9-22.7-13.8-44.7-16.5-66.1-7.9-10.1 4.1-24.3 14.5-48.5 35.6-34.6 30.2-54.7 44.4-81.4 57.4-28.9 14-49.6 19.3-74.6 19-8.5-.1-17-.4-19-.7zM382.6 434.9c-10.8-2.8-13.6-3.9-21.9-9.2-13.9-8.8-30.3-27.7-32.2-37.3-.7-3.3.2-4.2 12.7-14.5 7.4-6.1 14.1-11 15.1-11s4.6 4.5 8.1 9.9c9.9 15.3 16.8 20.1 29 20.1 7.5 0 11.7-1.7 16.3-6.8 4.7-5.1 5.8-8 5.8-14.8 0-7.5-3.1-14.1-10.4-21.9-7.8-8.4-6.7-11.8 3.7-11.8 20.9.1 47 15.2 51 29.5 4.4 16-3.8 39.6-18.6 53.1-15.9 14.6-37.6 20-58.7 14.7z';

  /// The four toes, left to right, each with its brand colour.
  static const _toes = [
    (
      'M90.7 256.7c-12.8-4.2-25.7-15.9-32.4-29.6-13-26.4-9.1-58.2 9.1-73.1 9.7-8 27.5-11 39.7-6.6 21.5 7.7 37.5 30 40.3 56.4 3 27.9-17 53-43.2 54.2-5 .2-10.5-.3-13.5-1.3z',
      '#F56F51',
    ),
    (
      'M188.8 190.1c-16.3-5-32-19.8-41.5-39.1-21.7-43.9-7.1-91 30.2-97.7 34.6-6.2 66.5 30.5 66.5 76.7 0 37.1-17.4 61.4-43.5 61.1-4.8-.1-10-.5-11.7-1z',
      '#A7B882',
    ),
    (
      'M297.1 191.2c-11.8-2.4-21.5-10.1-27.3-21.7-18.5-36.6-2.6-93.2 31.3-111 27.3-14.4 55.6-2.6 66.8 27.9 3.5 9.5 3.8 33.2.6 44.9-3.1 11.6-11.8 28.3-19.4 37.4-13.9 16.8-35.2 26-51.9 22.5z',
      '#FFD27A',
    ),
    (
      'M389.2 256.7c-9.2-2.1-15.4-5.6-21.5-12.1-14.1-15.3-15.5-40.1-3.6-64.2 5.7-11.5 18.3-25.3 27.2-29.9 16.5-8.4 34.2-7.1 46.1 3.4 21.2 18.7 20 60.9-2.6 85.6-13.2 14.5-29.9 20.8-45.6 17.2z',
      '#5B4636',
    ),
  ];
}
