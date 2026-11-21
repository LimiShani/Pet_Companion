import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/features/meetups/meetups.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/widgets/group_link_sheet.dart';

import 'meetups_test_helpers.dart';

const _tall = Size(390, 3200);
const _link = 'https://chat.whatsapp.com/Fq3kL9mZp2Qw7Rt5Xy8Bv1';

Future<void> _openMyAds(WidgetTester tester) async {
  await tapOn(tester, find.byKey(PartnersView.myAdsKey));
  expect(find.byKey(MyMeetupsScreen.screenKey), findsOneWidget);
}

void main() {
  setUpMeetupsTests();
  final app = lookupAppL10n(englishLocale);

  testWidgets(
    'the author pastes a WhatsApp group link; a wrong one is refused',
    (tester) async {
      final kit = await openPartners(tester, size: _tall);
      await _openMyAds(tester);
      final add = find.byKey(MeetupCard.groupLinkKey('demo-meetup-mine'));
      expect(
        find.descendant(of: add, matching: find.text(app.groupLinkAdd)),
        findsOneWidget,
      );
      await tapOn(tester, add);
      expect(find.text(app.groupLinkTitle), findsOneWidget);
      expect(find.text(en.groupLinkAudience), findsOneWidget);

      await tester.enterText(
        find.byKey(GroupLinkSheet.fieldKey),
        'https://wa.me/972501234567',
      );
      await tester.tap(find.byKey(GroupLinkSheet.saveKey));
      await tester.pumpAndSettle();
      expect(find.text(app.groupLinkBad), findsOneWidget);
      expect(kit.repo.groupLinks, isEmpty);

      // WhatsApp's "Copy link" gives a whole sentence.
      await tester.enterText(
        find.byKey(GroupLinkSheet.fieldKey),
        'Follow this link to join my WhatsApp group: $_link?mode=ac_t',
      );
      await tester.tap(find.byKey(GroupLinkSheet.saveKey));
      await tester.pumpAndSettle();
      expect(find.text(app.groupLinkSaved), findsOneWidget);
      expect(kit.repo.groupLinks['demo-meetup-mine'], _link);
      expect(
        find.descendant(of: add, matching: find.text(app.groupLinkChange)),
        findsOneWidget,
      );

      await tapOn(tester, add);
      await tester.tap(find.byKey(GroupLinkSheet.removeKey));
      await tester.pumpAndSettle();
      expect(find.text(app.groupLinkRemoved), findsOneWidget);
      expect(kit.repo.groupLinks, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'who answered gets "Open the WhatsApp group"; others do not see the link',
    (tester) async {
      final kit = MeetupsKit();
      kit.repo.groupLinks['demo-meetup-priya'] = _link;
      final shown = await openPartners(tester, kit: kit, size: _tall);
      final open = find.byKey(MeetupCard.groupOpenKey('demo-meetup-priya'));
      expect(open, findsNothing, reason: 'not answered yet');

      kit.repo.answers['demo-meetup-priya'] = {'demo': DateTime(2025, 6, 9)};
      final again = await openPartners(tester, kit: kit, size: _tall);
      expect(identical(again, shown), isTrue);
      await scrollTo(tester, open);
      expect(
        find.descendant(of: open, matching: find.text(app.groupOpenWhatsApp)),
        findsOneWidget,
      );
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(kit.share.openedLinks.single, Uri.parse(_link));
      expect(tester.takeException(), isNull);
    },
  );
}
