import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/platform/app_version.dart';
import 'package:pet_companion/widgets/app_version_label.dart';

import '../helpers.dart';
import 'settings_test_helpers.dart';

final _en = lookupAppL10n(englishLocale);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('the version reads [year].[month].[day].[build]', () {
    expect(versionText('2026.11.23', '2'), '2026.11.23.2');
    expect(versionText('2026.1.5', '140'), '2026.1.5.140');
    expect(versionText('2026.11.23', ''), '2026.11.23');
  });

  testWidgets('the sign-in screen and Settings show the installed version', (
    tester,
  ) async {
    await pumpApp(
      tester,
      overrides: [
        appVersionProvider.overrideWith((ref) async => '2026.11.23.2'),
      ],
    );
    final label = find.byKey(AppVersionLabel.labelKey);
    expect(label, findsOneWidget, reason: 'on the sign-in screen');
    expect(find.text('Version 2026.11.23.2'), findsOneWidget);

    await signInAsDemo(tester);
    await openSettingsFromYou(tester, _en);
    expect(find.text(_en.settingsTitle), findsOneWidget);
    expect(find.text('Version 2026.11.23.2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in Hebrew the version reads right to left around the number', (
    tester,
  ) async {
    await pumpApp(
      tester,
      language: AppLanguage.hebrew,
      overrides: [
        appVersionProvider.overrideWith((ref) async => '2026.11.23.2'),
      ],
    );
    expect(
      find.text(lookupAppL10n(hebrewLocale).aboutVersion('2026.11.23.2')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('where the phone does not tell the version, nothing shows', (
    tester,
  ) async {
    await pumpApp(
      tester,
      overrides: [appVersionProvider.overrideWith((ref) async => null)],
    );
    expect(find.byKey(AppVersionLabel.labelKey), findsNothing);
  });
}
