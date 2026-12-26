import 'package:flutter/foundation.dart';

import '../l10n/l10n.dart';
import 'joined_reminders.dart';
import 'notification_platform.dart';
import 'notification_settings.dart';
import 'notification_sink.dart';

/// At most this many reminders of one group wait on the phone; the
/// soonest are kept. A week of five daily routines is 35.
const maxPerGroup = 150;

/// A reminder closer than this to "now" is not scheduled any more: the
/// phone refuses times in the past, and the moment would pass meanwhile.
const _margin = Duration(seconds: 10);

/// The texts the sink adds to every notification: the phone's name of each
/// kind's channel, the label of the snooze button, and the label of the
/// "Done" button (on the reminders that have one). With [joined] the same
/// meal or walk of several pets rings as one, in those words.
@immutable
class NotificationChrome {
  const NotificationChrome({
    this.channelNames = const {},
    this.snoozeLabel = '',
    this.doneLabel = '',
    this.joined,
  });

  final Map<NotificationKind, String> channelNames;
  final String snoozeLabel;
  final String doneLabel;

  /// The words of a joined notification; `null`: every reminder rings
  /// alone.
  final NotificationsL10n? joined;

  @override
  bool operator ==(Object other) =>
      other is NotificationChrome &&
      other.snoozeLabel == snoozeLabel &&
      other.doneLabel == doneLabel &&
      other.joined?.localeName == joined?.localeName &&
      mapEquals(other.channelNames, channelNames);

  @override
  int get hashCode => Object.hash(
    snoozeLabel,
    doneLabel,
    joined?.localeName,
    Object.hashAllUnordered(channelNames.entries.map((e) => e.toString())),
  );
}

/// The reminders of [items] (one group) that the owner's [settings] let
/// ring, at the time they ring: kinds that are off are dropped, and with
/// quiet hours on a meal, walk or basket reminder between 22:00 and 07:00
/// waits until 07:00.
///
/// A waiting reminder is dropped instead when another reminder of the same
/// kind in the group comes after it and no later than 07:00: a 23:00 snack
/// and a 06:30 breakfast become one reminder at 07:00, and a late walk is
/// not repeated by a 07:00 walk. Medicines and appointments never wait.
///
/// Reminders in the past are kept (the sink drops them), so a quiet-hours
/// reminder that was due at 05:00 still rings at 07:00.
List<PlannedNotification> applySettings(
  List<PlannedNotification> items,
  NotificationSettings settings,
) {
  final allowed = [
    for (final item in items)
      if (settings.allows(item.kind)) item,
  ];
  if (!settings.quietHours) return allowed;
  final result = <PlannedNotification>[];
  for (final item in allowed) {
    if (!NotificationSettings.waitsInQuietHours(item.kind) ||
        !NotificationSettings.isQuiet(item.at)) {
      result.add(item);
      continue;
    }
    final moved = NotificationSettings.quietEndAfter(item.at);
    final covered = allowed.any(
      (other) =>
          !identical(other, item) &&
          other.kind == item.kind &&
          other.at.isAfter(item.at) &&
          !other.at.isAfter(moved),
    );
    if (covered) continue;
    result.add(
      PlannedNotification(
        key: item.key,
        kind: item.kind,
        at: moved,
        title: item.title,
        body: item.body,
        payload: item.payload,
        done: item.done,
        join: item.join,
      ),
    );
  }
  return result;
}

/// What the phone should have waiting for [groups]: [applySettings] per
/// group, nothing before [now], the soonest [perGroup] of each group, the
/// same meal or walk of several pets as one ([joinReminders]), and the
/// soonest [total] of all.
///
/// What has passed is dropped before joining: a pet whose own time is still
/// ahead, and which nobody ticked, rings then even when the joined
/// notification it was in has already rung. [carried] are reminders of
/// groups that are not in [groups], out of joined notifications.
List<ScheduledNotification> notificationsToSchedule({
  required Map<String, List<PlannedNotification>> groups,
  required NotificationSettings settings,
  required DateTime now,
  bool exact = false,
  NotificationChrome chrome = const NotificationChrome(),
  List<JoinedPart> carried = const [],
  int perGroup = maxPerGroup,
  int total = 250,
}) {
  final earliest = now.add(_margin);
  final reminders = <JoinedPart>[
    for (final part in carried)
      if (settings.allows(part.item.kind) && part.item.at.isAfter(earliest))
        part,
  ];
  for (final MapEntry(key: group, value: items) in groups.entries) {
    final upcoming = [
      for (final item in applySettings(items, settings))
        if (item.at.isAfter(earliest)) item,
    ]..sort((a, b) => a.at.compareTo(b.at));
    reminders.addAll([
      for (final item in upcoming.take(perGroup)) JoinedPart(group, item),
    ]);
  }
  final sets = chrome.joined == null
      ? [for (final reminder in reminders) [reminder]]
      : joinReminders(reminders);
  final all = [
    for (final parts in sets) _scheduled(parts, chrome: chrome, exact: exact),
  ]..sort((a, b) => a.at.compareTo(b.at));
  return all.take(total).toList();
}

/// The notification of one reminder, or of several that ring as one: at the
/// first one's time, under its group and key. A tap on a joined one opens
/// Home, where Today has the pets together.
ScheduledNotification _scheduled(
  List<JoinedPart> parts, {
  required NotificationChrome chrome,
  required bool exact,
}) {
  final JoinedPart(:group, :item) = parts.first;
  final l10n = parts.length > 1 ? chrome.joined : null;
  return ScheduledNotification(
    group: group,
    key: item.key,
    kind: item.kind,
    at: item.at,
    title: l10n == null ? item.title : joinedTitle(l10n, parts),
    body: l10n == null ? item.body : joinedBody(l10n, parts),
    target: l10n == null ? item.payload : homeTarget,
    exact: exact,
    channelName: chrome.channelNames[item.kind] ?? '',
    snoozeLabel: chrome.snoozeLabel,
    done: l10n == null ? item.done : null,
    doneLabel: l10n != null
        ? l10n.allDone
        : item.done == null
        ? ''
        : chrome.doneLabel,
    parts: l10n == null ? const [] : parts,
  );
}

/// The real [NotificationSink]: schedules the reminders on the phone
/// through a [NotificationPlatform].
///
/// It keeps the last items of every group, so a change of [settings], of
/// [exact] or of the texts ([chrome]) re-plans everything without the
/// callers. Every change ends in one pass that compares what should wait
/// on the phone with what does ([NotificationPlatform.pending]) and only
/// schedules or cancels the difference. A group nobody synced since the app
/// started is left as it is, so reminders of a feature that has not loaded
/// yet survive a restart; that holds for its part of a joined notification
/// too, which is planned again with the parts that are known.
///
/// A reminder snoozed with "In 15 min" stays while its key is still in its
/// group (with its kind on), and goes when the occurrence is answered. A
/// joined one stays for the pets that are still waiting.
class LocalNotificationSink implements NotificationSink {
  LocalNotificationSink(
    this._platform, {
    this._settings = NotificationSettings.defaults,
    this._exact = false,
    this._chrome = const NotificationChrome(),
    this._now = DateTime.now,
    this.onSomethingToRemind,
  });

  final NotificationPlatform _platform;
  final DateTime Function() _now;

  /// Called whenever a group receives at least one reminder (before the
  /// settings are applied): the account has something to remind about.
  final VoidCallback? onSomethingToRemind;

  NotificationSettings _settings;
  bool _exact;
  NotificationChrome _chrome;
  final _groups = <String, List<PlannedNotification>>{};

  Future<void> _done = Future.value();
  Future<void>? _queued;

  NotificationSettings get settings => _settings;

  set settings(NotificationSettings value) {
    if (value == _settings) return;
    _settings = value;
    _reconcileSoon();
  }

  /// Whether Android lets WeGotPets ring exactly ("Alarms & reminders").
  bool get exact => _exact;

  set exact(bool value) {
    if (value == _exact) return;
    _exact = value;
    _reconcileSoon();
  }

  NotificationChrome get chrome => _chrome;

  set chrome(NotificationChrome value) {
    if (value == _chrome) return;
    _chrome = value;
    _reconcileSoon();
  }

  /// The groups synced since the app started, with their last items.
  Map<String, List<PlannedNotification>> get groups =>
      Map.unmodifiable(_groups);

  @override
  Future<void> syncGroup(String group, List<PlannedNotification> items) {
    _groups[group] = List.unmodifiable(items);
    if (items.isNotEmpty) onSomethingToRemind?.call();
    return _reconcileSoon();
  }

  /// Cancels every group that starts with [prefix] except those in [keep]
  /// (e.g. `health:` and the ids of the owner's pets), including groups
  /// scheduled before the app started.
  Future<void> retainGroups(String prefix, Set<String> keep) {
    return _run(() async {
      final pending = await _platform.pending();
      for (final (_, notification) in pending) {
        for (final group in notification?.groups ?? const <String>{}) {
          if (group.startsWith(prefix) && !keep.contains(group)) {
            _groups[group] = const [];
          }
        }
      }
      for (final group in [..._groups.keys]) {
        if (group.startsWith(prefix) && !keep.contains(group)) {
          _groups[group] = const [];
        }
      }
      await _reconcile();
    });
  }

  /// Cancels everything (sign-out) and forgets every group.
  Future<void> cancelAll() {
    return _run(() async {
      _groups.clear();
      await _platform.cancelAll();
    });
  }

  /// Plans again soon, once for any number of changes made meanwhile.
  Future<void> _reconcileSoon() => _queued ??= _run(() {
    _queued = null;
    return _reconcile();
  });

  Future<void> _run(Future<void> Function() task) {
    final next = _done.then((_) => task()).catchError((Object error) {
      debugPrint('WeGotPets: could not schedule the reminders: $error');
    });
    _done = next;
    return next;
  }

  Future<void> _reconcile() async {
    final settings = _settings;
    final pending = await _platform.pending();
    bool known(String group) => _groups.containsKey(group);
    final wanted = notificationsToSchedule(
      groups: _groups,
      // A joined notification that has to be planned again keeps the pets
      // whose own plan has not loaded yet.
      carried: [
        for (final (_, notification) in pending)
          if (notification != null &&
              !notification.snoozed &&
              notification.groups.any(known))
            for (final part in notification.parts)
              if (!known(part.group)) part,
      ],
      settings: settings,
      now: _now(),
      exact: _exact,
      chrome: _chrome,
      total: _platform.maxPending,
    );
    final wantedById = {for (final n in wanted) n.id: n};
    final liveKeys = {
      for (final MapEntry(key: group, value: items) in _groups.entries)
        group: {
          for (final item in items)
            if (settings.allows(item.kind)) item.key,
        },
    };

    final waiting = <int, ScheduledNotification>{};
    for (final (id, notification) in pending) {
      if (notification == null) {
        await _platform.cancel(id);
        continue;
      }
      if (!notification.groups.any(known)) continue;
      if (notification.snoozed && notification.parts.isNotEmpty) {
        await _refreshSnoozed(id, notification, [
          for (final part in notification.parts)
            if (liveKeys[part.group]?.contains(part.item.key) ?? true) part,
        ]);
      } else if (notification.snoozed) {
        if (!liveKeys[notification.group]!.contains(notification.key)) {
          await _platform.cancel(id);
        }
      } else if (!wantedById.containsKey(id)) {
        await _platform.cancel(id);
      } else {
        waiting[id] = notification;
      }
    }
    for (final notification in wanted) {
      if (waiting[notification.id]?.encode() == notification.encode()) continue;
      await _platform.schedule(notification);
    }
  }

  /// A joined reminder waiting its 15 minutes, now that only [left] of its
  /// pets still wait: gone without any, else for those alone.
  Future<void> _refreshSnoozed(
    int id,
    ScheduledNotification notification,
    List<JoinedPart> left,
  ) async {
    if (left.length == notification.parts.length) return;
    await _platform.cancel(id);
    if (left.isEmpty) return;
    await _platform.schedule(
      _scheduled(
        left,
        chrome: _chrome,
        exact: notification.exact,
      ).copyWith(at: notification.at, snoozed: true),
    );
  }
}
