import 'package:material_ui/material_ui.dart';

/// The app's motion vocabulary: five named durations, two curves, and the
/// one switch that turns all of it off.
///
/// Every animated widget takes its duration from here through [of], so a
/// phone that asks for reduced motion (`MediaQuery.disableAnimations`,
/// "Remove animations" on Android, "Reduce motion" on iOS) gets its final
/// state at once: selected states, confirmation text and semantics stay,
/// only the movement goes.
abstract final class AppMotion {
  /// Counters flipping, a control sinking under the finger.
  static const quick = Duration(milliseconds: 140);

  /// A heart, a pet switch, a sheet closing.
  static const short = Duration(milliseconds: 180);

  /// A selection pill gliding, a section expanding.
  static const base = Duration(milliseconds: 220);

  /// A progress bar or a number settling on its new value.
  static const settle = Duration(milliseconds: 300);

  /// The few moments that earn a little overshoot (a tick, a goal reached).
  static const emphasis = Duration(milliseconds: 320);

  /// The curve of everything that is not [emphasis].
  static const curve = Curves.easeOutCubic;

  /// The curve of the [emphasis] moments: a small overshoot, then settle.
  static const emphasisCurve = Curves.easeOutBack;

  /// How far a card or button sinks while it is pressed.
  static const pressScale = 0.975;

  /// True when the phone asks for reduced motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// [duration], or no time at all under reduced motion.
  ///
  /// Not for an `AnimatedSize`, which cannot take a zero duration: leave
  /// it out under [reduced] instead, as `MoreDetails` does.
  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;

  /// How a bottom sheet rises (240 ms) and drops (180 ms): pass it as a
  /// `showModalBottomSheet`'s `sheetAnimationStyle`.
  static AnimationStyle sheetStyle(BuildContext context) => reduced(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: Duration(milliseconds: 240),
          reverseDuration: short,
        );
}
