import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/auth/auth_controller.dart';
import 'package:pet_companion/auth/fake_auth_repository.dart';
import 'package:pet_companion/l10n/settings_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer containerWith(
    MemorySettingsStore store, {
    Future<void> Function()? emptyPhotos,
  }) {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(latency: Duration.zero),
        ),
        settingsStoreProvider.overrideWithValue(store),
        emptyPhotoCacheProvider.overrideWithValue(emptyPhotos),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Map<String, String> accountAndPhone() => {
    'usage_counts.tally': '{"home.open":3}',
    'care.walk.kelly': '{"startedAt":"2026-11-01T08:00:00Z"}',
    'notifications.done.queue.r1': 'done',
    'crash_reports.queue': '[{"message":"x"}]',
    // Kept for every account together until December 2026, then per account.
    'contactSwap.phone': '+972501234567',
    'contactSwap.phone.demo': '+972501234567',
    'app.language': 'he',
  };

  test(
    'signing out forgets the account on the phone and keeps the phone\'s own choices',
    () async {
      final store = MemorySettingsStore(accountAndPhone());
      var photosEmptied = 0;
      final container = containerWith(
        store,
        emptyPhotos: () async => photosEmptied++,
      );
      await container
          .read(authControllerProvider.notifier)
          .signIn(
            email: FakeAuthRepository.demoEmail,
            password: FakeAuthRepository.demoPassword,
          );

      expect(
        await container.read(authControllerProvider.notifier).signOut(),
        isTrue,
      );

      expect(store.values, {'app.language': 'he'});
      expect(photosEmptied, 1);
    },
  );

  test('deleting the account forgets it too', () async {
    final store = MemorySettingsStore(accountAndPhone());
    var photosEmptied = 0;
    final container = containerWith(
      store,
      emptyPhotos: () async => photosEmptied++,
    );
    await container
        .read(authControllerProvider.notifier)
        .signIn(
          email: FakeAuthRepository.demoEmail,
          password: FakeAuthRepository.demoPassword,
        );

    expect(
      await container.read(authControllerProvider.notifier).deleteAccount(),
      isNull,
    );

    expect(store.values.keys, ['app.language']);
    expect(photosEmptied, 1);
  });

  test('a clean-up that fails does not stop the sign-out', () async {
    final store = MemorySettingsStore(accountAndPhone());
    final container = containerWith(
      store,
      emptyPhotos: () => Future.error(StateError('no disk')),
    );
    await container
        .read(authControllerProvider.notifier)
        .signIn(
          email: FakeAuthRepository.demoEmail,
          password: FakeAuthRepository.demoPassword,
        );

    expect(
      await container.read(authControllerProvider.notifier).signOut(),
      isTrue,
    );
    expect(container.read(authControllerProvider).value, isNull);
    expect(store.values.keys, ['app.language']);
  });
}
