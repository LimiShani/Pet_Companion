import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart' show Bidi;

import '../../l10n/l10n.dart';
import '../../models/pet.dart';
import '../../notifications/notification_done.dart';
import '../../notifications/reminder_planner.dart' show healthGroupOf;
import '../../services/pet_records/data/health_models.dart' show dateOnly;
import '../../services/today/today_providers.dart';

/// The Android home screen widget "Today": what it shows, worked out by
/// the app and handed to the widget as one JSON text.
///
/// The widget (`TodayWidgetProvider.kt`) only draws what it is given: the
/// texts arrive already worded in the app's language, the times already
/// formatted. The two things it decides itself, because they change with
/// the clock while the app is closed, are which planned rows are late
/// (shown in coral) and which meal the "Fed" button feeds
/// ([TodayWidgetSnapshot.fedTarget] here, mirrored in Kotlin).

/// The most rows the snapshot carries; the widget shows as many as fit.
const todayWidgetMaxRows = 6;

/// How long before a meal's time "Fed" offers it: a breakfast at 08:00 can
/// be ticked from 07:00, not the evening before.
const todayWidgetFedLead = Duration(hours: 1);

/// What the widget shows as a whole.
enum TodayWidgetState {
  /// The day's rows.
  ok,

  /// Signed in, nothing to tick today ([TodayWidgetSnapshot.message]).
  empty,

  /// Nobody is signed in ([TodayWidgetSnapshot.message]).
  signedOut,
}

/// Where a row stands.
enum TodayWidgetStatus { todo, done, skipped }

/// One row of the widget: a meal, walk, routine or medicine dose of today.
@immutable
class TodayWidgetRow {
  const TodayWidgetRow({
    required this.key,
    required this.kind,
    required this.title,
    required this.line,
    required this.at,
    required this.status,
    this.done,
    this.fedLabel = '',
  });

  /// The row's id in the Today list (`<petId>:<itemId>`).
  final String key;
  final TodayKind kind;

  /// The plan item's name, with its pet's when the account has several.
  final String title;

  /// Beside the title: the planned time, or when it was done and by whom.
  final String line;

  /// When it is due, on the phone's clock.
  final DateTime at;
  final TodayWidgetStatus status;

  /// What "Fed" records: set only on a meal still to do.
  final CareDone? done;

  /// The "Fed" button's text for this meal ("Fed", "Fed · Kelly").
  final String fedLabel;

  bool get canFeed => status == TodayWidgetStatus.todo && done != null;

  TodayWidgetRow copyWith({String? line, TodayWidgetStatus? status}) =>
      TodayWidgetRow(
        key: key,
        kind: kind,
        title: title,
        line: line ?? this.line,
        at: at,
        status: status ?? this.status,
        done: status == null || status == TodayWidgetStatus.todo ? done : null,
        fedLabel: fedLabel,
      );

  Map<String, Object> toJson() => {
    'key': key,
    'kind': kind.name,
    'title': title,
    'line': line,
    'at': at.millisecondsSinceEpoch,
    'status': status.name,
    if (done != null) 'done': done!.toJson(),
    if (fedLabel.isNotEmpty) 'fed': fedLabel,
  };

  static TodayWidgetRow? fromJson(Object? json) {
    if (json is! Map) return null;
    final key = json['key'];
    final kind = TodayKind.values.where((k) => k.name == json['kind']);
    final status = TodayWidgetStatus.values.where(
      (s) => s.name == json['status'],
    );
    final at = json['at'];
    if (key is! String || kind.isEmpty || status.isEmpty || at is! int) {
      return null;
    }
    return TodayWidgetRow(
      key: key,
      kind: kind.first,
      title: json['title'] as String? ?? '',
      line: json['line'] as String? ?? '',
      at: DateTime.fromMillisecondsSinceEpoch(at),
      status: status.first,
      done: CareDone.fromJson(json['done']),
      fedLabel: json['fed'] as String? ?? '',
    );
  }
}

/// Everything the widget shows, for one day.
@immutable
class TodayWidgetSnapshot {
  const TodayWidgetSnapshot({
    required this.state,
    required this.until,
    required this.staleText,
    this.title = '',
    this.summaries = const [],
    this.doneCount = 0,
    this.message = '',
    this.rows = const [],
    this.doneLine = '',
    this.rtl = false,
  });

  /// Nobody is signed in: the widget says so until somebody is.
  factory TodayWidgetSnapshot.signedOut(TodayL10n words) => TodayWidgetSnapshot(
    state: TodayWidgetState.signedOut,
    // Not tied to a day.
    until: DateTime.utc(9999),
    staleText: words.widgetOpenApp,
    message: words.widgetSignedOut,
    rtl: _rtl(words),
  );

  final TodayWidgetState state;

  /// The end of the day the snapshot is for (the next midnight): from
  /// then on the widget shows [staleText] until the app runs again.
  final DateTime until;
  final String staleText;

  /// "Today" (or "Today · Kelly" for an account with one pet).
  final String title;

  /// The line under the title for each number of done rows, from none to
  /// all: "15.12 · 2 of 4 done", ..., "All done for today". "Fed" moves
  /// the widget along it without the app.
  final List<String> summaries;
  final int doneCount;

  /// For [TodayWidgetState.empty] and [TodayWidgetState.signedOut].
  final String message;
  final List<TodayWidgetRow> rows;

  /// A row ticked from the widget: "{time} · you", worded by the app.
  final String doneLine;

  /// The app's language reads right to left: the widget is laid out that
  /// way whatever the phone's own language.
  final bool rtl;

  String get summary {
    if (summaries.isEmpty) return '';
    return summaries[doneCount.clamp(0, summaries.length - 1)];
  }

  /// The meal "Fed" records at [now]: the earliest meal still to do that
  /// is due within [todayWidgetFedLead], or late. `null` hides the button.
  TodayWidgetRow? fedTarget(DateTime now) {
    TodayWidgetRow? best;
    if (state != TodayWidgetState.ok || !now.isBefore(until)) return null;
    for (final row in rows) {
      if (!row.canFeed) continue;
      if (row.at.subtract(todayWidgetFedLead).isAfter(now)) continue;
      if (best == null || row.at.isBefore(best.at)) best = row;
    }
    return best;
  }

  /// When the widget should be drawn again without the app: when a row
  /// becomes late, when a meal comes within reach of "Fed", and at
  /// midnight, when the list goes stale.
  List<DateTime> refreshTimes(DateTime now) {
    final times = <DateTime>{};
    if (state == TodayWidgetState.ok) {
      for (final row in rows) {
        if (row.status != TodayWidgetStatus.todo) continue;
        times.add(row.at.add(const Duration(minutes: 1)));
        if (row.canFeed) times.add(row.at.subtract(todayWidgetFedLead));
      }
    }
    if (until.year < 9999) times.add(until.add(const Duration(seconds: 1)));
    return [
      for (final t in times.toList()..sort())
        if (t.isAfter(now)) t,
    ];
  }

  /// "Fed" pressed on the row [key] at [now]: what to record (as a
  /// reminder's "Done" would), and the widget with that meal done. `null`
  /// when the row is gone or no longer to do.
  ({DoneAction action, TodayWidgetSnapshot snapshot})? fed(
    String key,
    DateTime now,
  ) {
    final index = rows.indexWhere((row) => row.key == key);
    if (index < 0) return null;
    final row = rows[index];
    final done = row.done;
    if (!row.canFeed || done == null) return null;
    final h = now.hour.toString().padLeft(2, '0');
    final m = now.minute.toString().padLeft(2, '0');
    final ticked = row.copyWith(
      status: TodayWidgetStatus.done,
      line: doneLine.replaceAll(todayWidgetTimeSlot, '$h:$m'),
    );
    return (
      action: DoneAction(
        done: done,
        actedAt: now,
        // The meal's reminder, so the app takes it off the phone once it
        // records the meal (see ReminderPlanner for the key).
        group: healthGroupOf(done.petId),
        key: 'item:${done.itemId}@${_dayKey(row.at)}',
      ),
      snapshot: TodayWidgetSnapshot(
        state: state,
        until: until,
        staleText: staleText,
        title: title,
        summaries: summaries,
        doneCount: doneCount + 1,
        message: message,
        rows: [...rows]..[index] = ticked,
        doneLine: doneLine,
        rtl: rtl,
      ),
    );
  }

  Map<String, Object> toJson() => {
    'v': 1,
    'state': state.name,
    'until': until.millisecondsSinceEpoch,
    'stale': staleText,
    'title': title,
    'summary': summary,
    'summaries': summaries,
    'doneCount': doneCount,
    'message': message,
    'doneLine': doneLine,
    'rtl': rtl,
    'rows': [for (final row in rows) row.toJson()],
  };

  String encode() => jsonEncode(toJson());

  static TodayWidgetSnapshot? decode(String? text) {
    if (text == null || text.isEmpty) return null;
    try {
      final json = jsonDecode(text);
      if (json is! Map || json['v'] != 1) return null;
      final state = TodayWidgetState.values.where(
        (s) => s.name == json['state'],
      );
      final until = json['until'];
      if (state.isEmpty || until is! int) return null;
      final rows = json['rows'];
      final summaries = json['summaries'];
      return TodayWidgetSnapshot(
        state: state.first,
        until: DateTime.fromMillisecondsSinceEpoch(until),
        staleText: json['stale'] as String? ?? '',
        title: json['title'] as String? ?? '',
        summaries: [
          if (summaries is List)
            for (final s in summaries)
              if (s is String) s,
        ],
        doneCount: json['doneCount'] as int? ?? 0,
        message: json['message'] as String? ?? '',
        doneLine: json['doneLine'] as String? ?? '',
        rtl: json['rtl'] == true,
        rows: [
          if (rows is List)
            for (final r in rows) ?TodayWidgetRow.fromJson(r),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

/// Where the time goes in [TodayWidgetSnapshot.doneLine].
const todayWidgetTimeSlot = '{time}';

/// The widget for [day], the app's Today list, worded with [words] and
/// [format]; [fed] is the feeding card's "Fed".
///
/// Only the rows with a tick (meals, walks, routines, medicine doses) are
/// shown: a product running low or the first days' next step needs the
/// app anyway. [realNow] is the phone's clock: in the demo the sample
/// data lives on another day, and the widget follows the phone.
TodayWidgetSnapshot todayWidgetSnapshot({
  required TodayDay day,
  required List<Pet> pets,
  required DateTime realNow,
  required TodayL10n words,
  required String fed,
  required AppFormat format,
}) {
  final names = {for (final pet in pets) pet.id: pet.name.trim()};
  final several = day.petCount > 1;
  // How many days the sample data is behind the phone (0 for an account).
  final shift = dateOnly(realNow).difference(dateOnly(day.now)).inDays;
  final today = dateOnly(realNow);
  final until = DateTime(today.year, today.month, today.day + 1);

  String withPet(String text, String petId) {
    final name = names[petId] ?? '';
    return several && name.isNotEmpty ? words.withPet(text, name) : text;
  }

  final tickable = [
    for (final item in day.items)
      if (item.isTickable && item.time != null) item,
  ];
  if (tickable.isEmpty) {
    return TodayWidgetSnapshot(
      state: TodayWidgetState.empty,
      until: until,
      staleText: words.widgetOpenApp,
      title: _title(words, pets, several),
      message: words.empty,
      rtl: _rtl(words),
    );
  }

  final rows = <TodayWidgetRow>[];
  for (final item in tickable.take(todayWidgetMaxRows)) {
    final due = item.time!;
    final at = DateTime(
      due.year,
      due.month,
      due.day + shift,
      due.hour,
      due.minute,
    );
    final doneAt = item.doneAt;
    final who = item.doneBy ?? words.you;
    final status = !item.isDone
        ? TodayWidgetStatus.todo
        : item.isSkipped
        ? TodayWidgetStatus.skipped
        : TodayWidgetStatus.done;
    final when = format.time(doneAt ?? due);
    final line = switch (status) {
      TodayWidgetStatus.todo => format.time(due),
      TodayWidgetStatus.done => words.doneBy(when, who),
      TodayWidgetStatus.skipped => words.notDoneBy(when, who),
    };
    final entry = item.entry!;
    final feeds = item.kind == TodayKind.meal && !item.isDone;
    rows.add(
      TodayWidgetRow(
        key: item.id,
        kind: item.kind,
        title: withPet(item.title, item.petId),
        line: line,
        at: at,
        status: status,
        done: feeds
            ? CareDone(
                petId: item.petId,
                itemId: entry.item.id,
                kind: CareDoneKind.meal,
                dueOn: dateOnly(due),
                dueMinutes: due.hour * 60 + due.minute,
                shiftDays: shift,
              )
            : null,
        fedLabel: feeds ? withPet(fed, item.petId) : '',
      ),
    );
  }

  final progress = todayProgress(tickable);
  final dayLabel = format.dayMonth(realNow);
  return TodayWidgetSnapshot(
    state: TodayWidgetState.ok,
    until: until,
    staleText: words.widgetOpenApp,
    title: _title(words, pets, several),
    summaries: [
      for (var done = 0; done <= progress.total; done++)
        done >= progress.total
            ? words.allDone
            : words.headerDone(dayLabel, done, progress.total),
    ],
    doneCount: progress.done,
    rows: rows,
    doneLine: words.doneBy(todayWidgetTimeSlot, words.you),
    rtl: _rtl(words),
  );
}

bool _rtl(TodayL10n words) => Bidi.isRtlLanguage(words.localeName);

String _title(TodayL10n words, List<Pet> pets, bool several) {
  final only = pets.length == 1 ? pets.first.name.trim() : '';
  return several || only.isEmpty ? words.title : words.withPet(words.title, only);
}

String _dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
