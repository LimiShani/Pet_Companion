import '../../../platform/create_once.dart';
import '../../../platform/session.dart';
import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../auth/app_user.dart';
import 'audience.dart';
import 'chat_repository.dart';
import 'community_models.dart';
import 'supabase_community_support.dart';

/// [ChatRepository] backed by Supabase: rooms in `chat_channels`, messages
/// in `chat_messages` and reactions in `chat_message_reactions`, both live
/// through Supabase Realtime; read markers through `mark_chat_read` and the
/// room list from `chat_room_summaries` (`0003_community.sql`,
/// `0021_community_chat_safety.sql`). Private chats, their members and
/// invitations go through the functions of `0026_private_chats.sql`.
///
/// Row level security leaves out messages of blocked members, messages the
/// viewer reported and messages hidden by reports, and keeps a private
/// chat's messages to its joined members from the moment they were
/// brought in.
class SupabaseChatRepository implements ChatRepository {
  SupabaseChatRepository(sb.SupabaseClient client)
    : _backend = client,
      _names = ProfileNames(client) {
    _photos = CommunityPhotos(() => _client);
  }

  final sb.SupabaseClient _backend;
  sb.SupabaseClient get _client {
    checkSession();
    return _backend;
  }

  final ProfileNames _names;
  late final CommunityPhotos _photos;
  final _creates = CreateOnce();

  /// Messages a reply points at that were not in the same batch.
  final _replyRows = <String, Map<String, dynamic>?>{};

  /// Whether each channel asked about is a private chat.
  final _private = <String, bool>{};

  /// Whether [channelId] is a private chat, whose photos go to its own
  /// folder. A room (or a database before 0026) is not. Without an answer
  /// it throws: a private photo must not go to the rooms' folder.
  Future<bool> _isPrivate(String channelId) async {
    if (_private[channelId] case final known?) return known;
    try {
      final row = await _client
          .from('chat_channels')
          .select('kind')
          .eq('id', channelId)
          .maybeSingle();
      return _private[channelId] = row?['kind'] == 'private';
    } on sb.PostgrestException catch (e) {
      if (e.code == '42703' || e.code == 'PGRST204') return false;
      rethrow;
    }
  }

  /// How many of the latest messages a conversation shows.
  static const historySize = 200;

  @override
  Future<List<ChatChannel>> fetchChannels() => guardCommunity(() async {
    // All columns rather than a list: `audience` arrives with
    // 0007_community_phase1.sql, and rooms must still load before it
    // is run (every room then counts as shared).
    final rows = await _client
        .from('chat_channels')
        .select()
        .order('sort_order', ascending: true)
        .order('name', ascending: true);
    return [
      for (final row in rows)
        // Private chats are listed apart (`kind` arrives with 0026).
        if (row['kind'] != 'private')
          ChatChannel(
            id: row['id'] as String,
            name: row['name'] as String,
            description: row['description'] as String? ?? '',
            audience: Audience.fromKey(row['audience'] as String?),
          ),
    ];
  });

  @override
  Future<Map<String, ChatRoomSummary>> fetchRoomSummaries({
    required AppUser viewer,
  }) => guardCommunity(() async {
    final rows = await _client.from('chat_room_summaries').select();
    final lines = {
      for (final row in rows)
        row['channel_id'] as String: ?ChatSystemLine.fromJson(
          row['last_system'],
        ),
    };
    final names = await _names.resolve([
      for (final line in lines.values) ...line.userIds,
    ]);
    return {
      for (final row in rows)
        if (row['last_message_id'] != null)
          row['channel_id'] as String: ChatRoomSummary(
            channelId: row['channel_id'] as String,
            lastAuthorId: row['last_author_id'] as String?,
            lastAuthorName: storedAuthorName(
              row['last_author_name'] as String?,
            ),
            lastText: row['last_body'] as String? ?? '',
            lastHasPhoto: row['last_has_photo'] as bool? ?? false,
            lastMessageAt: parseTimestamp(row['last_message_at']),
            unread: (row['unread_count'] as num?)?.toInt() ?? 0,
            lastSystem: lines[row['channel_id']]?.withNames(names),
          ),
    };
  });

  @override
  Future<void> markRead({required AppUser viewer, required String channelId}) =>
      guardCommunity(() async {
        await _client.rpc('mark_chat_read', params: {'p_channel': channelId});
      });

  @override
  Stream<List<ChatMessage>> watchMessages(
    String channelId, {
    String? viewerId,
  }) {
    final viewer = viewerId ?? _backend.auth.currentUser?.id;
    StreamSubscription<List<Map<String, dynamic>>>? messages;
    StreamSubscription<List<Map<String, dynamic>>>? reactions;
    List<Map<String, dynamic>>? messageRows;
    List<Map<String, dynamic>>? reactionRows;
    var generation = 0;
    late final StreamController<List<ChatMessage>> out;

    Future<void> emit() async {
      final rows = messageRows;
      final reacted = reactionRows;
      if (rows == null || reacted == null) return;
      final mine = ++generation;
      try {
        // Newest first from the server, so the limit keeps the latest; the
        // screen wants oldest first.
        final list = await _toMessages(rows.reversed.toList(), reacted, viewer);
        if (mine == generation && !out.isClosed) out.add(list);
      } catch (e, stackTrace) {
        if (!out.isClosed) out.addError(communityExceptionFrom(e), stackTrace);
      }
    }

    out = StreamController<List<ChatMessage>>(
      onListen: () {
        // `.stream` loads the latest rows, then keeps the list current from
        // Realtime inserts, updates and deletes.
        messages = _client
            .from('chat_messages')
            .stream(primaryKey: ['id'])
            .eq('channel_id', channelId)
            .order('created_at', ascending: false)
            .limit(historySize)
            .listen(
              (rows) {
                messageRows = rows;
                emit();
              },
              onError: (Object error, StackTrace stackTrace) {
                if (!out.isClosed) {
                  out.addError(communityExceptionFrom(error), stackTrace);
                }
              },
            );
        reactions = _client
            .from('chat_message_reactions')
            .stream(primaryKey: ['message_id', 'user_id', 'emoji'])
            .eq('channel_id', channelId)
            // The latest ones: the messages on screen are the latest too.
            .order('created_at', ascending: false)
            .limit(2000)
            .listen(
              (rows) {
                reactionRows = rows;
                emit();
              },
              // Reactions are a nicety: a room still works without them
              // (before 0021 is run, or when Realtime drops them).
              onError: (Object error, StackTrace stackTrace) {
                reactionRows ??= const [];
                emit();
              },
            );
      },
      onCancel: () async {
        await messages?.cancel();
        await reactions?.cancel();
        await out.close();
      },
    );
    return out.stream;
  }

  @override
  Future<List<ChatMessage>> fetchOlder(
    String channelId, {
    required DateTime before,
    String? viewerId,
    int limit = 50,
  }) => guardCommunity(() async {
    final rows = await _client
        .from('chat_messages')
        .select()
        .eq('channel_id', channelId)
        .lt('created_at', before.toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .limit(limit);
    if (rows.isEmpty) return const <ChatMessage>[];
    List<Map<String, dynamic>> reacted;
    try {
      reacted = await _client.from('chat_message_reactions').select().inFilter(
        'message_id',
        [for (final row in rows) row['id']],
      );
    } catch (_) {
      reacted = const [];
    }
    return _toMessages(
      rows.reversed.toList(),
      reacted,
      viewerId ?? _backend.auth.currentUser?.id,
    );
  });

  @override
  Future<ChatMessage> sendMessage({
    required AppUser author,
    required String channelId,
    required String text,
    PickedPhoto? photo,
    String? replyToId,
  }) => guardCommunity(() async {
    final body = text.trim();
    if (body.isEmpty && photo == null) {
      throw const CommunityException(CommunityFailure.emptyMessage);
    }
    _names.remember(author.id, author.displayName);
    final photoPath = photo == null
        ? null
        : await _photos.upload(
            author.id,
            photo,
            privateChatId: await _isPrivate(channelId) ? channelId : null,
          );
    final Map<String, dynamic> row;
    try {
      final values = {
        'channel_id': channelId,
        'author_id': author.id,
        'body': body,
        // Only sent when used, so text messages still work before
        // 0021_community_chat_safety.sql has run.
        'reply_to': ?replyToId,
        'photo_path': ?photoPath,
      };
      final columns = 'id, created_at${photoPath == null ? '' : ', photo_path'}';
      row = await _creates.run(
        table: 'chat_messages',
        content: {...values, 'photo_path': photo?.bytes.length},
        insert: (id) => _client
            .from('chat_messages')
            .insert({'id': id, ...values})
            .select(columns)
            .single(),
        find: (id) => _client
            .from('chat_messages')
            .select(columns)
            .eq('id', id)
            .maybeSingle(),
      );
    } catch (error) {
      // When the answer was lost the message may still appear: its photo
      // then stays reserved, for the clean-up to look at.
      if (photoPath != null && CreateOnce.refused(error)) {
        await _photos.remove(photoPath);
      }
      rethrow;
    }
    if (photoPath != null && row['photo_path'] == photoPath) {
      await _photos.attached(photoPath);
    }
    return ChatMessage(
      id: row['id'] as String,
      channelId: channelId,
      authorId: author.id,
      authorName: storedAuthorName(author.displayName),
      text: body,
      sentAt: parseTimestamp(row['created_at']),
      photo: photo == null ? null : MemoryPostPhoto(photo.bytes),
      replyToId: replyToId,
    );
  });

  @override
  Future<void> deleteMessage({
    required AppUser viewer,
    required String messageId,
  }) => guardCommunity(() async {
    final deleted = await _client
        .from('chat_messages')
        .delete()
        .eq('id', messageId)
        .eq('author_id', viewer.id)
        .select('photo_path');
    if (deleted.isEmpty) {
      throw const CommunityException(CommunityFailure.notAllowed);
    }
    // The database queued the photo for clean-up; remove it now.
    if (deleted.first['photo_path'] case final String path) {
      await _photos.remove(path);
    }
  });

  @override
  Future<void> setReaction({
    required AppUser viewer,
    required String messageId,
    required String emoji,
    required bool on,
  }) => guardCommunity(() async {
    final table = _client.from('chat_message_reactions');
    if (on) {
      // The room is filled in by the database from the message.
      await table.upsert(
        {'message_id': messageId, 'user_id': viewer.id, 'emoji': emoji},
        onConflict: 'message_id,user_id,emoji',
        ignoreDuplicates: true,
      );
    } else {
      await table
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', viewer.id)
          .eq('emoji', emoji);
    }
  });

  @override
  Future<void> reportMessage({
    required AppUser viewer,
    required String messageId,
    required ReportReason reason,
  }) => guardCommunity(() async {
    await _client
        .from('chat_message_reports')
        .upsert(
          {
            'message_id': messageId,
            'reporter_id': viewer.id,
            'reason': reason.name,
          },
          onConflict: 'message_id,reporter_id',
          ignoreDuplicates: true,
        );
  });

  /// Rows, oldest first, as messages: author names from profiles (Realtime
  /// rows carry only ids), photo links, the messages replies point at, and
  /// reactions grouped by emoji.
  Future<List<ChatMessage>> _toMessages(
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> reactionRows,
    String? viewerId,
  ) async {
    final byId = {for (final row in rows) row['id'] as String: row};

    final missingReplies = {
      for (final row in rows)
        if (row['reply_to'] case final String id
            when !byId.containsKey(id) && !_replyRows.containsKey(id))
          id,
    }.toList();
    if (missingReplies.isNotEmpty) {
      try {
        final found = await _client
            .from('chat_messages')
            .select('id, author_id, body, photo_path')
            .inFilter('id', missingReplies);
        for (final id in missingReplies) {
          _replyRows[id] = null;
        }
        for (final row in found) {
          _replyRows[row['id'] as String] = row;
        }
      } catch (_) {
        // The reply shows without its quote.
      }
    }
    Map<String, dynamic>? repliedRow(String? id) =>
        id == null ? null : byId[id] ?? _replyRows[id];

    final lines = {
      for (final row in rows)
        row['id'] as String: ?ChatSystemLine.fromJson(row['system']),
    };
    final names = await _names.resolve([
      for (final row in rows) row['author_id'] as String,
      for (final row in rows)
        if (repliedRow(row['reply_to'] as String?) case final replied?)
          replied['author_id'] as String,
      for (final line in lines.values) ...line.userIds,
    ]);
    final links = await _photos.links([
      for (final row in rows)
        if (row['photo_path'] case final String path) path,
    ]);

    final reactions = <String, Map<String, Set<String>>>{};
    for (final row in reactionRows) {
      reactions
          .putIfAbsent(row['message_id'] as String, () => {})
          .putIfAbsent(row['emoji'] as String, () => {})
          .add(row['user_id'] as String);
    }

    return [
      for (final row in rows)
        () {
          final id = row['id'] as String;
          final path = row['photo_path'] as String?;
          final url = path == null ? null : links[path];
          final replyId = row['reply_to'] as String?;
          final replied = repliedRow(replyId);
          final mine = reactions[id] ?? const <String, Set<String>>{};
          return ChatMessage(
            id: id,
            channelId: row['channel_id'] as String,
            authorId: row['author_id'] as String,
            authorName: names[row['author_id']] ?? '',
            text: row['body'] as String? ?? '',
            sentAt: parseTimestamp(row['created_at']),
            photo: path == null || url == null
                ? null
                : RemotePostPhoto(url: url, cacheKey: path),
            replyToId: replyId,
            viaAgent: row['via_agent'] == true,
            replyTo: replied == null
                ? null
                : ChatReplyPreview(
                    messageId: replied['id'] as String,
                    authorId: replied['author_id'] as String,
                    authorName: names[replied['author_id']] ?? '',
                    text: replied['body'] as String? ?? '',
                    hasPhoto: replied['photo_path'] != null,
                  ),
            reactions: [
              for (final emoji in chatReactions)
                if (mine[emoji] case final who? when who.isNotEmpty)
                  ChatReaction(
                    emoji: emoji,
                    count: who.length,
                    mine: who.contains(viewerId),
                  ),
            ],
            system: lines[id]?.withNames(names),
          );
        }(),
    ];
  }

  // ---------------------------------------------------------------------
  // Private chats (0026_private_chats.sql).
  // ---------------------------------------------------------------------

  List<Map<String, dynamic>> _list(Object? value) => [
    for (final item in (value as List?) ?? const [])
      Map<String, dynamic>.from(item as Map),
  ];

  @override
  Future<List<PrivateChat>> fetchPrivateChats({required AppUser viewer}) =>
      guardCommunity(() async {
        final rows = _list(await _client.rpc('my_private_chats'));
        return [
          for (final row in rows)
            PrivateChat(
              id: row['id'] as String,
              name: row['name'] as String? ?? '',
              createdBy: row['created_by'] as String?,
              createdAt: parseTimestamp(row['created_at']),
              directWith: row['direct_with'] as String?,
              directName: storedAuthorName(row['direct_name'] as String?),
              muted: row['muted'] as bool? ?? false,
              closed: row['closed'] as bool? ?? false,
              members: [
                for (final m in _list(row['members']))
                  PrivateChatMember(
                    userId: m['user_id'] as String,
                    name: storedAuthorName(m['name'] as String?),
                    role: m['role'] == 'admin'
                        ? ChatRole.admin
                        : ChatRole.member,
                    joined: m['status'] == 'joined',
                    invitedBy: m['invited_by'] as String?,
                    invitedAt: parseTimestamp(m['invited_at']),
                    joinedAt: m['joined_at'] == null
                        ? null
                        : parseTimestamp(m['joined_at']),
                  ),
              ],
            ),
        ];
      });

  @override
  Future<List<ChatInvitation>> fetchInvitations({required AppUser viewer}) =>
      guardCommunity(() async {
        final rows = _list(await _client.rpc('my_chat_invitations'));
        return [
          for (final row in rows)
            ChatInvitation(
              channelId: row['channel_id'] as String,
              name: row['name'] as String? ?? '',
              direct: row['direct'] as bool? ?? false,
              inviterId: row['inviter_id'] as String? ?? '',
              inviterName: storedAuthorName(row['inviter_name'] as String?),
              participantCount: (row['participants'] as num?)?.toInt() ?? 0,
              invitedAt: parseTimestamp(row['invited_at']),
            ),
        ];
      });

  @override
  Future<List<ChatPerson>> fetchPeople({
    required AppUser viewer,
    String search = '',
  }) => guardCommunity(() async {
    final rows = _list(
      await _client.rpc(
        'chat_people',
        params: {'p_search': search.trim(), 'p_limit': 40},
      ),
    );
    return [
      for (final row in rows)
        ChatPerson(
          id: row['id'] as String,
          name: storedAuthorName(row['name'] as String?),
          city: row['city'] as String? ?? '',
          recent: row['recent'] as bool? ?? false,
        ),
    ];
  });

  @override
  Future<String> createPrivateChat({
    required AppUser viewer,
    required List<String> memberIds,
    String name = '',
  }) => guardCommunity(() async {
    final id = await _client.rpc(
      'create_private_chat',
      params: {'p_invitees': memberIds, 'p_name': name.trim()},
    );
    return id as String;
  });

  @override
  Future<void> inviteToPrivateChat({
    required AppUser viewer,
    required String channelId,
    required List<String> memberIds,
  }) => guardCommunity(() async {
    await _client.rpc(
      'invite_to_private_chat',
      params: {'p_channel': channelId, 'p_users': memberIds},
    );
  });

  @override
  Future<void> answerInvitation({
    required AppUser viewer,
    required String channelId,
    required bool accept,
  }) => guardCommunity(() async {
    await _client.rpc(
      'answer_chat_invitation',
      params: {'p_channel': channelId, 'p_accept': accept},
    );
  });

  @override
  Future<void> leavePrivateChat({
    required AppUser viewer,
    required String channelId,
  }) => guardCommunity(() async {
    await _client.rpc('leave_private_chat', params: {'p_channel': channelId});
  });

  @override
  Future<void> removeFromPrivateChat({
    required AppUser viewer,
    required String channelId,
    required String memberId,
  }) => guardCommunity(() async {
    await _client.rpc(
      'remove_from_private_chat',
      params: {'p_channel': channelId, 'p_user': memberId},
    );
  });

  @override
  Future<void> makePrivateChatAdmin({
    required AppUser viewer,
    required String channelId,
    required String memberId,
  }) => guardCommunity(() async {
    await _client.rpc(
      'make_private_chat_admin',
      params: {'p_channel': channelId, 'p_user': memberId},
    );
  });

  @override
  Future<void> renamePrivateChat({
    required AppUser viewer,
    required String channelId,
    required String name,
  }) => guardCommunity(() async {
    await _client.rpc(
      'rename_private_chat',
      params: {'p_channel': channelId, 'p_name': name.trim()},
    );
  });

  @override
  Future<void> setPrivateChatMuted({
    required AppUser viewer,
    required String channelId,
    required bool muted,
  }) => guardCommunity(() async {
    await _client.rpc(
      'set_private_chat_muted',
      params: {'p_channel': channelId, 'p_muted': muted},
    );
  });
}
