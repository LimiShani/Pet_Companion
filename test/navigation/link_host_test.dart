import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/config/app_config.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pet_companion/features/community/data/community_providers.dart';
import 'package:pet_companion/features/community/data/fake_chat_repository.dart';
import 'package:pet_companion/features/community/data/fake_feed_repository.dart';
import 'package:pet_companion/features/auth/login_screen.dart';
import 'package:pet_companion/features/household/join_screen.dart';
import 'package:pet_companion/features/meetups/meetups.dart';
import 'package:pet_companion/platform/petloop_links.dart';
import 'package:pet_companion/platform/share_targets.dart';
import 'package:pet_companion/widgets/coral_header.dart';
import 'package:pet_companion/widgets/share_sheet.dart';

import '../helpers.dart';
import '../meetups/meetups_test_helpers.dart';

const _host = 'petloop.example';

/// Links the test hands the app, as the phone would.
class _FakeLinks implements IncomingLinks {
  final controller = StreamController<Uri>();

  @override
  Stream<Uri> get links => controller.stream;

  void open(String link) => controller.add(Uri.parse(link));
}

Finder _header(String title) =>
    find.descendant(of: find.byType(CoralHeader), matching: find.text(title));

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('the links', () {
    test('each page has a short link on the host', () {
      expect(
        petLoopLink(_host, LinkKind.post, 'p4').toString(),
        'https://petloop.example/p/p4',
      );
      expect(
        petLoopLink(_host, LinkKind.guide, 'first-week').toString(),
        'https://petloop.example/g/first-week',
      );
      expect(
        petLoopLink(_host, LinkKind.meetup, 'demo-meetup-priya').toString(),
        'https://petloop.example/m/demo-meetup-priya',
      );
      expect(
        petLoopLink(_host, LinkKind.join, 'KELY7Q4M').toString(),
        'https://petloop.example/join/KELY7Q4M',
      );
    });

    test('no host or an id a link cannot carry gives no link', () {
      expect(petLoopLink('', LinkKind.post, 'p4'), isNull);
      expect(petLoopLink(_host, LinkKind.post, '../admin'), isNull);
      expect(petLoopLink(_host, LinkKind.post, ''), isNull);
      expect(petLoopLink(_host, LinkKind.post, 'a' * 65), isNull);
    });

    test('a link reads back as the page it names', () {
      for (final kind in LinkKind.values) {
        final uri = petLoopLink(_host, kind, 'abc-123')!;
        expect(
          parsePetLoopLink(uri, host: _host),
          PetLoopLink(kind, 'abc-123'),
        );
      }
      PetLoopLink? read(String link) =>
          parsePetLoopLink(Uri.parse(link), host: _host);
      expect(
        read('https://PetLoop.Example/p/p4/'),
        const PetLoopLink(LinkKind.post, 'p4'),
      );
      expect(
        read('https://petloop.example/m/x1?utm_source=whatsapp#top'),
        const PetLoopLink(LinkKind.meetup, 'x1'),
        reason: 'tracking added by a messaging app is ignored',
      );
      expect(const PetLoopLink(LinkKind.join, 'KELY7Q4M').values, {
        'code': 'KELY7Q4M',
      });
      expect(const PetLoopLink(LinkKind.guide, 'g1').values, {'guideId': 'g1'});
    });

    test('anything else is not a PetLoop link', () {
      for (final link in [
        'http://petloop.example/p/p4',
        'https://evil.example/p/p4',
        'https://www.petloop.example/p/p4',
        'https://petloop.example.evil.example/p/p4',
        'https://petloop.example:8443/p/p4',
        'https://petloop.example/p',
        'https://petloop.example/p/p4/edit',
        'https://petloop.example/x/p4',
        'https://petloop.example/p/p%2F4',
        'https://petloop.example/',
        'petloop://auth/reset-password?code=1',
      ]) {
        expect(
          parsePetLoopLink(Uri.parse(link), host: _host),
          isNull,
          reason: link,
        );
      }
      expect(
        parsePetLoopLink(Uri.parse('https://petloop.example/p/p4'), host: ''),
        isNull,
        reason: 'no host set, no link opens anything',
      );
    });

    test('the build setting takes a bare host name only', () {
      expect(AppConfig.isLinkHost('petloop.co.il'), isTrue);
      expect(AppConfig.isLinkHost('links.petloop.app'), isTrue);
      expect(AppConfig.isLinkHost('https://petloop.co.il'), isFalse);
      expect(AppConfig.isLinkHost('petloop.co.il/'), isFalse);
      expect(AppConfig.isLinkHost('petloop'), isFalse);
      expect(AppConfig.isLinkHost('PetLoop.com'), isFalse);
      expect(AppConfig.isLinkHost('-petloop.com'), isFalse);
    });
  });

  group('in the app', () {
    late _FakeLinks links;

    setUp(() => links = _FakeLinks());
    // Not awaited: a stream nobody listened to never finishes closing.
    tearDown(() {
      links.controller.close();
    });

    List<dynamic> overrides() => [
      incomingLinksProvider.overrideWithValue(links),
      linkHostProvider.overrideWithValue(_host),
      feedRepositoryProvider.overrideWithValue(
        FakeFeedRepository(latency: Duration.zero),
      ),
      chatRepositoryProvider.overrideWithValue(
        FakeChatRepository(latency: Duration.zero),
      ),
    ];

    testWidgets('a link opened before signing in opens its post afterwards', (
      tester,
    ) async {
      await pumpApp(tester, overrides: [...overrides()]);
      links.open('https://petloop.example/p/p4');
      await _settle(tester);
      expect(find.byType(LoginScreen), findsOneWidget, reason: 'it waits for sign-in');

      await signInAsDemo(tester);
      await _settle(tester);
      expect(_header('Post'), findsOneWidget);
      expect(find.textContaining('Kelly is thirteen'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('an invitation link opens the join page with its code', (
      tester,
    ) async {
      await pumpApp(tester, overrides: [...overrides()]);
      await signInAsDemo(tester);
      await _settle(tester);
      links.open('https://petloop.example/join/KELY7Q4M');
      await _settle(tester);
      final join = tester.widget<JoinHouseholdScreen>(
        find.byType(JoinHouseholdScreen),
      );
      expect(join.code, 'KELY7Q4M');
    });

    testWidgets(
      'a link to another site, or not to a page, leaves Home as it is',
      (tester) async {
        await pumpApp(tester, overrides: [...overrides()]);
        await signInAsDemo(tester);
        await _settle(tester);
        links
          ..open('https://evil.example/p/p4')
          ..open('https://petloop.example/p/p4/edit')
          ..open('https://petloop.example/about');
        await _settle(tester);
        expect(_header('Post'), findsNothing);
        expect(find.byType(JoinHouseholdScreen), findsNothing);
      },
    );

    testWidgets('a meetup link opens the ad', (tester) async {
      final kit = MeetupsKit(linkHost: _host);
      await pumpApp(
        tester,
        settings: kit.settings,
        overrides: [
          ...kit.overrides,
          incomingLinksProvider.overrideWithValue(links),
        ],
      );
      await signInAsDemo(tester);
      await _settle(tester);
      links.open('https://petloop.example/m/demo-meetup-priya');
      await _settle(tester);
      final page = tester.widget<MeetupScreen>(find.byType(MeetupScreen));
      expect(page.meetupId, 'demo-meetup-priya');
    });

    testWidgets('a shared meetup carries the link that opens it', (
      tester,
    ) async {
      final kit = await openPartners(
        tester,
        kit: MeetupsKit(linkHost: _host),
        size: const Size(390, 3200),
      );
      await tapOn(tester, find.byKey(MeetupCard.menuKey('demo-meetup-priya')));
      await tester.tap(find.byKey(MeetupCard.shareItemKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ShareTargetsRow.targetKey(ShareTarget.whatsApp)),
      );
      await tester.pumpAndSettle();
      final content = kit.share.shares.single.content;
      expect(
        content.link,
        Uri.parse('https://petloop.example/m/demo-meetup-priya'),
      );
      expect(
        content.message.split('\n').last,
        'https://petloop.example/m/demo-meetup-priya',
      );
    });
  });
}
