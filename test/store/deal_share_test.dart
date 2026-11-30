import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/features/store/deal_detail_screen.dart';
import 'package:pet_companion/platform/share_targets.dart';
import 'package:pet_companion/widgets/share_sheet.dart';

import 'store_test_helpers.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a deal shares its title, price, shop and the shop\'s page', (
    tester,
  ) async {
    final share = RecordingShareLauncher(apps: {ShareTarget.telegram});
    await pumpStore(tester, share: share);
    await openDeal(tester, 'd-salmon-kibble-12kg');

    await tester.tap(find.byKey(DealDetailScreen.shareKey));
    await tester.pumpAndSettle();
    expect(find.text('Share with friends'), findsOneWidget);
    await tester.tap(
      find.byKey(ShareTargetsRow.targetKey(ShareTarget.telegram)),
    );
    await tester.pumpAndSettle();

    final content = share.shares.single.content;
    expect(
      content.text,
      'Grain-free salmon kibble, 12 kg, ₪179 at Happy Paws Market. Found on WeGotPets.',
    );
    expect(
      content.link,
      Uri.parse('https://example.com/deals/salmon-kibble-12kg'),
    );
    expect(
      find.byType(DealDetailScreen),
      findsOneWidget,
      reason: 'sharing stays on the deal',
    );
    expect(tester.takeException(), isNull);
  });
}
