import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/platform/share_targets.dart';
import 'package:pet_companion/theme/app_theme.dart';
import 'package:pet_companion/widgets/share_sheet.dart';

const _post = ShareContent(
  'Maya on WeGotPets: The shaded bench by the pond is free again.',
);
final _deal = ShareContent(
  'Salmon kibble, ₪179 at Happy Paws Market. Found on WeGotPets.',
  link: Uri.parse('https://example.com/deals/salmon-kibble-12kg'),
);

/// A screen with one button that opens the share sheet for [content].
Future<RecordingShareLauncher> _openSheet(
  WidgetTester tester,
  ShareContent content, {
  Set<ShareTarget> apps = const {},
  MemorySettingsStore? settings,
  Locale locale = englishLocale,
}) async {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final launcher = RecordingShareLauncher(apps: apps);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        shareLauncherProvider.overrideWithValue(launcher),
        settingsStoreProvider.overrideWithValue(
          settings ?? MemorySettingsStore(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: locale,
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showShareSheet(context, content),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return launcher;
}

/// The tiles' keys in reading order: row by row, start to end. (The test
/// font is wide, so the tiles may wrap.)
List<String> _tiles(WidgetTester tester) {
  final keys = [
    for (final target in ShareTarget.values) ShareTargetsRow.targetKey(target),
    ShareTargetsRow.copyKey,
    ShareTargetsRow.moreKey,
  ].where((key) => find.byKey(key).evaluate().isNotEmpty).toList();
  final rtl =
      Directionality.of(tester.element(find.byKey(ShareTargetsRow.moreKey))) ==
      TextDirection.rtl;
  int order(Key a, Key b) {
    final pa = tester.getTopLeft(find.byKey(a));
    final pb = tester.getTopLeft(find.byKey(b));
    if ((pa.dy - pb.dy).abs() > 1) return pa.dy.compareTo(pb.dy);
    return rtl ? pb.dx.compareTo(pa.dx) : pa.dx.compareTo(pb.dx);
  }

  keys.sort(order);
  return [for (final key in keys) (key as ValueKey<String>).value];
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets(
    'shows what goes out; a phone without the apps gets Copy and More',
    (tester) async {
      await _openSheet(tester, _post);
      expect(find.text('Share with friends'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ShareSheet.previewKey),
          matching: find.text(_post.message),
        ),
        findsOneWidget,
      );
      expect(_tiles(tester), ['share-copy', 'share-more']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('offers the installed apps by name, then Copy and More', (
    tester,
  ) async {
    await _openSheet(tester, _post, apps: ShareTarget.values.toSet());
    expect(_tiles(tester), [
      'share-whatsApp',
      'share-telegram',
      'share-messenger',
      'share-copy',
      'share-more',
    ]);
    for (final name in ['WhatsApp', 'Telegram', 'Messenger', 'Copy', 'More']) {
      expect(find.text(name), findsOneWidget);
    }
    // Every tile is a comfortable tap target.
    for (final key in ['share-whatsApp', 'share-copy', 'share-more']) {
      final size = tester.getSize(find.byKey(ValueKey(key)));
      expect(size.width, greaterThanOrEqualTo(44), reason: key);
      expect(size.height, greaterThanOrEqualTo(44), reason: key);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the chosen app gets the message, the sheet closes, and it comes first next time',
    (tester) async {
      final settings = MemorySettingsStore();
      var launcher = await _openSheet(
        tester,
        _post,
        apps: ShareTarget.values.toSet(),
        settings: settings,
      );
      await tester.tap(
        find.byKey(ShareTargetsRow.targetKey(ShareTarget.telegram)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Share with friends'), findsNothing);
      expect(launcher.shares.single.target, ShareTarget.telegram);
      expect(launcher.messages.single, _post.message);
      expect(settings.read(lastShareTargetKey), 'telegram');

      launcher = await _openSheet(
        tester,
        _post,
        apps: ShareTarget.values.toSet(),
        settings: settings,
      );
      expect(_tiles(tester).first, 'share-telegram');
      await tester.tap(
        find.byKey(ShareTargetsRow.targetKey(ShareTarget.whatsApp)),
      );
      await tester.pumpAndSettle();
      expect(launcher.shares.single.target, ShareTarget.whatsApp);
    },
  );

  testWidgets(
    'Messenger takes a link; without one the phone\'s sheet carries the words',
    (tester) async {
      var launcher = await _openSheet(
        tester,
        _deal,
        apps: {ShareTarget.messenger},
      );
      await tester.tap(
        find.byKey(ShareTargetsRow.targetKey(ShareTarget.messenger)),
      );
      await tester.pumpAndSettle();
      expect(launcher.shares.single.target, ShareTarget.messenger);

      launcher = await _openSheet(tester, _post, apps: {ShareTarget.messenger});
      await tester.tap(
        find.byKey(ShareTargetsRow.targetKey(ShareTarget.messenger)),
      );
      await tester.pumpAndSettle();
      expect(
        launcher.shares.single.target,
        isNull,
        reason: 'fell back to the phone sheet',
      );
      expect(launcher.messages.single, _post.message);
    },
  );

  testWidgets('an app that does not open falls back to the phone\'s sheet', (
    tester,
  ) async {
    final launcher = await _openSheet(
      tester,
      _post,
      apps: {ShareTarget.whatsApp},
    );
    launcher.opens = false;
    await tester.tap(
      find.byKey(ShareTargetsRow.targetKey(ShareTarget.whatsApp)),
    );
    await tester.pumpAndSettle();
    expect(launcher.shares.single.target, isNull);
  });

  testWidgets('Copy puts the whole message on the clipboard and says so', (
    tester,
  ) async {
    final launcher = await _openSheet(tester, _deal);
    await tester.tap(find.byKey(ShareTargetsRow.copyKey));
    await tester.pumpAndSettle();
    expect(launcher.copied.single, _deal.message);
    expect(find.text('Copied. Paste it anywhere.'), findsOneWidget);
    expect(launcher.shares, isEmpty);
  });

  testWidgets('More opens the phone\'s own sheet', (tester) async {
    final launcher = await _openSheet(
      tester,
      _post,
      apps: {ShareTarget.whatsApp},
    );
    await tester.tap(find.byKey(ShareTargetsRow.moreKey));
    await tester.pumpAndSettle();
    expect(launcher.shares.single.target, isNull);
    expect(find.text('Share with friends'), findsNothing);
  });

  testWidgets('in Hebrew, right to left, without overflow', (tester) async {
    await _openSheet(
      tester,
      _post,
      apps: ShareTarget.values.toSet(),
      locale: hebrewLocale,
    );
    expect(find.text('שיתוף עם חברים'), findsOneWidget);
    expect(find.text('העתקה'), findsOneWidget);
    expect(find.text('עוד'), findsOneWidget);
    // The first tile sits at the right edge of its row.
    expect(_tiles(tester), [
      'share-whatsApp',
      'share-telegram',
      'share-messenger',
      'share-copy',
      'share-more',
    ]);
    final first = tester
        .getTopRight(
          find.byKey(ShareTargetsRow.targetKey(ShareTarget.whatsApp)),
        )
        .dx;
    final second = tester
        .getTopRight(
          find.byKey(ShareTargetsRow.targetKey(ShareTarget.telegram)),
        )
        .dx;
    expect(first, greaterThan(second));
    expect(tester.takeException(), isNull);
  });

  group('links each app opens', () {
    test('WhatsApp and Telegram get the words and the link', () {
      expect(
        shareUri(ShareTarget.whatsApp, _post).toString(),
        'whatsapp://send?text=${Uri.encodeComponent(_post.message)}',
      );
      expect(
        shareUri(ShareTarget.telegram, _post).toString(),
        'tg://msg?text=${Uri.encodeComponent(_post.message)}',
      );
      final telegram = shareUri(ShareTarget.telegram, _deal)!;
      expect(telegram.scheme, 'tg');
      expect(telegram.host, 'msg_url');
      expect(
        telegram.queryParameters['url'],
        'https://example.com/deals/salmon-kibble-12kg',
      );
      expect(telegram.queryParameters['text'], _deal.text);
    });

    test('Messenger only with a link', () {
      expect(shareUri(ShareTarget.messenger, _post), isNull);
      final messenger = shareUri(ShareTarget.messenger, _deal)!;
      expect(
        messenger.queryParameters['link'],
        'https://example.com/deals/salmon-kibble-12kg',
      );
    });

    test('the link goes on its own line', () {
      expect(
        _deal.message,
        '${_deal.text}\nhttps://example.com/deals/salmon-kibble-12kg',
      );
      expect(_post.message, _post.text);
    });
  });
}
