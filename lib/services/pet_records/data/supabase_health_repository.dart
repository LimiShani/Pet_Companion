import '../../../platform/all_rows.dart';
import '../../../platform/create_once.dart';
import '../../../platform/offline_files.dart';
import '../../../platform/offline_store.dart';
import '../../../platform/session.dart';
import '../../../platform/storage_cleanup.dart';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:uuid/uuid.dart';

import 'health_models.dart';
import 'health_repository.dart';
import 'health_rows.dart';

/// [HealthRepository] backed by the tables and the `pet-documents` bucket
/// of `supabase/migrations/0002_health.sql`.
///
/// Row level security does the enforcing: a signed-in user only ever sees
/// and changes rows of their own, and only for pets that belong to them.
/// `owner_id` is never sent: every table defaults it to the signed-in user.
class SupabaseHealthRepository implements HealthRepository {
  SupabaseHealthRepository(this._backend, {OfflineStore? offline})
    : _offline = offline ?? OfflineStore(MemoryOfflineFiles());

  final sb.SupabaseClient _backend;
  final OfflineStore _offline;
  final _creates = CreateOnce();
  sb.SupabaseClient get _client {
    checkSession();
    return _backend;
  }

  static const _records = 'health_events';
  static const _documents = 'health_documents';
  static const _vets = 'vets';
  static const _profiles = 'health_profiles';
  static const _medications = 'medications';
  static const _planItems = 'care_plan_items';
  static const _logs = 'care_logs';
  static const _observations = 'health_observations';
  static const _kit = 'emergency_kit_items';
  static const _lostCards = 'lost_pet_cards';
  static const _issues = 'health_issues';
  static const _bucket = 'pet-documents';

  /// How long a link to a document stays valid: long enough to open it.
  static const _linkSeconds = 600;

  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  /// Whether [id] can be a row of this backend. The sample pets (`kelly`,
  /// `soya`) are not: they have no health data here, rather than an error.
  static bool isStored(String id) => _uuid.hasMatch(id);

  static void _requireStored(String petId) {
    if (!isStored(petId)) throw HealthException.of(HealthFailure.petNotStored);
  }

  String get _userId {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw HealthException.of(HealthFailure.sessionEnded);
    return id;
  }

  sb.StorageFileApi get _files => _client.storage.from(_bucket);

  Future<List<T>> _list<T>(
    String table,
    String petId,
    T Function(Row row) read, {
    required String orderBy,
  }) => _guard(() async {
    if (!isStored(petId)) return <T>[];
    return _rows(
      '$table.$petId',
      read,
      () => allRows(
        _client
            .from(table)
            .select()
            .eq('pet_id', petId)
            .order(orderBy)
            .order('id'),
      ),
    );
  });

  /// The rows of [load], or without a connection those kept under [key]
  /// (see [OfflineStore]). What is written goes in with [_kept].
  Future<List<T>> _rows<T>(
    String key,
    T Function(Row row) read,
    Future<List<Row>> Function() load,
  ) => _offline.read(
    userId: _backend.auth.currentUser?.id,
    key: key,
    load: load,
    parse: (rows) => [
      for (final row in rows! as List)
        read(Map<String, dynamic>.from(row as Map)),
    ],
  );

  /// Puts a stored [row] into the copy for offline; returns it.
  Row _kept(String key, Row row, {List<String> id = const ['id']}) {
    _offline.put(_backend.auth.currentUser?.id, key, row, id: id).ignore();
    return row;
  }

  void _forget(String table, String id) =>
      _offline.remove(_backend.auth.currentUser?.id, table, id).ignore();

  /// Inserts ([id] empty) or updates a row and returns what is stored.
  /// [petId]: the pet the row belongs to, which must be a stored one.
  Future<T> _save<T>(
    String table,
    String id,
    Row row,
    T Function(Row row) read, {
    required HealthFailure gone,
    String? petId,
  }) => _guard(() async {
    if (petId != null) _requireStored(petId);
    final key = petId == null ? table : '$table.$petId';
    if (id.isEmpty) return read(_kept(key, await _create(table, row)));
    final updated = await _client
        .from(table)
        .update(row)
        .eq('id', id)
        .select()
        .maybeSingle();
    if (updated == null) throw HealthException.of(gone);
    return read(_kept(key, updated));
  });

  /// Stores a new row once, also when the answer is lost and the owner tries
  /// again. [changing]: the columns that differ on every try.
  Future<Row> _create(
    String table,
    Row row, {
    Set<String> changing = const {},
  }) => _creates.run(
    table: table,
    content: {
      'owner': _userId,
      for (final MapEntry(:key, :value) in row.entries)
        if (!changing.contains(key)) key: value,
    },
    insert: (id) =>
        _client.from(table).insert({'id': id, ...row}).select().single(),
    find: (id) => _client.from(table).select().eq('id', id).maybeSingle(),
  );

  Future<void> _delete(String table, String id) => _guard(() async {
    if (!isStored(id)) return;
    await _client.from(table).delete().eq('id', id);
    _forget(table, id);
  });

  // --------------------------------------------------------------- records

  @override
  Future<List<HealthRecord>> fetchRecords(String petId) =>
      _list(_records, petId, recordFromRow, orderBy: 'scheduled_at');

  @override
  Future<HealthRecord> saveRecord(HealthRecord record) => _save(
    _records,
    record.id,
    recordToRow(record),
    recordFromRow,
    gone: HealthFailure.recordGone,
    petId: record.petId,
  );

  @override
  Future<void> deleteRecord(String recordId) => _guard(() async {
    if (!isStored(recordId)) return;
    // The rows of its documents go with the record; the files do not. Row
    // first: if that fails, the record keeps every file it had.
    final rows = await _client
        .from(_documents)
        .select('storage_path')
        .eq('record_id', recordId);
    await _client.from(_records).delete().eq('id', recordId);
    _forget(_records, recordId);
    await _removeOrphanedFiles([
      for (final row in rows) row['storage_path'] as String,
    ]);
  });

  // ------------------------------------------------------------- documents

  /// The files of the pet's records; the photos of Quick log entries
  /// (0033) are [fetchEntryPhotos].
  @override
  Future<List<HealthDocument>> fetchDocuments(String petId) =>
      _guard(() async {
        if (!isStored(petId)) return <HealthDocument>[];
        return _rows(
          '$_documents.record_id.$petId',
          documentFromRow,
          () async => await _client
              .from(_documents)
              .select()
              .eq('pet_id', petId)
              .not('record_id', 'is', null)
              .order('created_at'),
        );
      });

  static String _extension(String mimeType) => switch (mimeType) {
    'image/jpeg' => 'jpg',
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => 'pdf',
  };

  @override
  Future<HealthDocument> addDocument({
    required String petId,
    required String recordId,
    required PickedFile file,
  }) {
    return _guard(() async {
      _requireStored(petId);
      final problem = file.failure;
      if (problem != null) throw HealthException.of(problem);
      return _storeFile(
        petId: petId,
        link: 'record_id',
        id: recordId,
        file: file,
      );
    });
  }

  /// Uploads [file] for the record or entry [id] and stores its row.
  ///
  /// The file is never removed here: the row may be stored although its
  /// answer was lost. A refused row queues the file for the clean-up, which
  /// asks the server first; otherwise the reservation brings the clean-up to
  /// it within the hour.
  Future<HealthDocument> _storeFile({
    required String petId,
    required String link,
    required String id,
    required PickedFile file,
  }) async {
    // <user id>/<pet id>/<record or entry id>/<random>.<ext>: the bucket's
    // policies key off the first folder.
    final path =
        '$_userId/$petId/$id/${const Uuid().v4()}.${_extension(file.mimeType)}';
    final cleanup = StorageCleanup(_client);
    await cleanup.reserve(_bucket, path);
    await _files.uploadBinary(
      path,
      file.bytes,
      fileOptions: sb.FileOptions(contentType: file.mimeType),
    );
    final Row row;
    try {
      row = await _create(
        _documents,
        {
          'pet_id': petId,
          link: id,
          'storage_path': path,
          'file_name': file.name,
          'mime_type': file.mimeType,
          'size_bytes': file.bytes.length,
        },
        changing: {'storage_path'},
      );
    } catch (error) {
      if (CreateOnce.refused(error)) {
        try {
          await cleanup.enqueue(_bucket, path);
        } catch (_) {}
      }
      rethrow;
    }
    // The row is stored. Tidying up must not turn that into a failure. A
    // second try may have found the first one's row and file; this file then
    // stays reserved, and the clean-up removes it.
    if (row['storage_path'] == path) {
      try {
        await cleanup.attached(_bucket, path);
      } catch (_) {}
    }
    return documentFromRow(_kept('$_documents.$link.$petId', row));
  }

  @override
  Future<void> deleteDocument(HealthDocument document) => _guard(() async {
    await _client.from(_documents).delete().eq('id', document.id);
    _forget(_documents, document.id);
    await _removeOrphanedFiles([document.storagePath]);
  });

  @override
  Future<Uint8List> documentBytes(HealthDocument document) =>
      _guard(() => _files.download(document.storagePath));

  @override
  Future<Uri?> documentLink(HealthDocument document) => _guard(() async {
    if (document.storagePath.isEmpty) return null;
    return Uri.tryParse(
      await _files.createSignedUrl(document.storagePath, _linkSeconds),
    );
  });

  @override
  Future<Future<void> Function()> prepareDeletingPet(String petId) =>
      _guard(() async {
        if (!isStored(petId)) return () async {};
        final rows = await _client
            .from(_documents)
            .select('storage_path')
            .eq('pet_id', petId);
        final paths = [for (final row in rows) row['storage_path'] as String];
        return () => _removeOrphanedFiles(paths);
      });

  /// Files whose rows are gone but which could not be removed yet.
  final _leftoverFiles = <String>{};

  /// Removes files once the rows that pointed at them are gone, along with
  /// any [_leftoverFiles] from before. Never throws: the delete the owner
  /// asked for has happened, and a file that stays is only kept for the
  /// next removal to try again. The database cleanup queue survives restarts.
  ///
  /// A file the server says is still in use is left alone.
  Future<void> _removeOrphanedFiles(List<String> paths) async {
    for (final path in paths.where((p) => p.isNotEmpty)) {
      try {
        await StorageCleanup(_client).enqueue(_bucket, path);
      } on sb.PostgrestException catch (e) {
        if (e.code == '23514') continue;
      } catch (_) {}
      _leftoverFiles.add(path);
    }
    if (_leftoverFiles.isEmpty) return;
    final batch = [..._leftoverFiles];
    try {
      await _removeFiles(batch);
      _leftoverFiles.removeAll(batch);
    } catch (_) {
      // Kept in _leftoverFiles. Removing one twice does no harm.
    }
  }

  Future<void> _removeFiles(List<String> paths) async {
    final stored = [
      for (final path in paths)
        if (path.isNotEmpty) path,
    ];
    // The storage API takes the paths in one request; keep each one small.
    for (var start = 0; start < stored.length; start += 100) {
      final end = start + 100 > stored.length ? stored.length : start + 100;
      await _files.remove(stored.sublist(start, end));
    }
  }

  // ------------------------------------------------------ vets and profile

  @override
  Future<List<Vet>> fetchVets() => _guard(
    () => _rows(
      _vets,
      vetFromRow,
      () async => await _client.from(_vets).select().order('created_at'),
    ),
  );

  @override
  Future<Vet> saveVet(Vet vet) => _save(
    _vets,
    vet.id,
    vetToRow(vet),
    vetFromRow,
    gone: HealthFailure.vetGone,
  );

  @override
  Future<void> deleteVet(String vetId) => _delete(_vets, vetId);

  @override
  Future<HealthProfile> fetchProfile(String petId) => _guard(() async {
    if (!isStored(petId)) return HealthProfile(petId: petId);
    final rows = await _rows(
      '$_profiles.$petId',
      profileFromRow,
      () async => await _client.from(_profiles).select().eq('pet_id', petId),
    );
    return rows.firstOrNull ?? HealthProfile(petId: petId);
  });

  @override
  Future<HealthProfile> saveProfile(HealthProfile profile) {
    return _guard(() async {
      _requireStored(profile.petId);
      final row = await _client
          .from(_profiles)
          .upsert(profileToRow(profile), onConflict: 'pet_id')
          .select()
          .single();
      return profileFromRow(
        _kept('$_profiles.${profile.petId}', row, id: const ['pet_id']),
      );
    });
  }

  // ------------------------------------------------- medicines, plan, logs

  @override
  Future<List<Medication>> fetchMedications(String petId) =>
      _list(_medications, petId, medicationFromRow, orderBy: 'created_at');

  @override
  Future<Medication> saveMedication(Medication medication) => _save(
    _medications,
    medication.id,
    medicationToRow(medication),
    medicationFromRow,
    gone: HealthFailure.medicineGone,
    petId: medication.petId,
  );

  /// Its reminders and its dose log go with it (the database cascades).
  @override
  Future<void> deleteMedication(String medicationId) =>
      _delete(_medications, medicationId);

  @override
  Future<List<CarePlanItem>> fetchPlanItems(String petId) =>
      _list(_planItems, petId, planItemFromRow, orderBy: 'time_of_day');

  @override
  Future<CarePlanItem> savePlanItem(CarePlanItem item) => _save(
    _planItems,
    item.id,
    planItemToRow(item),
    planItemFromRow,
    gone: HealthFailure.reminderGone,
    petId: item.petId,
  );

  /// The logs stay: the database only clears their link to the item.
  @override
  Future<void> deletePlanItem(String itemId) => _delete(_planItems, itemId);

  @override
  Future<List<CareLog>> fetchLogs(String petId, {required DateTime from}) =>
      _guard(() async {
        if (!isStored(petId)) return <CareLog>[];
        return _rows(
          '$_logs.$petId',
          logFromRow,
          () async => await _client
              .from(_logs)
              .select()
              .eq('pet_id', petId)
              .gte('due_on', dayToDb(from))
              .order('due_on')
              .order('logged_at'),
        );
      });

  @override
  Future<CareLog> saveLog(CareLog log) {
    final row = logToRow(log);
    if (!log.isNew) {
      return _save(
        _logs,
        log.id,
        row,
        logFromRow,
        gone: HealthFailure.entryGone,
        petId: log.petId,
      );
    }
    return _guard(() async {
      _requireStored(log.petId);
      // One answer per reminder per day: a new answer replaces the old one.
      final stored = log.planItemId == null
          ? await _create(_logs, row, changing: {'done_at', 'logged_at'})
          : await _client
                .from(_logs)
                .upsert(row, onConflict: 'plan_item_id,due_on')
                .select()
                .single();
      return logFromRow(_kept('$_logs.${log.petId}', stored));
    });
  }

  @override
  Future<void> deleteLog(String logId) => _delete(_logs, logId);

  // ---------------------------------------------------------- observations

  @override
  Future<List<Observation>> fetchObservations(String petId) =>
      _list(_observations, petId, observationFromRow, orderBy: 'observed_at');

  @override
  Future<Observation> saveObservation(Observation observation) => _save(
    _observations,
    observation.id,
    observationToRow(observation),
    observationFromRow,
    gone: HealthFailure.entryGone,
    petId: observation.petId,
  );

  /// Its photos go with it (the database cascades and queues their files;
  /// they are removed here too, as for a record).
  @override
  Future<void> deleteObservation(String observationId) => _guard(() async {
    if (!isStored(observationId)) return;
    var paths = const <String>[];
    try {
      final rows = await _client
          .from(_documents)
          .select('storage_path')
          .eq('observation_id', observationId);
      paths = [for (final row in rows) row['storage_path'] as String];
    } on sb.PostgrestException {
      // A project without 0033 has no entry photos.
    }
    await _client.from(_observations).delete().eq('id', observationId);
    _forget(_observations, observationId);
    await _removeOrphanedFiles(paths);
  });

  // ----------------------------------------------------- followed problems

  @override
  Future<List<HealthIssue>> fetchIssues(String petId) =>
      _list(_issues, petId, issueFromRow, orderBy: 'started_on');

  @override
  Future<HealthIssue> saveIssue(HealthIssue issue) {
    final problem = issue.failure;
    if (problem != null) return Future.error(HealthException.of(problem));
    return _save(
      _issues,
      issue.id,
      issueToRow(issue),
      issueFromRow,
      gone: HealthFailure.itemGone,
      petId: issue.petId,
    );
  }

  /// Its entries stay: the database only clears their link.
  @override
  Future<void> deleteIssue(String issueId) => _delete(_issues, issueId);

  @override
  Future<List<Observation>> fetchIssueEntries(String petId, String issueId) =>
      _guard(() async {
        if (!isStored(petId) || !isStored(issueId)) return <Observation>[];
        final rows = await _client
            .from(_observations)
            .select()
            .eq('pet_id', petId)
            .eq('issue_id', issueId)
            .order('observed_at');
        return [for (final row in rows) observationFromRow(row)];
      });

  @override
  Future<Observation> linkEntry(Observation entry, String? issueId) =>
      _guard(() async {
        final updated = await _client
            .from(_observations)
            .update({'issue_id': issueId})
            .eq('id', entry.id)
            .select()
            .maybeSingle();
        if (updated == null) throw HealthException.of(HealthFailure.entryGone);
        return observationFromRow(
          _kept('$_observations.${entry.petId}', updated),
        );
      });

  @override
  Future<List<HealthDocument>> fetchEntryPhotos(String petId) =>
      _guard(() async {
        if (!isStored(petId)) return <HealthDocument>[];
        return _rows(
          '$_documents.observation_id.$petId',
          documentFromRow,
          () async => await _client
              .from(_documents)
              .select()
              .eq('pet_id', petId)
              .not('observation_id', 'is', null)
              .order('created_at'),
        );
      });

  @override
  Future<HealthDocument> addEntryPhoto({
    required String petId,
    required String observationId,
    required PickedFile file,
  }) {
    return _guard(() async {
      _requireStored(petId);
      final problem = entryPhotoFailure(file);
      if (problem != null) throw HealthException.of(problem);
      return _storeFile(
        petId: petId,
        link: 'observation_id',
        id: observationId,
        file: file,
      );
    });
  }

  @override
  Future<void> deleteEntryPhoto(HealthDocument photo) => deleteDocument(photo);

  @override
  Future<Uint8List> entryPhotoBytes(HealthDocument photo) =>
      documentBytes(photo);

  // --------------------------------------------------------- emergency kit

  @override
  Future<List<KitCheck>> fetchKit(String petId) => _guard(() async {
    if (!isStored(petId)) return <KitCheck>[];
    final checks = await _rows(
      '$_kit.$petId',
      kitCheckFromRow,
      () async => await _client.from(_kit).select().eq('pet_id', petId),
    );
    return [for (final check in checks) ?check];
  });

  @override
  Future<KitCheck> saveKitCheck(KitCheck check) => _guard(() async {
    _requireStored(check.petId);
    final row = await _client
        .from(_kit)
        .upsert(kitCheckToRow(check), onConflict: 'pet_id,item')
        .select()
        .single();
    _kept('$_kit.${check.petId}', row, id: const ['pet_id', 'item']);
    return kitCheckFromRow(row) ?? check;
  });

  // ------------------------------------------------------------- lost card

  @override
  Future<LostPetCard?> fetchLostCard(String petId) => _guard(() async {
    if (!isStored(petId)) return null;
    final rows = await _rows(
      '$_lostCards.$petId',
      lostCardFromRow,
      () async => await _client.from(_lostCards).select().eq('pet_id', petId),
    );
    return rows.firstOrNull;
  });

  @override
  Future<LostPetCard> saveLostCard(LostPetCard card) => _guard(() async {
    _requireStored(card.petId);
    final row = await _client
        .from(_lostCards)
        .upsert(lostCardToRow(card), onConflict: 'pet_id')
        .select()
        .single();
    return lostCardFromRow(
      _kept('$_lostCards.${card.petId}', row, id: const ['pet_id']),
    );
  });

  // ---------------------------------------------------------------- errors

  /// Runs [action], turning backend failures into a [HealthException] that
  /// carries the reason; the screen words it.
  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      checkSession();
      final result = await action();
      checkSession();
      return result;
    } on HealthException {
      rethrow;
    } on sb.PostgrestException catch (e) {
      throw HealthException.of(_reason(e));
    } on sb.StorageException catch (e) {
      throw HealthException.of(_storageReason(e));
    } catch (_) {
      // No connection, a timeout, or a response that was not what we expect.
      throw HealthException.of(HealthFailure.offline);
    }
  }

  static HealthFailure _reason(sb.PostgrestException e) {
    final message = e.message.toLowerCase();
    // 42501: refused by row level security. 23514: a check constraint.
    // 23503: a row it points to is gone. 22P02: an id that is not an id.
    if (e.code == '42501' || message.contains('row-level security')) {
      return HealthFailure.notAllowed;
    }
    if (e.code == 'PGRST301' || message.contains('jwt')) {
      return HealthFailure.sessionEnded;
    }
    // P0001: a rule of a server function or trigger (0033's limits).
    if (e.code == 'P0001' && message.contains('rate_limited')) {
      return HealthFailure.tooManyIssues;
    }
    if (e.code == 'P0001' && message.contains('too_many_photos')) {
      return HealthFailure.tooManyPhotos;
    }
    if (e.code == '23514') return HealthFailure.invalid;
    if (e.code == '23503') return HealthFailure.itemGone;
    if (e.code == '22P02') return HealthFailure.petNotStored;
    return HealthFailure.unknown;
  }

  static HealthFailure _storageReason(sb.StorageException e) {
    final message = e.message.toLowerCase();
    if (e.statusCode == '413' ||
        message.contains('exceeded') ||
        message.contains('too large')) {
      return HealthFailure.fileTooLarge;
    }
    if (e.statusCode == '415' || message.contains('mime')) {
      return HealthFailure.fileType;
    }
    if (e.statusCode == '404' || message.contains('not found')) {
      return HealthFailure.fileGone;
    }
    if (e.statusCode == '401' ||
        e.statusCode == '403' ||
        message.contains('row-level security')) {
      return HealthFailure.notAllowed;
    }
    return HealthFailure.fileNotStored;
  }
}
