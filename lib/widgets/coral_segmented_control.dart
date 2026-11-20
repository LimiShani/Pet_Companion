import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import './swipe_switcher.dart';

/// The app's one segmented control: a pill track with a yellow pill for the
/// selected segment. On the coral header (the `bottom` of a CoralHeader,
/// "Feed | Chat | Guides") the track is translucent dark with white text;
/// on a cream page ([onSurface]) it is a light band with ink text, so the
/// two switches read as the same control.
///
/// The yellow pill glides to the tapped segment ([AppMotion.base]); the
/// labels stay where they are and the selected state changes at once. A
/// sideways swipe over the control steps to the segment on that side,
/// going round at either end ([SwipeSwitcher]), and not to another tab.
class CoralSegmentedControl extends StatelessWidget {
  const CoralSegmentedControl({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.onSurface = false,
    this.keys,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// True on a cream page, below the header.
  final bool onSurface;

  /// One key per segment, for tests.
  final List<Key>? keys;

  /// The yellow pill, for tests.
  static const selectedPillKey = Key('segmented-selected-pill');

  /// The track of the on-page variant.
  static const _surfaceTrack = Color(0xFFFFF3D6);

  @override
  Widget build(BuildContext context) {
    final count = labels.length;
    // -1 is the first segment, +1 the last, whatever the direction.
    final x = count > 1 ? -1 + 2 * selectedIndex / (count - 1) : 0.0;
    final duration = AppMotion.of(context, AppMotion.base);
    VoidCallback? step(int steps) {
      final next = SwipeSwitcher.looped(selectedIndex, count, steps);
      return next == null ? null : () => onChanged(next);
    }

    final track = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: onSurface ? _surfaceTrack : AppColors.onCoralPill,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: AlignmentDirectional(x, 0),
              duration: duration,
              curve: AppMotion.curve,
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: const DecoratedBox(
                  key: selectedPillKey,
                  decoration: ShapeDecoration(
                    color: AppColors.yellow,
                    shape: StadiumBorder(),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < count; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selectedIndex,
                    child: Material(
                      key: keys?[i],
                      color: Colors.transparent,
                      shape: const StadiumBorder(),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => onChanged(i),
                        child: Padding(
                          // Four sections ("Feed | Chat | Outside | Guides")
                          // need the room on a 320 px phone.
                          padding: EdgeInsets.symmetric(
                            horizontal: count > 3 ? 3 : 8,
                            vertical: 9,
                          ),
                          child: AnimatedDefaultTextStyle(
                            duration: duration,
                            curve: AppMotion.curve,
                            style: AppText.body.copyWith(
                              fontWeight: FontWeight.w800,
                              color: i == selectedIndex || onSurface
                                  ? AppColors.ink
                                  : AppColors.white,
                            ),
                            child: Text(
                              labels[i],
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return SwipeSwitcher(onPrevious: step(-1), onNext: step(1), child: track);
  }
}
