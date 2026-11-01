import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'composition/feature_modules.dart';
import 'platform/feature_module.dart';
import 'auth/auth_controller.dart';
import 'auth/auth_links.dart';
import 'auth/auth_repository.dart';
import 'auth/supabase_auth_repository.dart';
import 'config/app_config.dart';
import 'services/pet_records/data/reminder_scheduler.dart';
import 'l10n/l10n.dart';
import 'notifications/notifications.dart';
import 'platform/crash_reporting.dart';
import 'platform/timeout_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.validate();

  // The phone's saved choices (language, week layout), read before the
  // first frame so the app opens in the chosen language. When they cannot
  // be read the app still runs and simply does not remember them.
  final settings = await SharedPrefsSettingsStore.load();

  // Crash reports, caught from here on; they queue (in the preferences)
  // until the backend is ready below. See docs/crash_reports.md.
  final crashes = CrashReporter(
    environment: await CrashEnvironment.detect(),
    store: settings,
  );
  installCrashHandlers(crashes);

  AuthRepository? supabaseAuth;
  if (AppConfig.hasSupabase) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
      httpClient: TimeoutClient(),
      // Only the password-reset link the app sent may become a session;
      // see isAuthCallbackLink for why the default is not safe.
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUriPredicate: isAuthCallbackLink,
      ),
    );
    supabaseAuth = SupabaseAuthRepository(Supabase.instance.client);
    crashes.sink = SupabaseCrashSink(Supabase.instance.client);
  } else {
    crashes.sink = const DebugPrintCrashSink();
    if (kDebugMode) {
      debugPrint(
        'PetLoop: no SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY given, '
        'using the in-memory auth backend (see README).',
      );
    }
  }
  unawaited(crashes.flush());

  // The phone's notifications (none on the web). The snooze and "Done"
  // buttons of iOS are named once, here, in the language the app opens in.
  final language = AppLanguage.fromCode(settings?.read(languageSettingKey));
  final locale = resolveAppLocale(
    language,
    WidgetsBinding.instance.platformDispatcher.locales,
    hebrewFollowsDevice: true,
  );
  final notifications = await FlutterNotificationPlatform.start(
    snoozeLabel: lookupNotificationsL10n(locale).snooze,
    doneLabel: lookupNotificationsL10n(locale).done,
  );
  // Push notifications from the community: only with Firebase settings.
  final push = await FirebasePushMessaging.start(
    channelName: lookupNotificationsL10n(locale).communityChannel,
  );

  runApp(
    ProviderScope(
      overrides: [
        featureModulesProvider.overrideWithValue(defaultFeatureModules),
        crashReporterProvider.overrideWithValue(crashes),
        if (!kIsWeb)
          emptyPhotoCacheProvider.overrideWithValue(
            () => CachedNetworkImageProvider.defaultCacheManager.emptyCache(),
          ),
        if (supabaseAuth != null)
          authRepositoryProvider.overrideWithValue(supabaseAuth),
        if (settings != null) settingsStoreProvider.overrideWithValue(settings),
        if (push != null) ...[
          pushMessagingProvider.overrideWithValue(push),
          beforeSignOutProvider.overrideWith(
            (ref) => [
              () async => ref.read(pushRegistrarProvider)?.signingOut(),
            ],
          ),
        ],
        if (notifications != null) ...[
          notificationPlatformProvider.overrideWithValue(notifications),
          notificationSinkProvider.overrideWith(localNotificationSink),
          reminderSchedulerProvider.overrideWith(notificationReminderScheduler),
          // "Done" pressed while the app was closed waits here.
          notificationDoneQueueProvider.overrideWithValue(
            DoneQueue(const SharedPrefsDoneQueueStore()),
          ),
        ],
      ],
      child: const PetLoopApp(),
    ),
  );
}
