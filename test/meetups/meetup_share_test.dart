import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/features/meetups/meetups.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/platform/share_targets.dart';
import 'package:pet_companion/widgets/share_sheet.dart';

import 'meetups_test_helpers.dart';

const _tall = Size(390, 3200);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('an ad shares what, with which pet, when and where', (
    tester,
  ) async {
    final kit = await openPartners(tester, size: _tall);
    await tapOn(tester, find.byKey(MeetupCard.menuKey('demo-meetup-priya')));
    await tester.tap(find.byKey(MeetupCard.shareItemKey));
    await tester.pumpAndSettle();
    expect(find.text('Share with friends'), findsOneWidget);

    await tester.tap(
      find.byKey(ShareTargetsRow.targetKey(ShareTarget.whatsApp)),
    );
    await tester.pumpAndSettle();
    final share = kit.share.shares.single;
    expect(share.target, ShareTarget.whatsApp);
    final lines = share.content.message.split('\n');
    expect(lines.first, 'Play with Chico on WeGotPets');
    expect(lines, hasLength(3));
    expect(lines[1], contains('18:00'));
    expect(lines[2], contains('Meir Garden dog run'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('in Hebrew the ad is shared in Hebrew', (tester) async {
    final kit = await openPartners(
      tester,
      size: _tall,
      language: AppLanguage.hebrew,
    );
    await tapOn(tester, find.byKey(MeetupCard.menuKey('demo-meetup-priya')));
    await tester.tap(find.byKey(MeetupCard.shareItemKey));
    await tester.pumpAndSettle();
    expect(find.text('שיתוף עם חברים'), findsOneWidget);
    await tester.tap(find.byKey(ShareTargetsRow.moreKey));
    await tester.pumpAndSettle();
    final message = kit.share.messages.single;
    // Each part sits in a direction isolate, so a Latin name stays put.
    final open = String.fromCharCode(0x2068), close = String.fromCharCode(0x2069);
    expect(message, startsWith('$openמשחק$close עם ${open}Chico$close'));
    expect(message, contains('WeGotPets'));
    expect(tester.takeException(), isNull);
  });
}
