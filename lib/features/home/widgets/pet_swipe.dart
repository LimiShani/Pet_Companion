import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/pets_provider.dart';
import '../../../widgets/swipe_switcher.dart';

/// A sideways swipe over [child] selects the neighbouring pet in the pill
/// row, on the side the finger points to ([SwipeSwitcher]). On Home it
/// covers the pill row itself and the hero. Nothing at either end of the
/// row, and nothing with one pet.
class PetSwipe extends ConsumerWidget {
  const PetSwipe({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pets = ref.watch(petsProvider);
    final selectedId = ref.watch(selectedPetProvider.select((pet) => pet.id));
    final current = pets.indexWhere((p) => p.id == selectedId);

    VoidCallback? neighbour(int steps) {
      final index = current + steps;
      if (current < 0 || index < 0 || index >= pets.length) return null;
      return () =>
          ref.read(selectedPetIdProvider.notifier).select(pets[index].id);
    }

    return SwipeSwitcher(
      onPrevious: neighbour(-1),
      onNext: neighbour(1),
      child: child,
    );
  }
}
