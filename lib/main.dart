import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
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
import 'platform/offline_files.dart';
import 'platform/offline_store.dart';
import 'platform/home_widget/today_widget.dart';
import 'platform/wegotpets_links.dart';
import 'platform/timeout_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.validate();

  // Nothing below waits on anything it does not need: the backend (which
  // may refresh a token over the network), the phone's preferences and the
  // app's version start together, then the notifications and push, which
  // need the language, start while the backend finishes.
  final backend = AppConfig.hasSupabase
      ? Supabase.initialize(
          url: AppConfig.supabaseUrl,
          publishableKey: AppConfig.supabasePublishableKey,
          httpClient: TimeoutClient(),
          // Only the password-reset link the app sent may become a session;
          // see isAuthCallbackLink for why the default is not safe.
          authOptions: const FlutterAuthClientOptions(
            detectSessionInUriPredicate: isAuthCallbackLink,
          ),
        )
      : null;
  final environment = CrashEnvironment.detect();

  // The phone's saved choices (language, week layout), read before the
  // first frame so the app opens in the chosen language. When they cannot
  // be read the app still runs and simply does not remember them.
  final settings = await SharedPrefsSettingsStore.load();

  // Crash reports, caught from here on; they queue (in the preferences)
  // until the backend is ready below. See docs/crash_reports.md.
  final crashes = CrashReporter(
    environment: await environment,
    store: settings,
  );
  installCrashHandlers(crashes);

  // The phone's notifications (none on the web). The snooze and "Done"
  // buttons of iOS are named once, here, in the language the app opens in.
  final language = AppLanguage.fromCode(settings?.read(languageSettingKey));
  final locale = resolveAppLocale(
    language,
    WidgetsBinding.instance.platformDispatcher.locales,
    hebrewFollowsDevice: true,
  );
  final notificationsStart = FlutterNotificationPlatform.start(
    snoozeLabel: lookupNotificationsL10n(locale).snooze,
    doneLabel: lookupNotificationsL10n(locale).done,
    allDoneLabel: lookupNotificationsL10n(locale).allDone,
  );
  // Push notifications from the community: only with Firebase settings.
  final pushStart = FirebasePushMessaging.start(
    channelName: lookupNotificationsL10n(locale).communityChannel,
  );

  AuthRepository? supabaseAuth;
  if (backend != null) {
    await backend;
    supabaseAuth = SupabaseAuthRepository(Supabase.instance.client);
    crashes.sink = SupabaseCrashSink(Supabase.instance.client);
  } else {
    crashes.sink = const DebugPrintCrashSink();
    if (kDebugMode) {
      debugPrint(
        'WeGotPets: no SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY given, '
        'using the in-memory auth backend (see README).',
      );
    }
  }
  unawaited(crashes.flush());
  final notifications = await notificationsStart;
  final push = await pushStart;
  // The home screen widget "Today" (Android only for now).
  final todayWidget =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? await HomeWidgetTodayBridge.start()
      : null;

  runApp(
    ProviderScope(
      overrides: [
        featureModulesProvider.overrideWithValue(defaultFeatureModules),
        crashReporterProvider.overrideWithValue(crashes),
        if (!kIsWeb)
          emptyPhotoCacheProvider.overrideWithValue(
            () => CachedNetworkImageProvider.defaultCacheManager.emptyCache(),
          ),
        if (!kIsWeb)
          offlineStoreProvider.overrideWithValue(
            OfflineStore(PhoneOfflineFiles()),
          ),
        if (supabaseAuth != null)
          authRepositoryProvider.overrideWithValue(supabaseAuth),
        if (todayWidget != null)
          todayWidgetBridgeProvider.overrideWithValue(todayWidget),
        if (settings != null) settingsStoreProvider.overrideWithValue(settings),
        // Shared WeGotPets links open their page (Android and iOS, once the
        // build has a link host).
        if (!kIsWeb && AppConfig.linkHost.isNotEmpty)
          incomingLinksProvider.overrideWithValue(PhoneIncomingLinks()),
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
      child: const WeGotPetsApp(),
    ),
  );
}
