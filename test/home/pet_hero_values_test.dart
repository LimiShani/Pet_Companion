import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/auth/auth_controller.dart';
import 'package:pet_companion/auth/fake_auth_repository.dart';
import 'package:pet_companion/features/home/widgets/pet_hero.dart';
import 'package:pet_companion/l10n/l10n.dart';
import 'package:pet_companion/models/pet.dart';
import 'package:pet_companion/services/pet_records/state/health_providers.dart';
import 'package:pet_companion/theme/app_theme.dart';

final _today = DateTime(2026, 10, 30);

Future<void> _pump(WidgetTester tester, Pet pet, {Locale locale = englishLocale}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(latency: Duration.zero)),
        healthClockProvider.overrideWithValue(() => _today),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: locale,
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(body: PetHero(pet: pet)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('a young pet\'s age is in months, not a fraction of a year', (tester) async {
    await _pump(tester, Pet(id: 'p', name: 'Pip', birthDate: DateTime(2026, 6, 20), weightKg: 4));
    expect(find.text('4 months'), findsOneWidget);
    expect(find.textContaining('0.3'), findsNothing);
  });

  testWidgets('a guessed age keeps counting, without "About" in the narrow pill', (tester) async {
    await _pump(
      tester,
      Pet(id: 'p', name: 'Pip', birthDate: DateTime(2023, 10, 1), birthDateApprox: true),
    );
    expect(find.text('3 years'), findsOneWidget);
  });

  testWidgets('a bird is weighed in grams, never 0 kg', (tester) async {
    await _pump(tester, const Pet(id: 'p', name: 'Rio', species: PetSpecies.bird, weightKg: 0.035));
    expect(find.text('35 g'), findsOneWidget);
    expect(find.textContaining('kg'), findsNothing);
  });

  testWidgets('in Hebrew the age uses its own form for two', (tester) async {
    await _pump(tester, Pet(id: 'p', name: 'Pip', birthDate: DateTime(2024, 9, 1)), locale: hebrewLocale);
    expect(find.text(lookupPetsL10n(hebrewLocale).ageYears(2)), findsOneWidget);
  });
}
