import 'package:flutter/material.dart';

import '../../../models/pet.dart';
import '../../../theme/app_motion.dart';
import 'pet_hero.dart';

/// Home's [PetHero] for the selected pet, crossfading to the next one
/// when the pet changes: the new hero fades in while rising 6 px, the old
/// one fades out in place. Keyed by the pet's id, so an edit to the same
/// pet (a new weight) redraws the hero without a transition.
class PetHeroSwitcher extends StatelessWidget {
  const PetHeroSwitcher({super.key, required this.pet});

  final Pet pet;

  /// How far the arriving hero rises.
  static const rise = 6.0;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.short),
      switchInCurve: AppMotion.curve,
      switchOutCurve: AppMotion.curve,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: _Rise(animation: animation, child: child),
      ),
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

/// Lifts the child from [PetHeroSwitcher.rise] px below to its place as
/// [animation] runs; a leaving child (animation going back) stays put.
class _Rise extends AnimatedWidget {
  const _Rise({required Animation<double> animation, required this.child})
    : super(listenable: animation);

  final Widget child;

  Animation<double> get animation => listenable as Animation<double>;

  @override
  Widget build(BuildContext context) {
    final leaving = animation.status == AnimationStatus.reverse;
    final dy = leaving ? 0.0 : PetHeroSwitcher.rise * (1 - animation.value);
    return Transform.translate(offset: Offset(0, dy), child: child);
  }
}
