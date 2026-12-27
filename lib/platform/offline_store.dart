import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'offline_files.dart';

/// A failure that says nothing about the request itself: no connection, a
/// deadline, a gateway that gave up (HTTP 5xx). A server that answered (a
/// database or auth error) is authoritative.
bool isConnectionFailure(Object error) => switch (error) {
  sb.AuthRetryableFetchException() => true,
  sb.AuthException() => false,
  sb.PostgrestException(:final code) =>
    code != null && RegExp(r'^5\d\d$').hasMatch(code),
  FormatException() || TypeError() => false,
  _ => true,
};

/// The last answers of the server, kept on the phone so that the pets, the
/// day's plan and the emergency card open without a connection.
///
/// Repositories read through [read]: the server's answer is used and kept;
/// only when there is none ([isConnectionFailure]) the kept one is used, and
/// [staleSince] then says how old it is, for the banner. Rows are kept as
/// the server sent them. Every write the server confirmed goes in as well
/// ([put], [remove]): a dose given must never look open again offline.
///
/// Nothing can be changed offline: writes go to the server only, and fail
/// with their usual message. What is kept belongs to one account; it goes
/// at sign-out ([clear]) and when another account reads.
class OfflineStore {
  OfflineStore(this._files, {this._now = DateTime.now});

  final OfflineFiles _files;
  final DateTime Function() _now;

  /// Older copies are not shown any more.
  static const maxAge = Duration(days: 30);

  /// How long to wait for the server when there is a copy to show, and once
  /// the connection is known to be gone.
  static const patience = Duration(seconds: 6);
  static const patienceOffline = Duration(seconds: 2);

  /// Since when what is on screen may be out of date; `null` while the
  /// server answers.
  final staleSince = ValueNotifier<DateTime?>(null);

  final _entries = <String, _Entry?>{};
  int _generation = 0;

  /// How often each kept list was corrected by a write.
  final _changes = <String, int>{};
  Future<void> _queue = Future.value();

  /// One change of the files at a time, in order.
  Future<T> _inOrder<T>(Future<T> Function() task) {
    final next = _queue.then((_) => task());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// The answer of [load] (as JSON), or the one kept under [key] when the
  /// server cannot be reached.
  Future<T> read<T>({
    required String? userId,
    required String key,
    required Future<Object?> Function() load,
    required T Function(Object? json) parse,
  }) async {
    if (userId == null) return parse(await load());
    final generation = _generation;
    final changes = _changes[key];
    // Asked before a write and answered after it, the list lacks that
    // write: the kept one, already corrected, is then the better copy.
    Future<void> keep(Object? json) {
      _answered(generation);
      return changes == _changes[key]
          ? _write(generation, key, _Entry(userId, _now(), json))
          : Future.value();
    }

    final answer = load()..ignore();
    final kept = await _kept(userId, key);
    final Object? json;
    try {
      json = await (kept == null
          ? answer
          : answer.timeout(
              staleSince.value == null ? patience : patienceOffline,
            ));
    } catch (error) {
      if (!isConnectionFailure(error)) {
        _answered(generation);
        rethrow;
      }
      if (kept == null || generation != _generation) rethrow;
      final T result;
      try {
        result = parse(kept.json);
      } catch (_) {
        throw error;
      }
      final since = staleSince.value;
      if (since == null || kept.at.isBefore(since)) staleSince.value = kept.at;
      // The deadline here is short: the answer may still come, and what is
      // on screen is then loaded again.
      answer.then(keep).ignore();
      return result;
    }
    unawaited(keep(json));
    return parse(json);
  }

  void _answered(int generation) {
    if (generation == _generation) staleSince.value = null;
  }

  Future<void> _write(int generation, String key, _Entry entry) =>
      _inOrder(() async {
        if (generation != _generation) return;
        _entries[key] = entry;
        try {
          await _files.write(key, entry.encode());
        } catch (error) {
          debugPrint('WeGotPets: could not keep $key for offline: $error');
        }
      });

  Future<_Entry?> _kept(String userId, String key) => _inOrder(() async {
    if (!_entries.containsKey(key)) {
      try {
        _entries[key] = _Entry.decode(await _files.read(key));
      } catch (_) {
        _entries[key] = null;
      }
    }
    final entry = _entries[key];
    if (entry == null) return null;
    if (entry.userId != userId) {
      await _clear();
      return null;
    }
    return _now().difference(entry.at) > maxAge ? null : entry;
  });

  /// Puts a stored [row] into the list kept under [key], over the one with
  /// the same [id] columns. Without a kept list there is nothing to correct.
  Future<void> put(
    String? userId,
    String key,
    Map<String, dynamic> row, {
    List<String> id = const ['id'],
  }) => _change(userId, key, (rows) {
    bool same(Object? other) =>
        other is Map && id.every((column) => other[column] == row[column]);
    final index = rows.indexWhere(same);
    return index < 0
        ? [...rows, row]
        : [
            ...rows.take(index),
            {...rows[index] as Map, ...row},
            ...rows.skip(index + 1),
          ];
  });

  /// Takes the row with [id] out of every list whose key is [table] or
  /// starts with `<table>.`.
  Future<void> remove(String? userId, String table, String id) async {
    for (final key in await _keysOf(table)) {
      await _change(
        userId,
        key,
        (rows) => [
          for (final row in rows)
            if (row is! Map || row['id'] != id) row,
        ],
      );
    }
  }

  /// What is kept under [key], without asking the server.
  Future<Object?> peek(String userId, String key) async =>
      (await _kept(userId, key))?.json;

  /// Forgets every list of the pet with [petId], once it is deleted.
  Future<void> forgetPet(String petId) =>
      _forget((key) => key.endsWith('.$petId'));

  /// Forgets everything but [key]: a permission was taken away.
  Future<void> forgetAllBut(String key) => _forget((other) => other != key);

  Future<void> _forget(bool Function(String key) goes) => _inOrder(() async {
    for (final key in {..._entries.keys, ...await _files.names()}) {
      if (!goes(key)) continue;
      _entries.remove(key);
      await _files.delete(key);
    }
  });

  Future<List<String>> _keysOf(String table) => _inOrder(() async {
    try {
      return [
        for (final key in {..._entries.keys, ...await _files.names()})
          if (key == table || key.startsWith('$table.')) key,
      ];
    } catch (_) {
      return const [];
    }
  });

  Future<void> _change(
    String? userId,
    String key,
    List<Object?> Function(List<Object?> rows) change,
  ) async {
    if (userId == null) return;
    _changes[key] = (_changes[key] ?? 0) + 1;
    final generation = _generation;
    final entry = await _kept(userId, key);
    if (entry == null) return;
    final json = entry.json;
    if (json is! List) return;
    // The time stays: the rest of the list is as old as it was.
    await _write(generation, key, _Entry(userId, entry.at, change(json)));
  }

  /// Forgets everything (sign-out). An answer still on its way is not kept.
  Future<void> clear() {
    _generation++;
    staleSince.value = null;
    return _inOrder(_clear);
  }

  Future<void> _clear() async {
    _entries.clear();
    await _files.clear();
  }
}

class _Entry {
  const _Entry(this.userId, this.at, this.json);

  final String userId;
  final DateTime at;
  final Object? json;

  static _Entry? decode(String? text) {
    if (text == null) return null;
    final map = jsonDecode(text) as Map<String, dynamic>;
    return _Entry(
      map['user'] as String,
      DateTime.fromMillisecondsSinceEpoch(map['at'] as int),
      map['json'],
    );
  }

  String encode() => jsonEncode({
    'user': userId,
    'at': at.millisecondsSinceEpoch,
    'json': json,
  });
}

/// In memory unless `main.dart` hands over the phone's files (tests, the
/// web preview).
final offlineStoreProvider = Provider<OfflineStore>(
  (ref) => OfflineStore(MemoryOfflineFiles()),
);

/// [OfflineStore.staleSince] for the banner.
class OfflineSince extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    final since = ref.watch(offlineStoreProvider).staleSince;
    void changed() => state = since.value;
    since.addListener(changed);
    ref.onDispose(() => since.removeListener(changed));
    return since.value;
  }
}

final offlineSinceProvider = NotifierProvider<OfflineSince, DateTime?>(
  OfflineSince.new,
);

/// Counts the times the server came back after kept data was shown. What
/// was read from the phone watches it, and so loads again.
class OnlineAgain extends Notifier<int> {
  @override
  int build() {
    ref.listen(offlineSinceProvider, (before, now) {
      if (before != null && now == null) state++;
    });
    return 0;
  }
}

final onlineAgainProvider = NotifierProvider<OnlineAgain, int>(OnlineAgain.new);
