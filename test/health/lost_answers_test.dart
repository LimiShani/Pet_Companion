import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';
import 'package:pet_companion/services/pet_records/data/supabase_health_repository.dart';

import '../platform/fake_supabase.dart';

const _pet = '22222222-2222-4222-8222-222222222222';
const _record = '11111111-1111-4111-8111-111111111111';

/// The server saved it, and its answer never arrived: the owner's document
/// must keep its file, and saving again must not make a second entry.
void main() {
  late FakeSupabase server;
  late SupabaseHealthRepository repository;

  setUp(() async {
    server = FakeSupabase();
    await server.signIn();
    repository = SupabaseHealthRepository(server.client);
  });

  Future<HealthDocument> attach() => repository.addDocument(
    petId: _pet,
    recordId: _record,
    file: PickedFile(
      name: 'scan.pdf',
      mimeType: 'application/pdf',
      bytes: Uint8List.fromList([1, 2, 3]),
    ),
  );

  test('a document whose answer was lost is saved, with its file', () async {
    server.loseAnswers = 1;
    final document = await attach();
    expect(server.files.keys, [document.storagePath]);
    expect(server.reserved, isEmpty);
  });

  test('with the connection gone the file stays for the row', () async {
    server
      ..loseAnswers = 1
      ..offlineAfterLoss = true;
    await expectLater(attach(), throwsA(isA<HealthException>()));
    final row = server.rows('health_documents').single;
    expect(server.files, contains(row['storage_path']));

    // Trying again finds the first one; the second copy stays reserved.
    server.online();
    final document = await attach();
    expect(server.rows('health_documents'), hasLength(1));
    expect(document.storagePath, row['storage_path']);
    expect(server.reserved, isNot(isEmpty));
  });

  test('a refused document leaves its file to the clean-up', () async {
    server.refuseWith = '42501';
    await expectLater(attach(), throwsA(isA<HealthException>()));
    expect(server.rows('health_documents'), isEmpty);
    expect(server.reserved, server.files.keys.toSet());
  });

  test('a photo of an entry is kept the same way', () async {
    server.loseAnswers = 1;
    final photo = await repository.addEntryPhoto(
      petId: _pet,
      observationId: _record,
      file: PickedFile(
        name: 'paw.jpg',
        mimeType: 'image/jpeg',
        bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
      ),
    );
    expect(server.files, contains(photo.storagePath));
  });

  test('a medicine saved twice after a lost answer is one medicine', () async {
    const medicine = Medication(id: '', petId: _pet, name: 'Apoquel');
    server
      ..loseAnswers = 1
      ..offlineAfterLoss = true;
    await expectLater(
      repository.saveMedication(medicine),
      throwsA(isA<HealthException>()),
    );
    server.online();
    final saved = await repository.saveMedication(medicine);
    expect(server.rows('medications').single['id'], saved.id);
  });
}
