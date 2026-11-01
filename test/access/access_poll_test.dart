import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/access/access_provider.dart';

/// The demo policy, counting full loads, with a revision the test sets.
class _CountingAccess extends FakeAccessRepository {
  int fetches = 0;
  int? answer = 1;
  bool revisionFails = false;

  @override
  Future<AccessSnapshot> fetch(String? userId) {
    fetches++;
    return super.fetch(userId);
  }

  @override
  Future<int?> currentRevision() async {
    if (revisionFails) throw StateError('offline');
    return answer;
  }
}

Future<(ProviderContainer, _CountingAccess, List<AccessSnapshot>)>
_loaded() async {
  final repository = _CountingAccess();
  final container = ProviderContainer(
    overrides: [accessRepositoryProvider.overrideWithValue(repository)],
  );
  addTearDown(container.dispose);
  final seen = <AccessSnapshot>[];
  container.listen(accessProvider, (_, next) {
    if (next.hasValue) seen.add(next.requireValue);
  });
  await container.read(accessProvider.future);
  return (container, repository, seen);
}

void main() {
  test('snapshots that grant the same are equal', () {
    AccessSnapshot of(List<String> allowed) => AccessSnapshot(
      userId: 'u1',
      allowed: allowed,
      revision: 3,
      enabled: const {'pets': true},
    );
    expect(of(['pets.view', 'care.view']), of(['care.view', 'pets.view']));
    expect(of(['pets.view']).hashCode, of(['pets.view']).hashCode);
    expect(of(['pets.view']), isNot(of(['pets.view', 'care.view'])));
  });

  test('a refresh with the same grants does not notify the screens', () async {
    final (container, repository, seen) = await _loaded();

    await container.read(accessProvider.notifier).refresh();

    expect(repository.fetches, 1);
    expect(seen, isEmpty);
  });

  test('a poll with the same revision does not load the snapshot', () async {
    final (container, repository, _) = await _loaded();

    await container.read(accessProvider.notifier).poll();

    expect(repository.fetches, 0);
  });

  test('a poll loads the snapshot when the revision moved', () async {
    final (container, repository, seen) = await _loaded();
    repository
      ..answer = 2
      ..revision = 2
      ..features['pets'] = false;

    await container.read(accessProvider.notifier).poll();

    expect(repository.fetches, 1);
    expect(seen.single.can('pets.view'), isFalse);
  });

  test(
    'a poll loads the snapshot when the backend cannot tell, or fails',
    () async {
      final (container, repository, _) = await _loaded();
      repository.answer = null;
      await container.read(accessProvider.notifier).poll();
      expect(repository.fetches, 1);

      repository.revisionFails = true;
      await container.read(accessProvider.notifier).poll();
      expect(repository.fetches, 2);
    },
  );
}
