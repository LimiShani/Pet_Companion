import '../../../platform/create_once.dart';
import '../../../platform/session.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../auth/app_user.dart';
import 'audience.dart';
import 'community_models.dart';
import 'feed_repository.dart';
import 'supabase_community_support.dart';

/// [FeedRepository] backed by Supabase (tables and policies in
/// `supabase/migrations/0003_community.sql`; kinds and animals in 0022,
/// a post's locality and a recommendation's place in 0036).
///
/// Row level security holds every write to `auth.uid()`, so the user
/// passed to a call must be the signed-in one.
class SupabaseFeedRepository implements FeedRepository {
  SupabaseFeedRepository(sb.SupabaseClient client)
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

  static const photoBucket = CommunityPhotos.bucket;

  @override
  Future<List<Post>> fetchPosts({
    required AppUser viewer,
    FeedQuery query = const FeedQuery(),
    DateTime? before,
    int limit = feedPageSize,
  }) => guardCommunity(() async {
    // The view adds the author's name, the counts and "liked by me";
    // posts the viewer reported, hidden posts and blocked members' posts
    // are filtered out by the select policies.
    List<Map<String, dynamic>> rows;
    try {
      rows = await _feedRows(query, before, limit, kinds: true, places: true);
    } on sb.PostgrestException catch (e) {
      if (!_missingColumn(e)) rethrow;
      // Before 0036 no post has a locality: none is near.
      if (query.localities != null) return const [];
      try {
        // Before 0036 the words are looked for in the text alone.
        rows = await _feedRows(
          query,
          before,
          limit,
          kinds: true,
          places: false,
        );
      } on sb.PostgrestException catch (e) {
        if (!_missingColumn(e)) rethrow;
        // Before 0022 there are no kinds or animals: every post is a moment
        // for everyone, so a narrower kind finds nothing.
        if (query.kind != null && query.kind != PostKind.moment) {
          return const [];
        }
        rows = await _feedRows(
          query,
          before,
          limit,
          kinds: false,
          places: false,
        );
      }
    }
    final urls = await _photos.links([
      for (final row in rows) ...[
        if (row['photo_path'] case final String path) path,
        if (row['thumb_path'] case final String path) path,
      ],
    ]);
    return [for (final row in rows) _toPost(row, urls)];
  });

  Future<List<Map<String, dynamic>>> _feedRows(
    FeedQuery query,
    DateTime? before,
    int limit, {
    required bool kinds,
    required bool places,
  }) async {
    var request = _client.from('community_feed').select();
    if (kinds) {
      if (query.kind case final kind?) request = request.eq('kind', kind.key);
      if (query.audiences case final audiences?) {
        request = request.inFilter('audience', [
          for (final a in audiences) a.key,
        ]);
      }
      if (query.localities case final localities?) {
        if (localities.isEmpty) return const [];
        request = request.inFilter('locality_code', localities.toList());
      }
    }
    if (query.authorId case final author?) {
      request = request.eq('author_id', author);
    }
    final words = query.search.trim();
    if (words.isNotEmpty) {
      if (places && _plainWords.hasMatch(words)) {
        // The text or a recommendation's place (0036).
        final pattern = '"%$words%"';
        request = request.or('body.ilike.$pattern,place_name.ilike.$pattern');
      } else {
        request = request.ilike('body', '%${_escapeLike(words)}%');
      }
    }
    if (before != null) {
      request = request.lt('created_at', before.toUtc().toIso8601String());
    }
    return request.order('created_at', ascending: false).limit(limit);
  }

  /// A column this app asks for that the database does not have yet: a
  /// migration has not been run.
  static bool _missingColumn(sb.PostgrestException e) =>
      e.code == '42703' ||
      e.code == 'PGRST204' ||
      e.message.toLowerCase().contains('column');

  @override
  Future<Post?> fetchPost({required AppUser viewer, required String postId}) =>
      guardCommunity(() async {
        final row = await _client
            .from('community_feed')
            .select()
            .eq('id', postId)
            .maybeSingle();
        if (row == null) return null;
        final urls = await _photos.links([
          if (row['photo_path'] case final String path) path,
        ]);
        return _toPost(row, urls);
      });

  @override
  Future<Post> updatePost({
    required AppUser viewer,
    required Post post,
    required String text,
    required PostKind kind,
  }) => guardCommunity(() async {
    final body = text.trim();
    if (body.isEmpty) {
      throw const CommunityException(CommunityFailure.emptyPost);
    }
    final rows = await _client
        .from('community_posts')
        .update({
          'body': body,
          'kind': kind.key,
          // Only a recommendation keeps a place (0036).
          if (kind != PostKind.recommendation && post.placeName != null)
            'place_name': null,
        })
        .eq('id', post.id)
        .eq('author_id', viewer.id)
        .select('edited_at');
    if (rows.isEmpty) {
      throw const CommunityException(CommunityFailure.notYourPost);
    }
    final edited = rows.first['edited_at'];
    return post.copyWith(
      text: body,
      kind: kind,
      editedAt: edited == null ? null : parseTimestamp(edited),
      placeName: kind == PostKind.recommendation ? null : () => null,
    );
  });

  @override
  Future<void> setHelpful({
    required AppUser viewer,
    required String postId,
    String? commentId,
  }) => guardCommunity(() async {
    final rows = await _client
        .from('community_posts')
        .update({'helpful_comment_id': commentId})
        .eq('id', postId)
        .eq('author_id', viewer.id)
        .select('id');
    if (rows.isEmpty) {
      throw const CommunityException(CommunityFailure.notYourPost);
    }
  });

  /// Words safe to put in a PostgREST `or` filter as they are (letters,
  /// digits, spaces, apostrophes, dots and dashes).
  static final _plainWords = RegExp(r"^[\p{L}\p{N} '.\-]+$", unicode: true);

  /// [words] as a literal inside an `ilike` pattern.
  static String _escapeLike(String words) => words
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  @override
  Future<Post> createPost({
    required AppUser author,
    required String text,
    String? petName,
    PickedPhoto? photo,
    PostKind kind = PostKind.moment,
    Audience audience = Audience.everyone,
    String? localityCode,
    String? placeName,
  }) => guardCommunity(() async {
    final body = text.trim();
    if (body.isEmpty) {
      throw const CommunityException(CommunityFailure.emptyPost);
    }
    final pet = petName?.trim() ?? '';
    final trimmedPlace = placeName?.trim() ?? '';
    final place = kind == PostKind.recommendation && trimmedPlace.isNotEmpty
        ? trimmedPlace
        : null;

    // Both at once; the small copy never fails the post.
    final smallCopy = photo == null
        ? Future<String?>.value()
        : _photos.uploadSmall(author.id, photo);
    final photoPath = photo == null
        ? null
        : await _photos.upload(author.id, photo);
    final thumbPath = await smallCopy;

    final values = {
      'author_id': author.id,
      'body': body,
      'pet_name': pet.isEmpty ? null : pet,
      'photo_path': photoPath,
    };
    Future<Map<String, dynamic>> insert(
      String id,
      Map<String, dynamic> values,
    ) => _client
        .from('community_posts')
        .insert({'id': id, ...values})
        .select('id, created_at, photo_path')
        .single();
    final kinds = {
      ...values,
      if (kind != PostKind.moment) 'kind': kind.key,
      if (audience != Audience.everyone) 'audience': audience.key,
    };
    final placed = {
      ...kinds,
      'locality_code': ?localityCode,
      'place_name': ?place,
    };
    // The newest columns first; each step is for a database without them:
    // before 0047 a post has no small photo, before 0036 no locality or
    // place, before 0022 no kind or animal.
    final attempts = [
      if (thumbPath != null) {...placed, 'thumb_path': thumbPath},
      placed,
      if (localityCode != null || place != null) kinds,
      if (kinds.length > values.length) values,
    ];
    var stored = attempts.first;
    final Map<String, dynamic> row;
    try {
      row = await _creates.run(
        table: 'community_posts',
        content: {...placed, 'photo_path': photo?.bytes.length},
        insert: (id) async {
          for (final attempt in attempts) {
            stored = attempt;
            try {
              return await insert(id, attempt);
            } on sb.PostgrestException catch (e) {
              if (!_missingColumn(e) || identical(attempt, attempts.last)) {
                rethrow;
              }
            }
          }
          throw StateError('No attempt');
        },
        find: (id) => _client
            .from('community_posts')
            .select('id, created_at, photo_path')
            .eq('id', id)
            .maybeSingle(),
      );
    } catch (error) {
      // Do not leave an orphan picture behind. When the answer was lost the
      // post may still appear, so its pictures stay reserved instead.
      if (CreateOnce.refused(error)) {
        if (photoPath != null) await _photos.remove(photoPath);
        if (thumbPath != null) await _photos.remove(thumbPath);
      }
      rethrow;
    }

    // An earlier try may have been stored, with its own copy of the picture:
    // then this copy stays reserved, and the clean-up removes it.
    if (photoPath != null && row['photo_path'] == photoPath) {
      await _photos.attached(photoPath);
      if (stored['thumb_path'] case final String path) {
        await _photos.attached(path);
      }
    }
    return Post(
      id: row['id'] as String,
      authorId: author.id,
      authorName: storedAuthorName(author.displayName),
      petName: pet.isEmpty ? null : pet,
      text: body,
      // Shown from memory until the next fetch brings a signed link.
      photo: photo == null ? null : MemoryPostPhoto(photo.bytes),
      createdAt: parseTimestamp(row['created_at']),
      kind: kind,
      audience: audience,
      localityCode: localityCode,
      placeName: place,
    );
  });

  @override
  Future<void> deletePost({required AppUser viewer, required String postId}) =>
      guardCommunity(() async {
        final deleted = await _client
            .from('community_posts')
            .delete()
            .eq('id', postId)
            .eq('author_id', viewer.id)
            .select('photo_path');
        if (deleted.isEmpty) {
          throw const CommunityException(CommunityFailure.notYourPost);
        }
        if (deleted.first['photo_path'] case final String path) {
          await _photos.remove(path);
        }
      });

  @override
  Future<void> setLiked({
    required AppUser viewer,
    required String postId,
    required bool liked,
  }) => guardCommunity(() async {
    final likes = _client.from('community_post_likes');
    if (liked) {
      // The primary key allows one like per member per post; liking
      // twice is simply ignored.
      await likes.upsert(
        {'post_id': postId, 'user_id': viewer.id},
        onConflict: 'post_id,user_id',
        ignoreDuplicates: true,
      );
    } else {
      await likes.delete().eq('post_id', postId).eq('user_id', viewer.id);
    }
  });

  @override
  Future<void> reportPost({
    required AppUser viewer,
    required String postId,
    required ReportReason reason,
  }) => guardCommunity(() async {
    await _client
        .from('community_reports')
        .upsert(
          {'post_id': postId, 'reporter_id': viewer.id, 'reason': reason.name},
          onConflict: 'post_id,reporter_id',
          ignoreDuplicates: true,
        );
  });

  @override
  Future<List<Comment>> fetchComments({required String postId}) =>
      guardCommunity(() async {
        final rows = await _client
            .from('community_comments')
            .select('id, post_id, author_id, body, created_at')
            .eq('post_id', postId)
            .order('created_at', ascending: true)
            .limit(500);
        final names = await _names.resolve([
          for (final row in rows) row['author_id'] as String,
        ]);
        return [
          for (final row in rows)
            Comment(
              id: row['id'] as String,
              postId: row['post_id'] as String,
              authorId: row['author_id'] as String,
              authorName: names[row['author_id']] ?? '',
              text: row['body'] as String,
              createdAt: parseTimestamp(row['created_at']),
            ),
        ];
      });

  @override
  Future<Comment> addComment({
    required AppUser author,
    required String postId,
    required String text,
  }) => guardCommunity(() async {
    final body = text.trim();
    if (body.isEmpty) {
      throw const CommunityException(CommunityFailure.emptyMessage);
    }
    final values = {'post_id': postId, 'author_id': author.id, 'body': body};
    final row = await _creates.run(
      table: 'community_comments',
      content: values,
      insert: (id) => _client
          .from('community_comments')
          .insert({'id': id, ...values})
          .select('id, created_at')
          .single(),
      find: (id) => _client
          .from('community_comments')
          .select('id, created_at')
          .eq('id', id)
          .maybeSingle(),
    );
    _names.remember(author.id, author.displayName);
    return Comment(
      id: row['id'] as String,
      postId: postId,
      authorId: author.id,
      authorName: storedAuthorName(author.displayName),
      text: body,
      createdAt: parseTimestamp(row['created_at']),
    );
  });

  @override
  Future<void> deleteComment({
    required AppUser viewer,
    required String commentId,
  }) => guardCommunity(() async {
    final deleted = await _client
        .from('community_comments')
        .delete()
        .eq('id', commentId)
        .eq('author_id', viewer.id)
        .select('id');
    if (deleted.isEmpty) {
      throw const CommunityException(CommunityFailure.notYourPost);
    }
  });

  Post _toPost(Map<String, dynamic> row, Map<String, String> photoUrls) {
    final path = row['photo_path'] as String?;
    final url = path == null ? null : photoUrls[path];
    final thumb = row['thumb_path'] as String?;
    final thumbUrl = thumb == null ? null : photoUrls[thumb];
    return Post(
      id: row['id'] as String,
      authorId: row['author_id'] as String,
      authorName: storedAuthorName(row['author_name'] as String?),
      petName: row['pet_name'] as String?,
      text: row['body'] as String,
      photo: path == null || url == null
          ? null
          : RemotePostPhoto(
              url: url,
              cacheKey: path,
              small: thumb == null || thumbUrl == null
                  ? null
                  : RemotePostPhoto(url: thumbUrl, cacheKey: thumb),
            ),
      createdAt: parseTimestamp(row['created_at']),
      likeCount: (row['like_count'] as num?)?.toInt() ?? 0,
      likedByMe: row['liked_by_me'] as bool? ?? false,
      commentCount: (row['comment_count'] as num?)?.toInt() ?? 0,
      kind: PostKind.fromKey(row['kind'] as String?),
      audience: Audience.fromKey(row['audience'] as String?),
      editedAt: row['edited_at'] == null
          ? null
          : parseTimestamp(row['edited_at']),
      helpfulCommentId: row['helpful_comment_id'] as String?,
      localityCode: row['locality_code'] as String?,
      placeName: row['place_name'] as String?,
    );
  }
}
