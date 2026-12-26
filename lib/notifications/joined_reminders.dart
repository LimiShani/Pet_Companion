import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../l10n/l10n.dart';
import '../services/pet_records/state/schedule_logic.dart' show sameRoutineName;
import 'notification_done.dart';
import 'notification_sink.dart';

/// The same meal or walk of several pets rings once: "Dinner for Soya and
/// Kelly" instead of two notifications within half an hour.
///
/// Every pet keeps reminders of its own (its group in the sink, its keys,
/// what "Done" records): they are only put together in the last step
/// before the phone, and a joined notification carries its [JoinedPart]s,
/// so it can be taken apart again when one pet's plan changes.

/// How early a pet's reminder may ring because it joins the one of another
/// pet. The text then names its own time.
const joinWindow = Duration(minutes: 30);

/// One pet's reminder inside a joined notification.
@immutable
class JoinedPart {
  const JoinedPart(this.group, this.item);

  /// The sink's group of the reminder: the pet's.
  final String group;
  final PlannedNotification item;

  Map<String, Object> toJson() => {
    'g': group,
    'k': item.key,
    'a': item.at.millisecondsSinceEpoch,
    't': item.title,
    'b': item.body,
    'p': ?item.payload,
    if (item.done != null) 'd': item.done!.toJson(),
    if (item.join != null) 'e': item.join!.pet,
    if (item.join != null) 'r': item.join!.routine,
  };

  /// The part in [json] of a notification of [kind], or `null` when it is
  /// not one of [toJson]'s.
  static JoinedPart? fromJson(Object? json, NotificationKind kind) {
    if (json is! Map) return null;
    final group = json['g'];
    final key = json['k'];
    final at = json['a'];
    final pet = json['e'];
    final routine = json['r'];
    if (group is! String || key is! String || at is! int) return null;
    return JoinedPart(
      group,
      PlannedNotification(
        key: key,
        kind: kind,
        at: DateTime.fromMillisecondsSinceEpoch(at),
        title: json['t'] as String? ?? '',
        body: json['b'] as String? ?? '',
        payload: json['p'] as String?,
        done: CareDone.fromJson(json['d']),
        join: pet is String && routine is String
            ? JoinAs(pet: pet, routine: routine)
            : null,
      ),
    );
  }
}

/// [reminders] in the sets that ring as one, soonest first; most sets hold
/// a single reminder.
///
/// A set is the same meal or walk ([sameRoutineName]) of different pets,
/// none more than [joinWindow] after the first, which is when it rings.
/// A medicine never joins ([PlannedNotification.join] is `null`): each
/// dose rings alone, at its own time.
List<List<JoinedPart>> joinReminders(Iterable<JoinedPart> reminders) {
  final sorted = reminders.indexed.toList()
    ..sort((a, b) {
      final byTime = a.$2.item.at.compareTo(b.$2.item.at);
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
  final taken = <int>{};
  final result = <List<JoinedPart>>[];
  for (var i = 0; i < sorted.length; i++) {
    if (!taken.add(i)) continue;
    final first = sorted[i].$2;
    final set = [first];
    result.add(set);
    final join = first.item.join;
    if (join == null) continue;
    final last = first.item.at.add(joinWindow);
    for (var j = i + 1; j < sorted.length; j++) {
      final other = sorted[j].$2;
      if (other.item.at.isAfter(last)) break;
      if (taken.contains(j) ||
          other.item.kind != first.item.kind ||
          other.item.join == null ||
          !sameRoutineName(other.item.join!.routine, join.routine) ||
          set.any((part) => part.group == other.group)) {
        continue;
      }
      taken.add(j);
      set.add(other);
    }
  }
  return result;
}

/// "Dinner for Soya, Mimi and Kelly". [parts] has at least two.
String joinedTitle(NotificationsL10n l10n, List<JoinedPart> parts) {
  final pets = [for (final part in parts) part.item.join!.pet];
  return l10n.joinedTitle(
    parts.first.item.join!.routine,
    pets.take(pets.length - 1).join(', '),
    pets.last,
  );
}

/// "Kelly's is at 19:30": the own time of every pet whose reminder joined
/// an earlier one.
String joinedBody(NotificationsL10n l10n, List<JoinedPart> parts) {
  final ringsAt = parts.first.item.at;
  final time = DateFormat('HH:mm');
  final later = [
    for (final part in parts)
      if (part.item.at.isAfter(ringsAt))
        l10n.joinedLater(part.item.join!.pet, time.format(part.item.at)),
  ];
  return later.isEmpty ? l10n.joinedNow : later.join(' · ');
}
