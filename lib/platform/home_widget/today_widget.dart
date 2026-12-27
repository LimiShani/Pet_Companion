import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show DartPluginRegistrant, IsolateNameServer;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../auth/auth_controller.dart';
import '../../l10n/l10n.dart';
import '../../notifications/notification_done.dart';
import '../../notifications/notification_platform.dart' show donePortName;
import '../../services/today/today_providers.dart';
import '../../state/pets_provider.dart';
import 'today_widget_snapshot.dart';

export 'today_widget_snapshot.dart';

/// Where the snapshot is kept for the widget (the plugin's preferences).
const todayWidgetDataKey = 'today_widget';

/// The widget's `AppWidgetProvider` (android/app/src/main/kotlin).
const todayWidgetAndroidName = 'com.limi.pet_companion.TodayWidgetProvider';

/// What the widget sends when "Fed" is pressed: `wegotpets-widget://fed?row=<key>`.
const todayWidgetScheme = 'wegotpets-widget';

/// Hands the snapshot to the phone's home screen widget.
abstract class TodayWidgetBridge {
  /// Shows [snapshot] (a [TodayWidgetSnapshot.encode]) and asks to be
  /// drawn again at [refreshAt] without the app.
  Future<void> show(String snapshot, List<DateTime> refreshAt);
}

/// The widget's bridge: none in tests, on the web and on iOS (where there
/// is no widget yet); `main.dart` sets [HomeWidgetTodayBridge] on Android.
final todayWidgetBridgeProvider = Provider<TodayWidgetBridge?>((ref) => null);

/// The phone's clock, for the widget (the Today list itself runs on the
/// health clock, which the demo moves to its sample day).
final todayWidgetClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// What the widget should show now, or `null` while that is not known
/// yet (signing in, the pets or the list loading, the list failed): the
/// widget then keeps what it has.
final todayWidgetSnapshotProvider = Provider.autoDispose<TodayWidgetSnapshot?>((
  ref,
) {
  final locale = ref.watch(appLocaleProvider);
  final words = lookupTodayL10n(locale);
  final auth = ref.watch(authControllerProvider);
  if (auth.isLoading || auth.hasError) return null;
  if (auth.value == null) return TodayWidgetSnapshot.signedOut(words);
  if (ref.watch(petsGateProvider) != PetsGate.ready) return null;
  final day = ref.watch(todayProvider).value;
  // A list without one of the pets is not the day: keep what is shown.
  if (day == null || day.failedPets.isNotEmpty) return null;
  return todayWidgetSnapshot(
    day: day,
    pets: ref.watch(petsProvider),
    realNow: ref.watch(todayWidgetClockProvider)(),
    words: words,
    fed: lookupCareL10n(locale).fed,
    format: AppFormat.forLocale(locale),
  );
});

/// Keeps the home screen widget in step with the app's Today list while
/// the app runs: every change of the list (a tick here, a household
/// member's, a new day, the language) is handed over at once. Without a
/// [TodayWidgetBridge] (tests, the web, iOS) it is just [child].
class TodayWidgetHost extends ConsumerStatefulWidget {
  const TodayWidgetHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<TodayWidgetHost> createState() => _TodayWidgetHostState();
}

class _TodayWidgetHostState extends ConsumerState<TodayWidgetHost> {
  String? _shown;

  @override
  void initState() {
    super.initState();
    final bridge = ref.read(todayWidgetBridgeProvider);
    if (bridge == null) return;
    ref.listenManual<TodayWidgetSnapshot?>(
      todayWidgetSnapshotProvider,
      (_, next) => _show(bridge, next),
      fireImmediately: true,
    );
  }

  void _show(TodayWidgetBridge bridge, TodayWidgetSnapshot? snapshot) {
    if (snapshot == null) return;
    final text = snapshot.encode();
    if (text == _shown) return;
    _shown = text;
    final now = ref.read(todayWidgetClockProvider)();
    unawaited(
      bridge.show(text, snapshot.refreshTimes(now)).catchError((Object error) {
        debugPrint('WeGotPets: could not update the Today widget: $error');
      }),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The real widget, through the `home_widget` plugin.
class HomeWidgetTodayBridge implements TodayWidgetBridge {
  HomeWidgetTodayBridge._();

  /// Registers what "Fed" runs ([todayWidgetInteraction]), then returns
  /// the bridge. A failure leaves the widget without its button, never
  /// the app without a start.
  static Future<HomeWidgetTodayBridge> start() async {
    try {
      await HomeWidget.registerInteractivityCallback(todayWidgetInteraction);
    } catch (error) {
      debugPrint('WeGotPets: the Today widget cannot feed: $error');
    }
    return HomeWidgetTodayBridge._();
  }

  @override
  Future<void> show(String snapshot, List<DateTime> refreshAt) async {
    await HomeWidget.saveWidgetData<String>(todayWidgetDataKey, snapshot);
    await HomeWidget.updateWidget(qualifiedAndroidName: todayWidgetAndroidName);
    await HomeWidget.scheduleWidgetUpdates(
      refreshAt,
      qualifiedAndroidName: todayWidgetAndroidName,
    );
  }
}

/// The row "Fed" was pressed on, from the widget's [uri]; `null` for any
/// other link.
String? fedRowOf(Uri? uri) {
  if (uri == null || uri.scheme != todayWidgetScheme || uri.host != 'fed') {
    return null;
  }
  final row = uri.queryParameters['row'];
  return row == null || row.isEmpty ? null : row;
}

/// "Fed" pressed on the widget. Android runs it in a background isolate
/// that does not open the app, like a reminder's "Done", and the same way:
/// the meal is written to the [DoneQueue] and handed to the app when it
/// runs ([donePortName]), which records it as Home's "Fed" would (the
/// usual portion, as the signed-in account); otherwise the app records it
/// the next time it starts. The widget shows the meal done at once.
@pragma('vm:entry-point')
Future<void> todayWidgetInteraction(Uri? uri) async {
  final row = fedRowOf(uri);
  if (row == null) return;
  DartPluginRegistrant.ensureInitialized();
  await feedFromWidget(
    row,
    DateTime.now(),
    read: () => HomeWidget.getWidgetData<String>(todayWidgetDataKey),
    write: (text) async {
      await HomeWidget.saveWidgetData<String>(todayWidgetDataKey, text);
      await HomeWidget.updateWidget(
        qualifiedAndroidName: todayWidgetAndroidName,
      );
    },
    queue: DoneQueue(const SharedPrefsDoneQueueStore()),
    port: IsolateNameServer.lookupPortByName(donePortName),
  );
}

/// What [todayWidgetInteraction] does, with its storage passed in (tests).
/// Returns the queued meal, or `null` when there was nothing to feed (the
/// row is gone or already done).
@visibleForTesting
Future<DoneAction?> feedFromWidget(
  String row,
  DateTime now, {
  required Future<String?> Function() read,
  required Future<void> Function(String text) write,
  required DoneQueue queue,
  SendPort? port,
}) async {
  final fed = TodayWidgetSnapshot.decode(await read())?.fed(row, now);
  if (fed == null) return null;
  var kept = false;
  try {
    await queue.add(fed.action);
    kept = true;
  } catch (error) {
    debugPrint('WeGotPets: could not keep a "Fed" from the widget: $error');
  }
  port?.send(fed.action.encode());
  // Kept nowhere: the widget does not pretend the meal was recorded.
  if (!kept && port == null) return null;
  try {
    await write(fed.snapshot.encode());
  } catch (error) {
    debugPrint('WeGotPets: could not update the Today widget: $error');
  }
  return fed.action;
}
