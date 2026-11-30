import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pet_companion/access/access_provider.dart';
import 'package:pet_companion/app.dart';
import 'package:pet_companion/auth/app_user.dart';
import 'package:pet_companion/auth/auth_controller.dart';
import 'package:pet_companion/auth/fake_auth_repository.dart';
import 'package:pet_companion/features/community/community_routes.dart';
import 'package:pet_companion/features/community/data/chat_repository.dart';
import 'package:pet_companion/features/community/data/community_language.dart';
import 'package:pet_companion/features/community/data/community_models.dart';
import 'package:pet_companion/features/community/data/community_providers.dart';
import 'package:pet_companion/features/community/data/fake_chat_repository.dart';
import 'package:pet_companion/features/community/data/fake_feed_repository.dart';
import 'package:pet_companion/features/community/data/guides_repository.dart';
import 'package:pet_companion/features/community/data/photo_picker.dart';
import 'package:pet_companion/services/community/data/safety_repository.dart';
import 'package:pet_companion/services/community/data/members_repository.dart';
import 'package:pet_companion/platform/contact_launcher.dart';
import 'package:pet_companion/platform/wegotpets_links.dart';
import 'package:pet_companion/services/community/data/contact_swap_repository.dart';
import 'package:pet_companion/platform/share_targets.dart';
import 'package:pet_companion/features/community/guides/guide_reader_screen.dart';
import 'package:pet_companion/features/community/widgets/scope_menu_chip.dart';
import 'package:pet_companion/features/settings/you_screen.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/models/pet.dart';
import 'package:pet_companion/state/pets_provider.dart';
import 'package:pet_companion/theme/app_theme.dart';
import 'package:pet_companion/widgets/app_bottom_nav.dart';
import 'package:pet_companion/widgets/coral_header.dart';
import 'package:pet_companion/widgets/header_search.dart';

import '../helpers.dart';

/// The Community's words in each language, as the strings files have them.
final en = lookupCommunityL10n(englishLocale);
final he = lookupCommunityL10n(hebrewLocale);
final appEn = lookupAppL10n(englishLocale);
final appHe = lookupAppL10n(hebrewLocale);

/// The English words the older tests name as constants.
final guideDisclaimer = en.guideDisclaimer;
final adviceNoticeText = en.adviceNotice;
final contactProfessionalLabel = en.contactProfessional;

/// A text as it reads: without the invisible direction marks.
String plain(String text) => stripBidiMarks(text);

/// A `Text` that reads [text], whatever direction marks it carries.
Finder reads(String text) => find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') == plain(text),
      description: 'a text reading "$text"',
    );

/// The direction of the part of the screen [finder] is in.
TextDirection screenDirection(WidgetTester tester, Finder finder) => Directionality.of(tester.element(finder));

/// The seeded demo account the tests sign in with.
const demoUser = AppUser(id: 'demo', email: FakeAuthRepository.demoEmail, displayName: 'Alex');

/// The fixed "now" of the community tests.
final testNow = DateTime(2026, 5, 14, 9, 41);
DateTime testClock() => testNow;

/// A cat for the tests that need one: the sample data has two dogs.
const mitzi = Pet(id: 'mitzi', name: 'Mitzi', species: PetSpecies.cat);
const kelly = Pet(id: 'kelly', name: 'Kelly');

/// A cat owner's pets: the cat first, so it is the selected pet.
const catFirst = [mitzi, kelly];

/// A valid 1x1 PNG, so `Image.memory` has something real to decode.
final onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// Stands in for the platform photo picker.
class FakePhotoPicker implements PhotoPicker {
  final requests = <PhotoSource>[];

  @override
  Future<PickedPhoto?> pick(PhotoSource source) async {
    requests.add(source);
    return PickedPhoto(bytes: onePixelPng, name: 'kelly.png', mimeType: 'image/png');
  }
}

/// Replaces the owner's pets for a test.
class FixedPets extends PetsNotifier {
  FixedPets(this._pets);

  final List<Pet> _pets;

  @override
  List<Pet> build() => _pets;
}

/// The fakes behind a pumped Community tab.
class CommunityHarness {
  CommunityHarness({
    FakeFeedRepository? feed,
    FakeChatRepository? chat,
    this.pets,
    this.guides,
    this.language,
    this.appLanguage,
    this.chatBackend,
    this.access,
    this.rulesAccepted = true,
    this.moderator = false,
    this.linkHost = '',
    FakeCommunitySafetyRepository? safety,
  })  : feed = feed ?? FakeFeedRepository(latency: Duration.zero, now: testClock),
        // The demo's private chats only where a test asks for them.
        chat = chat ?? FakeChatRepository(latency: Duration.zero, now: testClock, seededPrivate: false),
        safety = safety ?? FakeCommunitySafetyRepository(latency: Duration.zero, now: testClock);

  final FakeFeedRepository feed;
  final FakeChatRepository chat;
  final FakeCommunitySafetyRepository safety;

  /// Profiles and activity, read from [feed] and [chat].
  late final members = FakeCommunityMembersRepository(
    latency: Duration.zero,
    now: testClock,
    feed: feed,
    chat: chat,
  );

  /// Every text handed to the share sheet.
  final shared = <String>[];

  /// The host of WeGotPets' shared links: none unless a test gives one.
  final String linkHost;

  /// "Continue on WhatsApp" in the demo's chat with Maya ([FakeChatRepository.mayaChatId]).
  final contactSwaps = FakeContactSwapRepository(
    latency: Duration.zero,
    viewerId: () => demoUser.id,
    peopleOf: (channelId) => channelId == FakeChatRepository.mayaChatId ? const ['demo', 'u-maya'] : const [],
  );

  /// What WhatsApp, the dialler or maps would have been asked to open.
  final contacts = RecordingContactLauncher();

  /// Whether the demo account already agreed to the community rules (most
  /// tests are not about them).
  final bool rulesAccepted;

  /// Gives the demo account the moderator capability.
  final bool moderator;
  final picker = FakePhotoPicker();

  /// Replaces the sample pets (two dogs); the first one is selected.
  final List<Pet>? pets;

  /// Replaces the bundled guides (to test a reviewed or translated guide).
  final GuidesRepository? guides;

  /// Pins the language the guides are asked for in, whatever the app's
  /// language is. Left out, the guides follow the app's language, as they
  /// do in the app.
  final ContentLanguage? language;

  /// A chat backend of the test's own, used instead of [chat].
  final ChatRepository? chatBackend;

  /// The demo account's permissions, when a test restricts them.
  final FakeAccessRepository? access;

  /// The language the app starts in: English when left out.
  final AppLanguage? appLanguage;

  /// The saved choices of this app run (the language switch writes here).
  late final settings = MemorySettingsStore({
    languageSettingKey: ?appLanguage?.code,
    if (rulesAccepted) 'community.rules.${demoUser.id}': '1',
  });

  /// Every source link the reader asked the phone to open.
  final openedSources = <Uri>[];

  List<Override> get _overrides => [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(latency: Duration.zero)),
        communityClockProvider.overrideWithValue(testClock),
        feedRepositoryProvider.overrideWithValue(feed),
        chatRepositoryProvider.overrideWithValue(chatBackend ?? chat),
        communitySafetyRepositoryProvider.overrideWithValue(safety),
        communityMembersRepositoryProvider.overrideWithValue(members),
        shareLauncherProvider.overrideWithValue(RecordingShareLauncher(onShare: shared.add)),
        linkHostProvider.overrideWithValue(linkHost),
        contactSwapRepositoryProvider.overrideWithValue(contactSwaps),
        contactLauncherProvider.overrideWithValue(contacts),
        photoPickerProvider.overrideWithValue(picker),
        settingsStoreProvider.overrideWithValue(settings),
        if (language != null) communityLanguageProvider.overrideWithValue(language!),
        guideSourceOpenerProvider.overrideWithValue((uri) async {
          openedSources.add(uri);
          return true;
        }),
        if (guides != null) guidesRepositoryProvider.overrideWithValue(guides!),
        if (pets != null) petsProvider.overrideWith(() => FixedPets(pets!)),
        if (access != null)
          accessRepositoryProvider.overrideWithValue(access!)
        else if (moderator)
          accessRepositoryProvider.overrideWithValue(
            FakeAccessRepository()..users[demoUser.id] = {'community.moderate': AccessRule.allow},
          ),
      ];
}

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Pumps the whole app at phone size ([size]) on zero-latency fakes, signs
/// in with the demo account (Alex, id `demo`) and opens the Community tab.
/// The app runs in the harness's language: English unless it says Hebrew.
Future<CommunityHarness> pumpCommunity(
  WidgetTester tester, {
  CommunityHarness? harness,
  Size size = const Size(390, 844),
}) async {
  final h = harness ?? CommunityHarness();
  // Signed in at the usual size; the screen under test then takes [size].
  _setScreen(tester, const Size(390, 844));

  await tester.pumpWidget(
    ProviderScope(
      overrides: h._overrides,
      child: const WeGotPetsApp(),
    ),
  );
  await tester.pumpAndSettle();
  await signInAsDemo(tester);

  final tab = h.appLanguage == AppLanguage.hebrew ? appHe.navCommunity : appEn.navCommunity;
  await tester.tap(find.descendant(of: find.byType(AppBottomNav), matching: find.text(tab)));
  await tester.pumpAndSettle();
  if (size != const Size(390, 844)) {
    tester.view.physicalSize = size * 3;
    await tester.pumpAndSettle();
  }
  return h;
}

/// Pumps the Community tab alone (its own routes, the app's theme, no
/// bottom bar), signed in as the demo account, in [direction] and at
/// [size]. For what the whole app cannot be asked to do yet: a
/// right-to-left layout.
Future<CommunityHarness> pumpCommunityHost(
  WidgetTester tester, {
  CommunityHarness? harness,
  TextDirection direction = TextDirection.ltr,
  Size size = const Size(390, 844),
}) async {
  final h = harness ?? CommunityHarness();
  _setScreen(tester, size);

  final router = GoRouter(initialLocation: CommunityRoutes.root, routes: communityRoutes);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: h._overrides,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
        builder: (context, child) => Directionality(textDirection: direction, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // Not awaited: the fake's delay only elapses while the tester pumps.
  unawaited(
    hostContainer(tester)
        .read(authControllerProvider.notifier)
        .signIn(email: FakeAuthRepository.demoEmail, password: FakeAuthRepository.demoPassword),
  );
  await tester.pumpAndSettle();
  return h;
}

/// The provider container of the widget tree under test.
ProviderContainer hostContainer(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Navigator).first), listen: false);

/// Switches the section with the header's segmented control.
Future<void> openSection(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// The animal menu chip ("Dogs ▾") of the section on screen.
Finder get scopeMenu => find.byKey(ScopeMenuChip.chipKey).hitTestable();

/// Chooses Dogs, Cats or Everything in the section on screen: opens the
/// animal menu chip, then picks the item.
Future<void> chooseScope(WidgetTester tester, String name) async {
  final chip = find.byKey(ScopeMenuChip.chipKey);
  if (chip.evaluate().isEmpty) await scrollTo(tester, chip);
  // The chip scrolls sideways with its row of chips.
  await tester.ensureVisible(chip.first);
  await tester.pumpAndSettle();
  await tester.tap(chip.first);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('scope-$name')).last);
  await tester.pumpAndSettle();
}

/// Opens Community safety the way a member does: from the You page (the
/// avatar in the header). The Community header has no shield of its own.
Future<void> openSafety(WidgetTester tester) async {
  await tester.tap(find.byType(HeaderAvatar).hitTestable().first);
  await tester.pumpAndSettle();
  await scrollOnTop(tester, find.byKey(YouScreen.safetyKey));
  await tester.tap(find.byKey(YouScreen.safetyKey));
  await tester.pumpAndSettle();
}

/// Opens the search in the tab's header (the magnifier).
Future<void> openSearch(WidgetTester tester) async {
  await tester.tap(find.byKey(HeaderSearchButton.buttonKey));
  await tester.pumpAndSettle();
}

/// Searches the section on screen for [words] from the header: opens the
/// field if it is closed, types, and sends (the feed searches when the
/// words are sent; the guides as they are typed).
Future<void> searchFor(WidgetTester tester, String words) async {
  if (find.byKey(HeaderSearchField.fieldKey).evaluate().isEmpty) {
    await openSearch(tester);
  }
  await tester.enterText(find.byKey(HeaderSearchField.fieldKey), words);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

/// Closes the header's search: the words are cleared and the sections
/// switch is back.
Future<void> closeSearch(WidgetTester tester) async {
  await tester.tap(find.byKey(HeaderSearchField.closeKey));
  await tester.pumpAndSettle();
}

/// Scrolls [finder] into view, then taps it.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The screen's main list: the first list that scrolls down (not the
/// header's search field, nor a sideways row of chips).
Finder get mainList => find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      description: 'the main list',
    ).first;

/// Scrolls the screen's main list until [finder] is in view. (The sections
/// also hold a horizontal row of chips, so the list has to be named.)
///
/// A target that is not built may be above the view as well as below it
/// (rooms are ordered by their latest message), so the list starts again
/// from the top before looking downwards.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  final scrollable = mainList;
  if (finder.evaluate().isEmpty) {
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(position.minScrollExtent);
    await tester.pumpAndSettle();
  }
  await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
  await tester.pumpAndSettle();
}

/// Scrolls the list of the page on top (a pushed composer or post, not
/// the tab below it) until [finder] is in view.
Future<void> scrollOnTop(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 150, scrollable: find.byType(Scrollable).hitTestable().first);
  await tester.pumpAndSettle();
}

/// Goes back with the header's arrow, in whichever language is on screen.
Future<void> goBack(WidgetTester tester) async {
  final english = find.byTooltip(appEn.commonBack).hitTestable();
  await tester.tap(english.evaluate().isNotEmpty ? english : find.byTooltip(appHe.commonBack).hitTestable());
  await tester.pumpAndSettle();
}

/// Switches the app's language from inside the running app, as the
/// language switch in the menu does.
Future<void> switchLanguage(WidgetTester tester, AppLanguage language) async {
  // Not awaited: the store's write only completes while the tester pumps.
  unawaited(hostContainer(tester).read(appLanguageProvider.notifier).choose(language));
  await tester.pumpAndSettle();
}

/// Lets Health's sample data finish loading (its in-memory store answers
/// after a short delay), then lets every animation finish. Needed after
/// opening the emergency sheet.
Future<void> settleHealth(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

/// Closes the bottom sheet on top.
Future<void> closeSheet(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(BottomSheet).last)).pop();
  await tester.pumpAndSettle();
}

/// The feed as the demo account would fetch it now. The fake answers on a
/// timer, which only runs outside the test's fake clock.
Future<List<Post>> storedPosts(WidgetTester tester, CommunityHarness h) async {
  final posts = await tester.runAsync(() => h.feed.fetchPosts(viewer: demoUser));
  return posts!;
}
