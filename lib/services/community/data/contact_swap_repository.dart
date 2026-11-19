import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../auth/auth_controller.dart';
import '../../../config/app_config.dart';
import '../../../platform/phone_numbers.dart';

/// "Continue on WhatsApp" in a chat of two (0043): one person asks with
/// their number, the other agrees with theirs or says not now; only then
/// does each see the other's number.
enum ContactSwapStatus { pending, accepted, declined }

/// The request of one direct chat.
class ContactSwap {
  const ContactSwap({
    required this.channelId,
    required this.requesterId,
    required this.status,
    this.answeredAt,
  });

  final String channelId;
  final String requesterId;
  final ContactSwapStatus status;
  final DateTime? answeredAt;

  bool askedBy(String? userId) => requesterId == userId;
}

enum ContactSwapFailure {
  /// Asked, declined, and less than 30 days ago.
  declinedRecently,

  /// Five requests today already.
  rateLimited,

  /// Not a phone number.
  invalidPhone,

  /// A block between the two, or not a chat of two.
  closed,

  /// No connection, or 0043 is not applied yet.
  unavailable,
}

class ContactSwapException implements Exception {
  const ContactSwapException(this.failure);
  final ContactSwapFailure failure;

  @override
  String toString() => 'ContactSwapException(${failure.name})';
}

abstract class ContactSwapRepository {
  /// The request of direct chat [channelId], if there is one.
  Future<ContactSwap?> swap(String channelId);

  /// Asks to continue on WhatsApp with [phone] (E.164). Returns the new
  /// status: accepted when the other person had asked already.
  Future<ContactSwapStatus> request(String channelId, String phone);

  /// Answers the other person's request: yes with [phone], or not now.
  Future<ContactSwapStatus> answer(
    String channelId, {
    required bool accept,
    String? phone,
  });

  /// Withdraws a request or stops sharing the numbers.
  Future<void> cancel(String channelId);

  /// The other person's number, once both agreed.
  Future<String?> otherPhone(String channelId);
}

/// In memory, for the demo and tests. [peopleOf] names the two people of
/// a direct chat; [requestAs] and [answerAs] play the other one's side.
class FakeContactSwapRepository implements ContactSwapRepository {
  FakeContactSwapRepository({
    required String Function() viewerId,
    required List<String> Function(String channelId) peopleOf,
    DateTime Function()? now,
    this.latency = const Duration(milliseconds: 300),
  }) : _viewer = viewerId,
       _peopleOf = peopleOf,
       _now = now ?? DateTime.now;

  final String Function() _viewer;
  final List<String> Function(String channelId) _peopleOf;
  final DateTime Function() _now;
  final Duration latency;

  final swaps = <String, ContactSwap>{};

  /// The numbers each person gave.
  final phones = <String, String>{};

  /// (blocker, blocked)
  final blocks = <(String, String)>{};

  Future<void> _wait() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
  }

  String _other(String channelId, String me) {
    final people = _peopleOf(channelId);
    final other = people.where((p) => p != me).firstOrNull;
    if (people.length != 2 || !people.contains(me) || other == null) {
      throw const ContactSwapException(ContactSwapFailure.closed);
    }
    if (blocks.contains((me, other)) || blocks.contains((other, me))) {
      throw const ContactSwapException(ContactSwapFailure.closed);
    }
    return other;
  }

  void _save(String user, String? phone) {
    final clean = phone?.trim() ?? '';
    if (toE164(clean) != clean) {
      throw const ContactSwapException(ContactSwapFailure.invalidPhone);
    }
    phones[user] = clean;
  }

  @override
  Future<ContactSwap?> swap(String channelId) async {
    await _wait();
    return swaps[channelId];
  }

  @override
  Future<ContactSwapStatus> request(String channelId, String phone) async {
    await _wait();
    return requestAs(_viewer(), channelId, phone);
  }

  /// [user] asks in [channelId] (the other side, in tests).
  ContactSwapStatus requestAs(String user, String channelId, String phone) {
    final other = _other(channelId, user);
    final swap = swaps[channelId];
    if (swap != null &&
        (swap.status == ContactSwapStatus.accepted ||
            (swap.status == ContactSwapStatus.pending &&
                swap.requesterId == other))) {
      _save(user, phone);
      swaps[channelId] = ContactSwap(
        channelId: channelId,
        requesterId: swap.requesterId,
        status: ContactSwapStatus.accepted,
        answeredAt: _now(),
      );
      return ContactSwapStatus.accepted;
    }
    if (swap != null &&
        swap.status == ContactSwapStatus.declined &&
        swap.requesterId == user &&
        _now().difference(swap.answeredAt ?? _now()).inDays < 30) {
      throw const ContactSwapException(ContactSwapFailure.declinedRecently);
    }
    _save(user, phone);
    swaps[channelId] = ContactSwap(
      channelId: channelId,
      requesterId: user,
      status: ContactSwapStatus.pending,
    );
    return ContactSwapStatus.pending;
  }

  @override
  Future<ContactSwapStatus> answer(
    String channelId, {
    required bool accept,
    String? phone,
  }) async {
    await _wait();
    return answerAs(_viewer(), channelId, accept: accept, phone: phone);
  }

  /// [user] answers the request in [channelId] (the other side, in tests).
  ContactSwapStatus answerAs(
    String user,
    String channelId, {
    required bool accept,
    String? phone,
  }) {
    final other = _other(channelId, user);
    final swap = swaps[channelId];
    if (swap == null ||
        swap.status != ContactSwapStatus.pending ||
        swap.requesterId != other) {
      throw const ContactSwapException(ContactSwapFailure.closed);
    }
    if (accept) _save(user, phone);
    final status = accept
        ? ContactSwapStatus.accepted
        : ContactSwapStatus.declined;
    swaps[channelId] = ContactSwap(
      channelId: channelId,
      requesterId: swap.requesterId,
      status: status,
      answeredAt: _now(),
    );
    return status;
  }

  @override
  Future<void> cancel(String channelId) async {
    await _wait();
    if (swaps[channelId]?.status != ContactSwapStatus.declined) {
      swaps.remove(channelId);
    }
  }

  @override
  Future<String?> otherPhone(String channelId) async {
    await _wait();
    final other = _other(channelId, _viewer());
    if (swaps[channelId]?.status != ContactSwapStatus.accepted) return null;
    return phones[other];
  }
}

class SupabaseContactSwapRepository implements ContactSwapRepository {
  SupabaseContactSwapRepository(this._client);

  final sb.SupabaseClient _client;

  static const _timeout = Duration(seconds: 20);

  static ContactSwapFailure failureOf(String message) {
    final text = message.toLowerCase();
    if (text.contains('declined_recently')) {
      return ContactSwapFailure.declinedRecently;
    }
    if (text.contains('rate_limited')) return ContactSwapFailure.rateLimited;
    if (text.contains('invalid_phone')) return ContactSwapFailure.invalidPhone;
    if (text.contains('chat_closed') ||
        text.contains('not_direct') ||
        text.contains('no_request')) {
      return ContactSwapFailure.closed;
    }
    return ContactSwapFailure.unavailable;
  }

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } on sb.PostgrestException catch (e) {
      throw ContactSwapException(failureOf(e.message));
    } on ContactSwapException {
      rethrow;
    } catch (_) {
      throw const ContactSwapException(ContactSwapFailure.unavailable);
    }
  }

  static ContactSwapStatus _status(Object? value) => switch (value) {
    'accepted' => ContactSwapStatus.accepted,
    'declined' => ContactSwapStatus.declined,
    _ => ContactSwapStatus.pending,
  };

  @override
  Future<ContactSwap?> swap(String channelId) async {
    try {
      final row = await _client
          .from('chat_contact_swaps')
          .select('requester_id, status, answered_at')
          .eq('channel_id', channelId)
          .maybeSingle()
          .timeout(_timeout);
      if (row == null) return null;
      return ContactSwap(
        channelId: channelId,
        requesterId: '${row['requester_id']}',
        status: _status(row['status']),
        answeredAt: DateTime.tryParse('${row['answered_at']}')?.toLocal(),
      );
    } catch (_) {
      // No such table before 0043, or offline: nothing to show.
      return null;
    }
  }

  @override
  Future<ContactSwapStatus> request(String channelId, String phone) => _guard(
    () async => _status(
      await _client.rpc(
        'contact_swap_request',
        params: {'p_channel': channelId, 'p_phone': phone},
      ),
    ),
  );

  @override
  Future<ContactSwapStatus> answer(
    String channelId, {
    required bool accept,
    String? phone,
  }) => _guard(
    () async => _status(
      await _client.rpc(
        'contact_swap_answer',
        params: {'p_channel': channelId, 'p_accept': accept, 'p_phone': phone},
      ),
    ),
  );

  @override
  Future<void> cancel(String channelId) => _guard(
    () => _client.rpc('contact_swap_cancel', params: {'p_channel': channelId}),
  );

  @override
  Future<String?> otherPhone(String channelId) => _guard(() async {
    final phone = await _client.rpc(
      'contact_swap_phone',
      params: {'p_channel': channelId},
    );
    return phone is String && phone.isNotEmpty ? phone : null;
  });
}

/// The two people of the demo's direct chat with Maya (`pc-maya`).
List<String> _demoPeople(String channelId) =>
    channelId == 'pc-maya' ? const ['demo', 'u-maya'] : const [];

final contactSwapRepositoryProvider = Provider<ContactSwapRepository>(
  (ref) => AppConfig.hasSupabase
      ? SupabaseContactSwapRepository(sb.Supabase.instance.client)
      : FakeContactSwapRepository(
          viewerId: () => ref.read(authControllerProvider).value?.id ?? '',
          peopleOf: _demoPeople,
        ),
);
