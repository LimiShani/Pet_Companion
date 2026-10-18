import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/features/community/data/community_providers.dart';
import 'package:pet_companion/features/community/data/fake_chat_repository.dart';
import 'package:pet_companion/features/community/data/fake_feed_repository.dart';
import 'package:pet_companion/features/settings/settings_pages.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/navigation/app_router.dart';
import 'package:pet_companion/notifications/notifications.dart';
import 'package:pet_companion/services/community/data/push_preferences_repository.dart';
import 'package:pet_companion/theme/app_fonts.dart';

import '../helpers.dart';
import 'push_test.dart' show FakePushDevices, FakePushMessaging;

// Settings > Notifications with the community switches (the Lost mode one
// included) on a real 320 px phone, with the app's own fonts.

Future<void> _loadAppFonts() async {
  Future<ByteData> read(String file) async =>
      ByteData.sublistView(File('assets/fonts/$file').readAsBytesSync());
  final nunito = FontLoader(AppFonts.latin);
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    nunito.addFont(read('Nunito-$weight.ttf'));
  }
  final fredoka = FontLoader(AppFonts.hebrew);
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    fredoka.addFont(read('Fredoka-$weight.ttf'));
  }
  await nunito.load();
  await fredoka.load();
}

const _phone = Size(320, 640);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _loadAppFonts();
  });

  for (final language in [AppLanguage.hebrew, AppLanguage.english]) {
    testWidgets('the community push switches fit at 320 px (${language.name})', (tester) async {
      await pumpApp(
        tester,
        language: language,
        now: DateTime(2025, 6, 10, 9),
        overrides: [
          pushMessagingProvider.overrideWithValue(FakePushMessaging()),
          pushDeviceRepositoryProvider.overrideWithValue(FakePushDevices()),
          pushPreferencesRepositoryProvider.overrideWithValue(FakePushPreferencesRepository()),
          feedRepositoryProvider.overrideWithValue(FakeFeedRepository(latency: Duration.zero)),
          chatRepositoryProvider.overrideWithValue(FakeChatRepository(latency: Duration.zero)),
        ],
      );
      await signInAsDemo(tester);
      await tester.pumpAndSettle();
      tester.view.physicalSize = _phone * 3;
      final container = ProviderScope.containerOf(tester.element(find.byType(Navigator).first));
      container.read(routerProvider).push('/settings/notifications');
      await tester.pumpAndSettle();
      expect(find.byKey(NotificationSettingsScreen.screenKey), findsOneWidget);

      for (final key in ['push-replies', 'push-comments', 'push-lost-nearby', 'push-likes']) {
        final row = find.byKey(ValueKey(key));
        await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        final box = tester.getRect(row);
        expect(box.left, greaterThanOrEqualTo(0), reason: key);
        expect(box.right, lessThanOrEqualTo(_phone.width), reason: key);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
