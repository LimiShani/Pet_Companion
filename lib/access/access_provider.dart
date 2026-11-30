import '../composition/modules.g.dart';
import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_controller.dart';
import '../config/app_config.dart';
import '../platform/session.dart';
import 'access_repository.dart';

export 'access_repository.dart';

final accessRepositoryProvider = Provider<AccessRepository>(
  (ref) => AppConfig.hasSupabase
      ? SupabaseAccessRepository(Supabase.instance.client)
      : FakeAccessRepository(),
);

/// How long the last confirmed permissions stay in use while background
/// refreshes fail for reasons unrelated to the account (offline, timeout,
/// server briefly unavailable). The database enforces revocation on every
/// request regardless; this only keeps the app's screens from closing.
final accessOfflineGraceProvider = Provider<Duration>(
  (ref) => const Duration(minutes: 10),
);

/// How long a load of the account's permissions may take. The app waits on
/// it behind the loading screen right after opening; without a limit, a
/// request that never returns (a stalled or switching connection) kept the
/// owner on that screen for good. Past it the load fails with a
/// TimeoutException: at startup the router shows "Could not load account
/// permissions" with Retry; a background refresh treats it as a transient
/// failure and keeps the confirmed permissions through the grace period.
final accessLoadTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 15),
);

/// A failure that says nothing about the account's permissions. A server
/// that answered (a database or auth error) is authoritative; anything
/// else is connectivity, and so are gateway errors (HTTP 5xx).
bool isTransientAccessFailure(Object error) => switch (error) {
  AuthRetryableFetchException() => true,
  AuthException() => false,
  PostgrestException(:final code) =>
    code != null && RegExp(r'^5\d\d$').hasMatch(code),
  FormatException() || TypeError() => false,
  _ => true,
};

/// How often the app checks whether its permissions changed, and how often
/// it loads them in full whatever the check says (a safety net for a change
/// that does not move the revision). Nothing is polled while the app is in
/// the background; coming back loads them in full.
const accessPollInterval = Duration(seconds: 60);
const accessFullRefreshInterval = Duration(minutes: 15);

class AccessController extends AsyncNotifier<AccessSnapshot> {
  int _request = 0;
  final _sinceConfirmed = Stopwatch();
  final _sinceFetched = Stopwatch();

  void _restart(Stopwatch watch) => watch
    ..reset()
    ..start();

  AccessSnapshot _confirmed(AccessSnapshot snapshot) {
    _restart(_sinceConfirmed);
    _restart(_sinceFetched);
    return snapshot;
  }

  @override
  FutureOr<AccessSnapshot> build() {
    final userId = ref.watch(authControllerProvider.select((a) => a.value?.id));
    final repository = ref.watch(accessRepositoryProvider);
    if (AppConfig.hasSupabase) {
      Timer? timer;
      void start() =>
          timer ??= Timer.periodic(accessPollInterval, (_) => poll());
      void stop() {
        timer?.cancel();
        timer = null;
      }

      start();
      final lifecycle = AppLifecycleListener(
        onHide: stop,
        // The full load on coming back is the notifications host's
        // (didChangeAppLifecycleState), so it is not made twice.
        onShow: start,
      );
      ref.onDispose(() {
        stop();
        lifecycle.dispose();
      });
    }
    return repository is FakeAccessRepository
        ? _confirmed(repository.snapshot(userId))
        : repository
              .fetch(userId)
              .timeout(ref.read(accessLoadTimeoutProvider))
              .then(_confirmed);
  }

  /// The periodic check: reads only the policy's revision, and loads the
  /// snapshot when it moved, when the backend cannot tell, or when the last
  /// full load is [accessFullRefreshInterval] old.
  Future<void> poll() async {
    final current = state.hasError ? null : state.value;
    if (current == null || _sinceFetched.elapsed >= accessFullRefreshInterval) {
      return refresh();
    }
    final ticket = SessionTicket(ref);
    int? revision;
    try {
      revision = await ref
          .read(accessRepositoryProvider)
          .currentRevision()
          .timeout(ref.read(accessLoadTimeoutProvider));
    } catch (_) {
      return refresh();
    }
    if (!ticket.current) return;
    if (revision == null || revision != current.revision) return refresh();
    // Unchanged, and the server said so: as good as a full answer.
    _restart(_sinceConfirmed);
  }

  Future<void> refresh() async {
    final request = ++_request;
    final ticket = SessionTicket(ref);
    try {
      final result = await ref
          .read(accessRepositoryProvider)
          .fetch(ref.read(authControllerProvider).value?.id)
          .timeout(ref.read(accessLoadTimeoutProvider));
      if (ticket.current && request == _request) {
        _confirmed(result);
        // The same grants again: keep the value, so nothing rebuilds.
        if (state.hasError || state.value != result) state = AsyncData(result);
      }
    } catch (error, stack) {
      if (!ticket.current || request != _request) return;
      // Keep the last confirmed grant through a short connectivity loss so
      // open screens and unsaved forms survive; never past the grace period
      // and never when the server itself refused.
      final kept = state.hasError ? null : state.value;
      if (kept != null &&
          kept.userId == ref.read(authControllerProvider).value?.id &&
          isTransientAccessFailure(error) &&
          _sinceConfirmed.elapsed <= ref.read(accessOfflineGraceProvider)) {
        return;
      }
      state = AsyncError(error, stack);
    }
  }
}

final accessProvider = AsyncNotifierProvider<AccessController, AccessSnapshot>(
  AccessController.new,
  retry: (_, _) => null,
);

/// Overridden by the generated build composition. Client permissions are
/// always intersected with the implementations installed in this build.
final installedFeaturesProvider = Provider<Set<String>>(
  (ref) =>
      const String.fromEnvironment(
            'WEGOTPETS_MODULES',
            defaultValue:
                'pets,care,health,community,store,budget,basket,firstdays,findvet,household,today,safety,access',
          )
          .split(',')
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty)
          .toSet()
          .intersection(builtInFeatureIds)
        ..add('access'),
);

bool canUse(Ref ref, String capability) {
  if (capability.contains('|')) {
    return capability.split('|').any((c) => canUse(ref, c));
  }
  if (!ref.read(installedFeaturesProvider).contains(featureOf(capability))) {
    return false;
  }
  final value = ref.read(accessProvider);
  final snapshot = value.hasError || value.isLoading ? null : value.value;
  return snapshot?.userId == ref.read(authControllerProvider).value?.id &&
      snapshot?.can(capability) == true;
}

final capabilityProvider = Provider.family<bool, String>((ref, capability) {
  ref.watch(accessProvider);
  ref.watch(installedFeaturesProvider);
  ref.watch(authControllerProvider.select((a) => a.value?.id));
  return canUse(ref, capability);
});

class FeatureDenied implements Exception {
  const FeatureDenied(this.capability);
  final String capability;
  @override
  String toString() => 'This feature is not available for your account.';
}

void requireCapability(Ref ref, String capability) {
  checkSession();
  if (!canUse(ref, capability)) throw FeatureDenied(capability);
}
