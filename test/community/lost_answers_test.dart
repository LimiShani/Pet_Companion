import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pet_companion/auth/app_user.dart';
import 'package:pet_companion/services/community/data/community_models.dart';
import 'package:pet_companion/services/community/data/supabase_chat_repository.dart';
import 'package:pet_companion/services/community/data/supabase_feed_repository.dart';

import '../platform/fake_supabase.dart';

/// Posts, comments and messages whose answer was lost, and the small copy
/// of a post's photo.
void main() {
  const author = AppUser(
    id: FakeSupabase.userId,
    email: 'ana@example.test',
    displayName: 'Ana',
  );
  late FakeSupabase server;

  setUp(() async {
    server = FakeSupabase();
    await server.signIn();
  });

  PickedPhoto photo() {
    final picture = img.Image(width: 1280, height: 960);
    for (final p in picture) {
      p.setRgb(p.x % 256, p.y % 256, (p.x * p.y) % 256);
    }
    return PickedPhoto(bytes: img.encodeJpg(picture), name: 'walk.jpg');
  }

  test('a post carries a small copy of its photo', () async {
    await SupabaseFeedRepository(server.client)
        .createPost(author: author, text: 'Hi', photo: photo());
    final row = server.rows('community_posts').single;
    final full = server.files[row['photo_path']]!;
    final small = server.files[row['thumb_path']]!;
    expect(small.length, lessThan(full.length));
    expect(server.reserved, isEmpty);
  });

  test('a post sent again after a lost answer is one post', () async {
    final feed = SupabaseFeedRepository(server.client);
    final picture = photo();
    server
      ..loseAnswers = 1
      ..offlineAfterLoss = true;
    await expectLater(
      feed.createPost(author: author, text: 'Hi', photo: picture),
      throwsA(isA<CommunityException>()),
    );
    server.online();
    await feed.createPost(author: author, text: 'Hi', photo: picture);
    final row = server.rows('community_posts').single;
    expect(server.files, contains(row['photo_path']));
    expect(server.files, contains(row['thumb_path']));
  });

  test('a comment and a message are sent once', () async {
    server.loseAnswers = 1;
    await SupabaseFeedRepository(server.client)
        .addComment(author: author, postId: 'p', text: 'Nice');
    expect(server.rows('community_comments'), hasLength(1));

    final chat = SupabaseChatRepository(server.client);
    server
      ..loseAnswers = 1
      ..offlineAfterLoss = true;
    await expectLater(
      chat.sendMessage(author: author, channelId: 'general', text: 'Hello'),
      throwsA(isA<CommunityException>()),
    );
    server.online();
    await chat.sendMessage(author: author, channelId: 'general', text: 'Hello');
    expect(server.rows('chat_messages'), hasLength(1));
  });
}
