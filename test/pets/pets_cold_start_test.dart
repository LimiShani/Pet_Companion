import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/access/access_provider.dart';
import 'package:pet_companion/auth/auth_controller.dart';
import 'package:pet_companion/auth/fake_auth_repository.dart';
import 'package:pet_companion/models/pet.dart';
import 'package:pet_companion/services/pets/data/fake_pets_repository.dart';
import 'package:pet_companion/services/pets/data/pets_repository_provider.dart';
import 'package:pet_companion/state/pets_provider.dart';

/// Pets that must be fetched, like on the real backend, counting the calls.
class _CountingPets extends FakePetsRepository {
  _CountingPets() : super(latency: Duration.zero, instant: false);

  int fetches = 0;

  @override
  Future<List<Pet>> fetchPets(String ownerId) {
    fetches++;
    return super.fetchPets(ownerId);
  }
}

/// The demo permissions, as a backend would answer them: held back until
/// the test lets them through.
class _SlowAccess implements AccessRepository {
  final _demo = FakeAccessRepository();
  final gate = Completer<void>();

  @override
  Future<AccessSnapshot> fetch(String? userId) async {
    await gate.future;
    return _demo.snapshot(userId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'a cold start fetches the pets once, also when the permissions land after',
    () async {
      final pets = _CountingPets();
      final access = _SlowAccess();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(latency: Duration.zero),
          ),
          petsRepositoryProvider.overrideWithValue(pets),
          accessRepositoryProvider.overrideWithValue(access),
        ],
      );
      addTearDown(container.dispose);
      container.listen(petsStoreProvider, (_, _) {});
      container.listen(accessProvider, (_, _) {});
      await container
          .read(authControllerProvider.notifier)
          .signIn(
            email: FakeAuthRepository.demoEmail,
            password: FakeAuthRepository.demoPassword,
          );
      await pumpEventQueue();
      expect(pets.fetches, 1, reason: 'the pets are on their way first');

      access.gate.complete();
      await container.read(accessProvider.future);
      await pumpEventQueue();

      expect(
        container.read(accessProvider).requireValue.can('pets.view'),
        isTrue,
      );
      expect(container.read(petsStoreProvider).status, PetsStatus.ready);
      expect(pets.fetches, 1);
    },
  );
}
