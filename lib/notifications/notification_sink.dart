import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notification_done.dart';

/// What a reminder is about. The owner turns each kind on or off in
/// Settings; a [NotificationSink] drops the kinds that are off, so callers
/// never check the settings themselves. [weekly] is the weekly summary of
/// each pet ("Kelly's week").
enum NotificationKind { meal, walk, medicine, appointment, basket, weekly }

/// What lets a meal or a walk ring together with the same one of the other
/// pets: whose it is and what it is called. See `joined_reminders.dart`.
class JoinAs {
  const JoinAs({required this.pet, required this.routine});

  final String pet;
  final String routine;
}

/// One notification the phone should show at [at].
class PlannedNotification {
  const PlannedNotification({
    required this.key,
    required this.kind,
    required this.at,
    required this.title,
    required this.body,
    this.payload,
    this.done,
    this.join,
  });

  /// Stable within its group (e.g. `<planItemId>@2026-10-03`), so syncing
  /// the same plan twice changes nothing.
  final String key;
  final NotificationKind kind;
  final DateTime at;

  /// Already in the app's language.
  final String title;
  final String body;

  /// Where tapping it leads, e.g. `feeding:<petId>`; see the sink.
  final String? payload;

  /// What its "Done" button records; `null` for a reminder without one
  /// (appointments, the basket).
  final CareDone? done;

  /// Set on a meal or walk that may ring together with another pet's;
  /// `null` for what always rings alone (medicines, appointments).
  final JoinAs? join;
}

/// The [PlannedNotification.payload] that opens Home, for what is about
/// several pets.
const homeTarget = 'home';

/// Schedules the phone's notifications.
///
/// [syncGroup] replaces everything scheduled under [group] (e.g.
/// `health:<petId>`, `basket:<petId>`) with [items]; an empty list cancels
/// the group. Items in the past are ignored.
///
/// The sink applies the owner's choices (Settings > Notifications: the
/// kinds that are off, quiet hours), so callers send everything. Tapping a
/// notification opens the page its [PlannedNotification.payload] names:
/// `feeding:<petId>` the feeding page, `activity:<petId>` the activity
/// page, `health:<petId>` Health's Schedule, `basket:<petId>` the Store
/// tab; the pet becomes the selected pet first. [homeTarget] opens Home. The
/// same meal or walk of several pets may ring as one notification (see
/// `joined_reminders.dart`). The real sink is
/// `LocalNotificationSink` (`local_notification_sink.dart`).
abstract class NotificationSink {
  Future<void> syncGroup(String group, List<PlannedNotification> items);
}

/// Does nothing: the app ships with it until real notifications are wired,
/// and tests use it.
class NoopNotificationSink implements NotificationSink {
  const NoopNotificationSink();

  @override
  Future<void> syncGroup(String group, List<PlannedNotification> items) async {}
}

final notificationSinkProvider = Provider<NotificationSink>(
  (ref) => const NoopNotificationSink(),
);
