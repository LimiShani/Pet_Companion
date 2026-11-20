import 'package:material_ui/material_ui.dart';

import '../../../models/pet.dart';
import '../../../theme/app_motion.dart';
import 'pet_hero.dart';

/// Home's [PetHero] for the selected pet, fading to the next one when the
/// pet changes: the new hero fades in over the old one while rising 6 px,
/// and the old one stays solid underneath until it is covered. (A true
/// crossfade dips both to half opacity in the middle, which reads as a
/// blink.) Keyed by the pet's id, so an edit to the same pet (a new
/// weight) redraws the hero without a transition.
class PetHeroSwitcher extends StatelessWidget {
  const PetHeroSwitcher({super.key, required this.pet});

  final Pet pet;

  /// How far the arriving hero rises.
  static const rise = 6.0;

  /// How long the arriving hero takes to cover the old one.
  static const duration = AppMotion.quick;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, duration),
      switchInCurve: AppMotion.curve,
      switchOutCurve: AppMotion.curve,
      transitionBuilder: (child, animation) =>
          _Arrive(animation: animation, child: child),
      // The old hero below, the new one on top.
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      child: KeyedSubtree(
        key: ValueKey(pet.id),
        child: PetHero(pet: pet),
      ),
    );
  }
}

/// Fades the arriving child in while lifting it from
/// [PetHeroSwitcher.rise] px below; a leaving child (animation going back)
/// stays solid and still until it is dropped.
class _Arrive extends AnimatedWidget {
  const _Arrive({required Animation<double> animation, required this.child})
    : super(listenable: animation);

  final Widget child;

  Animation<double> get animation => listenable as Animation<double>;

  @override
  Widget build(BuildContext context) {
    final leaving =
        animation.status == AnimationStatus.reverse ||
        animation.status == AnimationStatus.dismissed;
    if (leaving) return child;
    return Opacity(
      opacity: animation.value,
      child: Transform.translate(
        offset: Offset(0, PetHeroSwitcher.rise * (1 - animation.value)),
        child: child,
      ),
    );
  }
}
