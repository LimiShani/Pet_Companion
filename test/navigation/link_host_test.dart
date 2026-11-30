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
import 'package:pet_companion/platform/wegotpets_links.dart';
import 'package:pet_companion/platform/share_targets.dart';
import 'package:pet_companion/widgets/coral_header.dart';
import 'package:pet_companion/widgets/share_sheet.dart';

import '../helpers.dart';
import '../meetups/meetups_test_helpers.dart';

const _host = 'wegotpets.example';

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
        weGotPetsLink(_host, LinkKind.post, 'p4').toString(),
        'https://wegotpets.example/p/p4',
      );
      expect(
        weGotPetsLink(_host, LinkKind.guide, 'first-week').toString(),
        'https://wegotpets.example/g/first-week',
      );
      expect(
        weGotPetsLink(_host, LinkKind.meetup, 'demo-meetup-priya').toString(),
        'https://wegotpets.example/m/demo-meetup-priya',
      );
      expect(
        weGotPetsLink(_host, LinkKind.join, 'KELY7Q4M').toString(),
        'https://wegotpets.example/join/KELY7Q4M',
      );
    });

    test('no host or an id a link cannot carry gives no link', () {
      expect(weGotPetsLink('', LinkKind.post, 'p4'), isNull);
      expect(weGotPetsLink(_host, LinkKind.post, '../admin'), isNull);
      expect(weGotPetsLink(_host, LinkKind.post, ''), isNull);
      expect(weGotPetsLink(_host, LinkKind.post, 'a' * 65), isNull);
    });

    test('a link reads back as the page it names', () {
      for (final kind in LinkKind.values) {
        final uri = weGotPetsLink(_host, kind, 'abc-123')!;
        expect(
          parseWeGotPetsLink(uri, host: _host),
          WeGotPetsLink(kind, 'abc-123'),
        );
      }
      WeGotPetsLink? read(String link) =>
          parseWeGotPetsLink(Uri.parse(link), host: _host);
      expect(
        read('https://WeGotPets.Example/p/p4/'),
        const WeGotPetsLink(LinkKind.post, 'p4'),
      );
      expect(
        read('https://wegotpets.example/m/x1?utm_source=whatsapp#top'),
        const WeGotPetsLink(LinkKind.meetup, 'x1'),
        reason: 'tracking added by a messaging app is ignored',
      );
      expect(const WeGotPetsLink(LinkKind.join, 'KELY7Q4M').values, {
        'code': 'KELY7Q4M',
      });
      expect(const WeGotPetsLink(LinkKind.guide, 'g1').values, {'guideId': 'g1'});
    });

    test('anything else is not a WeGotPets link', () {
      for (final link in [
        'http://wegotpets.example/p/p4',
        'https://evil.example/p/p4',
        'https://www.wegotpets.example/p/p4',
        'https://wegotpets.example.evil.example/p/p4',
        'https://wegotpets.example:8443/p/p4',
        'https://wegotpets.example/p',
        'https://wegotpets.example/p/p4/edit',
        'https://wegotpets.example/x/p4',
        'https://wegotpets.example/p/p%2F4',
        'https://wegotpets.example/',
        'petloop://auth/reset-password?code=1',
      ]) {
        expect(
          parseWeGotPetsLink(Uri.parse(link), host: _host),
          isNull,
          reason: link,
        );
      }
      expect(
        parseWeGotPetsLink(Uri.parse('https://wegotpets.example/p/p4'), host: ''),
        isNull,
        reason: 'no host set, no link opens anything',
      );
    });

    test('the build setting takes a bare host name only', () {
      expect(AppConfig.isLinkHost('wegotpets.co.il'), isTrue);
      expect(AppConfig.isLinkHost('links.wegotpets.app'), isTrue);
      expect(AppConfig.isLinkHost('https://wegotpets.co.il'), isFalse);
      expect(AppConfig.isLinkHost('wegotpets.co.il/'), isFalse);
      expect(AppConfig.isLinkHost('wegotpets'), isFalse);
      expect(AppConfig.isLinkHost('WeGotPets.com'), isFalse);
      expect(AppConfig.isLinkHost('-wegotpets.com'), isFalse);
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
      links.open('https://wegotpets.example/p/p4');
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
      links.open('https://wegotpets.example/join/KELY7Q4M');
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
          ..open('https://wegotpets.example/p/p4/edit')
          ..open('https://wegotpets.example/about');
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
      links.open('https://wegotpets.example/m/demo-meetup-priya');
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
        Uri.parse('https://wegotpets.example/m/demo-meetup-priya'),
      );
      expect(
        content.message.split('\n').last,
        'https://wegotpets.example/m/demo-meetup-priya',
      );
    });
  });
}
