/// The app's languages in one import: the strings classes, the language
/// choice, the week layout, and the helpers for dates, numbers and text
/// direction.
///
/// Strings live in ARB files, one English and one Hebrew file per feature,
/// each with its own generated class:
///
/// | Folder                        | Class           | In a widget             |
/// |-------------------------------|-----------------|-------------------------|
/// | `lib/l10n/`                   | `AppL10n`       | `context.l10n`          |
/// | `lib/l10n/features/health/`   | `HealthL10n`    | `context.healthL10n`    |
/// | `lib/l10n/features/community/`| `CommunityL10n` | `context.communityL10n` |
/// | `lib/l10n/features/store/`    | `StoreL10n`     | `context.storeL10n`     |
/// | `lib/l10n/features/pets/`     | `PetsL10n`      | `context.petsL10n`      |
/// | `lib/l10n/features/care/`     | `CareL10n`      | `context.careL10n`      |
/// | `lib/l10n/features/budget/`   | `BudgetL10n`    | `context.budgetL10n`    |
/// | `lib/l10n/features/firstdays/`| `FirstDaysL10n` | `context.firstDaysL10n` |
/// | `lib/notifications/l10n/`     | `NotificationsL10n` | `context.notificationsL10n` |
/// | `lib/l10n/features/findvet/`  | `FindVetL10n`   | `context.findVetL10n`   |
/// | `lib/l10n/features/outdoors/` | `OutdoorsL10n`  | `context.outdoorsL10n`  |
/// | `lib/l10n/features/meetups/`  | `MeetupsL10n`   | `context.meetupsL10n`   |
/// | `lib/l10n/features/access/`   | `AccessL10n`    | `context.accessL10n`    |
/// | `lib/l10n/features/household/`| `HouseholdL10n` | `context.householdL10n` |
/// | `lib/l10n/features/today/`    | `TodayL10n`     | `context.todayL10n`     |
/// | `lib/l10n/features/healthplan/` | `HealthPlanL10n` | `context.healthPlanL10n` |
/// | `lib/l10n/features/safety/`   | `SafetyL10n`    | `context.safetyL10n`    |
/// | `lib/l10n/features/ai_access/` | `AiAccessL10n` | `context.aiAccessL10n` |
///
/// To add a string: add the key to `<feature>_en.arb` and its Hebrew to
/// `<feature>_he.arb` (wording: `lib/l10n/GLOSSARY.md`), run
/// `dart run tool/gen_l10n.dart <feature>`, and use the getter. Code that
/// has no `BuildContext` reads the same strings from a provider, e.g.
/// `ref.watch(healthL10nProvider)`.
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'features/access/gen/access_l10n.dart';
import 'features/budget/gen/budget_l10n.dart';
import 'features/care/gen/care_l10n.dart';
import 'features/community/gen/community_l10n.dart';
import 'features/findvet/gen/findvet_l10n.dart';
import 'features/firstdays/gen/firstdays_l10n.dart';
import 'features/health/gen/health_l10n.dart';
import 'features/healthplan/gen/healthplan_l10n.dart';
import 'features/household/gen/household_l10n.dart';
import 'features/meetups/gen/meetups_l10n.dart';
import 'features/outdoors/gen/outdoors_l10n.dart';
import 'features/pets/gen/pets_l10n.dart';
import 'features/store/gen/store_l10n.dart';
import 'features/today/gen/today_l10n.dart';
import 'features/safety/gen/safety_l10n.dart';
import 'features/ai_access/gen/ai_access_l10n.dart';
import '../notifications/l10n/gen/notifications_l10n.dart';
import 'app_language.dart';
import 'gen/app_l10n.dart';

export 'features/access/gen/access_l10n.dart' show AccessL10n, lookupAccessL10n;
export 'features/budget/gen/budget_l10n.dart' show BudgetL10n, lookupBudgetL10n;
export 'features/care/gen/care_l10n.dart' show CareL10n, lookupCareL10n;
export 'features/community/gen/community_l10n.dart'
    show CommunityL10n, lookupCommunityL10n;
export 'features/findvet/gen/findvet_l10n.dart'
    show FindVetL10n, lookupFindVetL10n;
export 'features/firstdays/gen/firstdays_l10n.dart'
    show FirstDaysL10n, lookupFirstDaysL10n;
export 'features/health/gen/health_l10n.dart' show HealthL10n, lookupHealthL10n;
export 'features/healthplan/gen/healthplan_l10n.dart'
    show HealthPlanL10n, lookupHealthPlanL10n;
export 'features/household/gen/household_l10n.dart'
    show HouseholdL10n, lookupHouseholdL10n;
export 'features/meetups/gen/meetups_l10n.dart'
    show MeetupsL10n, lookupMeetupsL10n;
export 'features/outdoors/gen/outdoors_l10n.dart'
    show OutdoorsL10n, lookupOutdoorsL10n;
export 'features/pets/gen/pets_l10n.dart' show PetsL10n, lookupPetsL10n;
export 'features/store/gen/store_l10n.dart' show StoreL10n, lookupStoreL10n;
export 'features/today/gen/today_l10n.dart' show TodayL10n, lookupTodayL10n;
export 'features/safety/gen/safety_l10n.dart' show SafetyL10n, lookupSafetyL10n;
export 'features/ai_access/gen/ai_access_l10n.dart'
    show AiAccessL10n, lookupAiAccessL10n;
export '../notifications/l10n/gen/notifications_l10n.dart'
    show NotificationsL10n, lookupNotificationsL10n;
export 'app_format.dart';
export 'app_language.dart';
export 'bidi.dart';
export 'gen/app_l10n.dart' show AppL10n, lookupAppL10n;
export 'settings_store.dart';
export 'week_settings.dart';

/// Everything `MaterialApp.localizationsDelegates` needs: the sixteen strings
/// classes, and Flutter's own texts (date picker, "Cancel") and direction.
const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppL10n.delegate,
  HealthL10n.delegate,
  CommunityL10n.delegate,
  StoreL10n.delegate,
  PetsL10n.delegate,
  CareL10n.delegate,
  BudgetL10n.delegate,
  FirstDaysL10n.delegate,
  NotificationsL10n.delegate,
  FindVetL10n.delegate,
  OutdoorsL10n.delegate,
  MeetupsL10n.delegate,
  AccessL10n.delegate,
  HouseholdL10n.delegate,
  TodayL10n.delegate,
  HealthPlanL10n.delegate,
  SafetyL10n.delegate,
  AiAccessL10n.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

/// The strings of the screen's language.
///
/// These work in any widget tree. In the app the strings come from the
/// delegates above. A widget pumped on its own in a test, inside a plain
/// `MaterialApp` without them, gets the strings of that app's locale
/// (English unless the test says otherwise), so existing tests need no
/// setup.
extension L10nContext on BuildContext {
  /// Shared strings: sign-in, Home, navigation, shared widgets, and common
  /// words such as Save and Cancel.
  AppL10n get l10n => _strings(this, lookupAppL10n);
  HealthL10n get healthL10n => _strings(this, lookupHealthL10n);
  CommunityL10n get communityL10n => _strings(this, lookupCommunityL10n);
  StoreL10n get storeL10n => _strings(this, lookupStoreL10n);
  PetsL10n get petsL10n => _strings(this, lookupPetsL10n);

  /// Home's daily care: the feeding and activity pages and sheets.
  CareL10n get careL10n => _strings(this, lookupCareL10n);

  /// The budget and the Store's basket.
  BudgetL10n get budgetL10n => _strings(this, lookupBudgetL10n);

  /// The first 30 days of a pet that just arrived home.
  FirstDaysL10n get firstDaysL10n => _strings(this, lookupFirstDaysL10n);

  /// The phone's reminders: their texts, the Notifications settings and
  /// the sheet that asks for permission.
  NotificationsL10n get notificationsL10n =>
      _strings(this, lookupNotificationsL10n);

  /// Find a vet: emergency and long term care nearby, and the directory review.
  FindVetL10n get findVetL10n => _strings(this, lookupFindVetL10n);

  /// Community > Outside: dog parks (and, later, walk and play partners).
  OutdoorsL10n get outdoorsL10n => _strings(this, lookupOutdoorsL10n);

  /// Community > Outside > Partners: walk and play partner ads.
  MeetupsL10n get meetupsL10n => _strings(this, lookupMeetupsL10n);

  /// Feature access: the administration screen, its audit, and the pages
  /// shown when a feature or the permissions themselves are unavailable.
  AccessL10n get accessL10n => _strings(this, lookupAccessL10n);
  HouseholdL10n get householdL10n => _strings(this, lookupHouseholdL10n);

  /// Home's Today list.
  TodayL10n get todayL10n => _strings(this, lookupTodayL10n);

  /// Health's yearly plan, its insights and the weekly summary.
  HealthPlanL10n get healthPlanL10n => _strings(this, lookupHealthPlanL10n);
  /// The Emergency sheet's safety rows, Lost mode and the safety lists.
  SafetyL10n get safetyL10n => _strings(this, lookupSafetyL10n);

  /// Connected AI: the assistants the account let in and what they did.
  AiAccessL10n get aiAccessL10n => _strings(this, lookupAiAccessL10n);

  /// Whether this part of the screen runs right to left.
  bool get isRtl => Directionality.of(this) == TextDirection.rtl;
}

T _strings<T extends Object>(
  BuildContext context,
  T Function(Locale locale) lookup,
) {
  final registered = Localizations.of<T>(context, T);
  if (registered != null) return registered;
  final locale = Localizations.maybeLocaleOf(context);
  return lookup(
    locale != null && isHebrew(locale) ? hebrewLocale : englishLocale,
  );
}

// The same strings for code that has no BuildContext (a repository, a PDF,
// a message composed for another app). They follow the language switch.
final appL10nProvider = Provider<AppL10n>(
  (ref) => lookupAppL10n(ref.watch(appLocaleProvider)),
);
final healthL10nProvider = Provider<HealthL10n>(
  (ref) => lookupHealthL10n(ref.watch(appLocaleProvider)),
);
final healthPlanL10nProvider = Provider<HealthPlanL10n>(
  (ref) => lookupHealthPlanL10n(ref.watch(appLocaleProvider)),
);
final communityL10nProvider = Provider<CommunityL10n>(
  (ref) => lookupCommunityL10n(ref.watch(appLocaleProvider)),
);
final storeL10nProvider = Provider<StoreL10n>(
  (ref) => lookupStoreL10n(ref.watch(appLocaleProvider)),
);
final petsL10nProvider = Provider<PetsL10n>(
  (ref) => lookupPetsL10n(ref.watch(appLocaleProvider)),
);
final budgetL10nProvider = Provider<BudgetL10n>(
  (ref) => lookupBudgetL10n(ref.watch(appLocaleProvider)),
);

/// The texts of the phone's reminders, which are built outside any widget.
final notificationsL10nProvider = Provider<NotificationsL10n>(
  (ref) => lookupNotificationsL10n(ref.watch(appLocaleProvider)),
);
