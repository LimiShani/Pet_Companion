import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/platform/offline_files.dart';
import 'package:pet_companion/platform/offline_store.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';
import 'package:pet_companion/services/pet_records/data/supabase_health_repository.dart';

import '../platform/fake_supabase.dart';

const _pet = '22222222-2222-4222-8222-222222222222';

/// The emergency card's data after a start without a connection.
void main() {
  late FakeSupabase server;
  late MemoryOfflineFiles files;

  setUp(() async {
    server = FakeSupabase();
    files = MemoryOfflineFiles();
    await server.signIn();
  });

  SupabaseHealthRepository start() =>
      SupabaseHealthRepository(server.client, offline: OfflineStore(files));

  test('medicines and answers given are there, edits are refused', () async {
    final online = start();
    await online.fetchMedications(_pet);
    await online.fetchLogs(_pet, from: DateTime(2026, 12));
    await online.saveMedication(
      const Medication(id: '', petId: _pet, name: 'Apoquel'),
    );
    await online.saveLog(
      CareLog(
        id: '',
        petId: _pet,
        kind: CareKind.medication,
        title: 'Apoquel',
        dueOn: DateTime(2026, 12, 28),
        status: CareLogStatus.done,
        loggedAt: DateTime(2026, 12, 28, 8),
      ),
    );
    await pumpEventQueue();

    server.goOffline();
    final offline = start();
    expect((await offline.fetchMedications(_pet)).single.name, 'Apoquel');
    expect(
      (await offline.fetchLogs(_pet, from: DateTime(2026, 12, 2))).single.title,
      'Apoquel',
    );
    await expectLater(
      offline.saveMedication(
        const Medication(id: '', petId: _pet, name: 'Other'),
      ),
      throwsA(isA<HealthException>()),
    );
    expect(await offline.fetchMedications(_pet), hasLength(1));
  });
}
