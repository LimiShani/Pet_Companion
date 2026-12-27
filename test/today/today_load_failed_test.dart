import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable;
import 'package:pet_companion/features/today/today_card.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/services/pet_records/data/fake_health_repository.dart';
import 'package:pet_companion/services/pet_records/data/health_models.dart';
import 'package:pet_companion/services/pet_records/state/health_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../helpers.dart';

final _afternoon = DateTime(2025, 6, 10, 15);

class _Health extends FakeHealthRepository {
  _Health() : super(latency: Duration.zero, now: () => _afternoon);

  final failsFor = <String>{};

  @override
  Future<List<CarePlanItem>> fetchPlanItems(String petId) =>
      failsFor.contains(petId)
      ? Future.error(const HealthException('No connection.'))
      : super.fetchPlanItems(petId);
}

void main() {
  final en = lookupTodayL10n(englishLocale);
  late _Health health;
  final kellysWalk = find.byKey(TodayCard.rowKey('kelly:p-walk'));

  Future<void> pumpHome(WidgetTester tester, Set<String> failing) async {
    health = _Health()..failsFor.addAll(failing);
    await pumpApp(tester, now: _afternoon, health: health);
    await signInAsDemo(tester);
  }

  testWidgets("one pet's failure leaves the other's rows, and says so", (
    tester,
  ) async {
    await pumpHome(tester, {'soya'});
    expect(kellysWalk, findsOneWidget);
    expect(find.text(en.loadFailedFor('Soya')), findsOneWidget);

    health.failsFor.clear();
    // Centred: at the top of Home it would sit under the pinned bar.
    await Scrollable.ensureVisible(
      tester.element(find.byKey(TodayCard.loadFailedKey)),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(TodayCard.loadFailedKey));
    await tester.pumpAndSettle();
    expect(find.byKey(TodayCard.loadFailedKey), findsNothing);
    expect(kellysWalk, findsOneWidget);
  });

  testWidgets('a plan that fails to load again keeps its rows', (tester) async {
    await pumpHome(tester, {});
    expect(kellysWalk, findsOneWidget);
    health.failsFor.addAll(['kelly', 'soya']);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TodayCard)),
    );
    container.invalidate(carePlanProvider('kelly'));
    await tester.pumpAndSettle();
    expect(kellysWalk, findsOneWidget);
    expect(find.text(en.loadFailed), findsNothing);
  });

  testWidgets('with no pet loaded the whole list says so', (tester) async {
    await pumpHome(tester, {'kelly', 'soya'});
    expect(find.text(en.loadFailed), findsOneWidget);
  });
}
