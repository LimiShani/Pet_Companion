import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:uuid/uuid.dart';

/// Creates rows so that a lost answer never becomes a second copy.
///
/// A request can fail after the server has stored the row: the connection
/// drops, or the app's own deadline passes. The id is therefore chosen here,
/// so the row can be looked for afterwards, and it is kept for a while: the
/// same thing saved again uses the same id, which the database accepts once.
///
/// A plain insert, not an upsert: that one needs the right to update, which
/// members do not have on comments and messages.
class CreateOnce {
  CreateOnce({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final _unanswered = <String, ({String id, DateTime at})>{};

  /// How long an unanswered create is remembered. Later, the same content is
  /// taken as a new entry (a second "ok" in a chat).
  static const remembered = Duration(minutes: 10);

  /// How long to wait when asking whether the row is there after all.
  static const lookFor = Duration(seconds: 5);

  /// Runs [insert] with the id of the new row, and returns the stored row.
  ///
  /// [content] says what is being created, to know a second try from a new
  /// entry: leave out what differs on every try (the time, a random path).
  /// [find] reads the row with that id, or `null` when there is none.
  Future<Map<String, dynamic>> run({
    required String table,
    required Map<String, dynamic> content,
    required Future<Map<String, dynamic>> Function(String id) insert,
    required Future<Map<String, dynamic>?> Function(String id) find,
  }) async {
    _unanswered.removeWhere((_, v) => _now().difference(v.at) > remembered);
    final key = '$table ${jsonEncode(content)}';
    final earlier = _unanswered[key];
    final id = earlier?.id ?? const Uuid().v4();
    try {
      final row = await insert(id);
      _unanswered.remove(key);
      return row;
    } on sb.PostgrestException catch (error) {
      if (!refused(error)) return _lookFor(key, id, find, error);
      _unanswered.remove(key);
      // The earlier try was stored after all.
      if (error.code == '23505' && earlier != null) {
        final row = await find(id);
        if (row != null) return row;
      }
      rethrow;
    } catch (error) {
      return _lookFor(key, id, find, error);
    }
  }

  Future<Map<String, dynamic>> _lookFor(
    String key,
    String id,
    Future<Map<String, dynamic>?> Function(String id) find,
    Object error,
  ) async {
    _unanswered[key] = (id: id, at: _now());
    Map<String, dynamic>? row;
    try {
      row = await find(id).timeout(lookFor);
    } catch (_) {
      // Still no connection: the next try uses the same id.
    }
    if (row == null) throw error;
    _unanswered.remove(key);
    return row;
  }

  /// Whether the database itself refused, so nothing was stored: its codes
  /// have five characters, the API's start with PGRST. Anything else (no
  /// connection, a deadline, a gateway that gave up) says nothing about the
  /// row, which may still appear: what belongs to it must be kept.
  static bool refused(Object error) {
    if (error is! sb.PostgrestException) return false;
    final code = error.code ?? '';
    return code.length == 5 || code.startsWith('PGRST');
  }
}
