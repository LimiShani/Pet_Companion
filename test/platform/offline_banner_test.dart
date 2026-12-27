import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size;
import 'package:pet_companion/features/home/home_screen.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/platform/offline_banner.dart';
import 'package:pet_companion/platform/offline_files.dart';
import 'package:pet_companion/platform/offline_store.dart';
import 'package:pet_companion/services/pet_records/data/fake_health_repository.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';

import '../helpers.dart';

final _afternoon = DateTime(2025, 6, 10, 15);

class _Health extends FakeHealthRepository {
  _Health() : super(latency: Duration.zero, now: () => _afternoon);

  int planLoads = 0;

  @override
  Future<List<CarePlanItem>> fetchPlanItems(String petId) {
    planLoads++;
    return super.fetchPlanItems(petId);
  }
}

void main() {
  for (final language in AppLanguage.values) {
    testWidgets('kept data is announced, then loaded again ($language)', (
      tester,
    ) async {
      final store = OfflineStore(MemoryOfflineFiles());
      final health = _Health();
      await pumpApp(
        tester,
        now: _afternoon,
        language: language,
        health: health,
        overrides: [offlineStoreProvider.overrideWithValue(store)],
      );
      await signInAsDemo(tester);
      // A small phone with large text.
      tester.view.physicalSize = const Size(320, 640) * 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(find.byKey(OfflineBannerHost.bannerKey), findsNothing);
      final home = tester.state(find.byType(HomeScreen));

      store.staleSince.value = DateTime(2026, 12, 27, 14, 20);
      await tester.pumpAndSettle();
      expect(find.byKey(OfflineBannerHost.bannerKey), findsOneWidget);
      expect(find.textContaining('27.12.26, 14:20'), findsOneWidget);
      expect(tester.state(find.byType(HomeScreen)), same(home));
      final loads = health.planLoads;

      store.staleSince.value = null;
      await tester.pumpAndSettle();
      expect(find.byKey(OfflineBannerHost.bannerKey), findsNothing);
      expect(health.planLoads, greaterThan(loads));
      expect(tester.state(find.byType(HomeScreen)), same(home));
    });
  }
}
