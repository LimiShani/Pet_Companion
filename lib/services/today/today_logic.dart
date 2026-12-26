import '../../models/pet.dart';
import '../budget/state/basket_logic.dart';
import '../care/data/care_models.dart';
import '../firstdays/state/first_days_logic.dart';
import '../household/data/household_models.dart';
import '../pet_records/data/health_models.dart';
import '../pet_records/state/schedule_logic.dart';
import '../pets/state/pet_completeness.dart';

/// What a row of Home's Today list is about. The order of the values is
/// the order of the undated rows.
enum TodayKind {
  /// A planned meal (a feeding routine).
  meal,

  /// A planned walk, or play for a pet that does not go for walks.
  walk,

  /// Any other care routine: grooming, cleaning, the litter box...
  routine,

  /// A medicine reminder.
  dose,

  /// A basket product that runs out soon (or already did).
  runsOut,

  /// The next step of a pet's first 30 days.
  firstDays,

  /// A pet whose essentials are still missing.
  essentials,
}

/// A done row can be ticked off again for this long after it was logged.
const todayUndoWindow = Duration(hours: 1);

/// How many rows still to do the Today card shows before it folds the rest.
const todayOpenRows = 4;

/// A dose due within this long is shown whatever else is on the list.
const todayDoseAhead = Duration(hours: 1);

/// The same meal, walk or routine of several pets shares a row when none of
/// them is more than this long after the first.
const todayMergeWindow = Duration(hours: 1);

/// A tick on a walk records this many minutes: a plan item has no length,
/// and this is what the walk sheet starts on.
const todayWalkMinutes = 30;

/// One row of the Today list.
class TodayItem {
  const TodayItem({
    required this.id,
    required this.kind,
    required this.petId,
    this.title = '',
    this.time,
    this.entry,
    this.doneBy,
    this.doneByMe = true,
    this.portionGrams,
    this.portionCalories,
    this.line,
    this.firstDays,
    this.essentials,
    this.members = const [],
  });

  /// One row for the same thing of several pets ([mergeToday]): [members]
  /// by time, one per pet, at least two.
  factory TodayItem.merged(List<TodayItem> members) {
    final first = members.first;
    // Who answered last speaks for the row once it is all done.
    final last = members.reduce(
      (a, b) => (b.doneAt ?? b.time!).isBefore(a.doneAt ?? a.time!) ? a : b,
    );
    return TodayItem(
      id: 'pets:${([for (final m in members) m.id]..sort()).join('+')}',
      kind: first.kind,
      petId: first.petId,
      title: first.title,
      time: first.time,
      entry: first.entry,
      doneBy: last.doneBy,
      doneByMe: last.doneByMe,
      members: members,
    );
  }

  /// Unique within the day (also the row's key).
  final String id;
  final TodayKind kind;

  /// The pet it is for (the first one of a merged row); empty for a basket
  /// product of the whole home.
  final String petId;

  /// The plan item's or the product's name, as the owner typed it. Empty
  /// for the first days and the essentials rows, which word themselves.
  final String title;

  /// When it is due today; `null` for the undated rows (runs out, first
  /// days, essentials).
  final DateTime? time;

  /// Today's occurrence of a meal, walk, routine or medicine reminder, with
  /// its answer once there is one.
  final ScheduleEntry? entry;

  /// Who answered it, when that was somebody else: their name (empty when
  /// unknown). `null` when it was the signed-in account, or not answered.
  final String? doneBy;

  /// The answer was the signed-in account's.
  final bool doneByMe;

  /// What a tick on a meal logs: the usual portion and its calories.
  final double? portionGrams;
  final int? portionCalories;

  final BasketLine? line;
  final FirstDaysView? firstDays;
  final PetCompleteness? essentials;

  /// The rows a merged row stands for, one per pet; empty for a row of its
  /// own.
  final List<TodayItem> members;

  bool get isMerged => members.isNotEmpty;

  /// The pets it is for, in the order the row names them.
  List<String> get petIds =>
      isMerged ? [for (final member in members) member.petId] : [petId];

  /// When the last pet of a merged row is due; [time] for any other.
  DateTime? get lastTime => isMerged ? members.last.time : time;

  CareLog? get log => entry?.log;

  /// A row with a tick (a meal, walk, routine or dose); the others only
  /// open a page.
  bool get isTickable => entry != null;
  bool get isDated => time != null;
  bool get isDone =>
      isMerged ? members.every((member) => member.isDone) : log != null;

  /// Answered, but not as done ("Not eaten", "Not given").
  bool get isSkipped => isMerged
      ? members.every((member) => member.isSkipped)
      : log != null && log!.status != CareLogStatus.done;

  /// When it was done (or answered).
  DateTime? get doneAt {
    if (!isMerged) return log?.doneAt ?? log?.loggedAt;
    DateTime? latest;
    for (final member in members) {
      final at = member.doneAt;
      if (at != null && (latest == null || at.isAfter(latest))) latest = at;
    }
    return latest;
  }

  bool isOverdue(DateTime now) =>
      !isDone && time != null && time!.isBefore(now);

  /// A tick on the done row takes the answer back: only the account's own
  /// answer, and only within [todayUndoWindow] of logging it. A merged row
  /// takes back all of its answers or none.
  bool canUndo(DateTime now) {
    if (isMerged) return members.every((member) => member.canUndo(now));
    final logged = log?.loggedAt;
    if (logged == null || !doneByMe) return false;
    return now.difference(logged) < todayUndoWindow;
  }
}

/// How many of today's tickable rows are answered, of how many.
({int done, int total}) todayProgress(Iterable<TodayItem> items) {
  var done = 0;
  var total = 0;
  for (final item in items) {
    if (!item.isTickable) continue;
    total++;
    if (item.isDone) done++;
  }
  return (done: done, total: total);
}

/// [items] with the same meal, walk or routine of several pets put into one
/// row: the same kind and the same name ([sameRoutineName]), each at most
/// [todayMergeWindow] after the first. What is answered keeps a row of its
/// own, with its own time and who did it.
///
/// A dose never merges, even of the same medicine: a tick on it must say
/// which pet got it. [together] are the ids of a merged row that is being
/// answered: they stay one row whatever has been saved of it so far.
List<TodayItem> mergeToday(
  List<TodayItem> items, {
  List<String> together = const [],
}) {
  bool same(TodayItem a, TodayItem b) =>
      a.kind == b.kind &&
      a.entry!.item.kind == b.entry!.item.kind &&
      sameRoutineName(a.title, b.title);

  final held = together.length < 2
      ? const <TodayItem>[]
      : ([
          for (final item in items)
            if (together.contains(item.id)) item,
        ]..sort(
          (a, b) => together.indexOf(a.id).compareTo(together.indexOf(b.id)),
        ));
  final taken = <String>{};
  if (held.length > 1) taken.addAll([for (final item in held) item.id]);
  final result = <TodayItem>[];
  var heldShown = false;
  for (final (i, item) in items.indexed) {
    if (held.length > 1 && !heldShown && together.contains(item.id)) {
      heldShown = true;
      result.add(TodayItem.merged(held));
      continue;
    }
    if (taken.contains(item.id)) continue;
    final merges =
        !item.isDone &&
        item.isDated &&
        (item.kind == TodayKind.meal ||
            item.kind == TodayKind.walk ||
            item.kind == TodayKind.routine);
    if (!merges) {
      result.add(item);
      continue;
    }
    final last = item.time!.add(todayMergeWindow);
    final members = [item];
    for (final other in items.skip(i + 1)) {
      if (other.isDone ||
          !other.isDated ||
          taken.contains(other.id) ||
          !same(item, other) ||
          other.time!.isAfter(last) ||
          members.any((member) => member.petId == other.petId)) {
        continue;
      }
      members.add(other);
      taken.add(other.id);
    }
    result.add(members.length == 1 ? item : TodayItem.merged(members));
  }
  return result;
}

/// The lines the Today card folds rows into, in the order they are shown.
enum TodayFold {
  /// Still to do, from earlier today.
  earlier,

  /// Still to do, later today.
  later,

  /// The undated rows: runs out, first days, essentials.
  notices,

  /// Answered.
  done,
}

/// What the Today card shows of the day, and what it folds away.
class TodayLayout {
  const TodayLayout({required this.open, required this.folds, this.justDone});

  /// The rows still to do that are always in view, by time.
  final List<TodayItem> open;

  /// What each line holds: the rows it opens to. A single row is not worth
  /// folding, so a list here may have one row, which is shown as itself.
  final Map<TodayFold, List<TodayItem>> folds;

  /// The row answered last while the card was on screen: it stays in view
  /// under the done line, so a slip can be taken back where it happened.
  final TodayItem? justDone;
}

/// Splits [items] (in the list's order) into what the card shows and what
/// it folds, so that a busy day is as short as a quiet one.
///
/// Up to [todayOpenRows] rows still to do stay in view. A dose that is due,
/// or will be within [todayDoseAhead], always does, even past that number:
/// a medicine is never folded away while it waits. The rows nearest to
/// [now] take the places left. [justDone] is what was answered last, if
/// anything: the id of one row, or those of a merged one.
///
/// Rows of several pets are merged first ([mergeToday]), so "Dinner" for
/// three pets takes one place.
TodayLayout todayLayout(
  Iterable<TodayItem> items,
  DateTime now, {
  List<String> justDone = const [],
}) {
  final open = <TodayItem>[];
  final notices = <TodayItem>[];
  final done = <TodayItem>[];
  TodayItem? last;
  for (final item in mergeToday(items.toList(), together: justDone)) {
    if (item.isDone) {
      if (item.isMerged || justDone.contains(item.id)) {
        last = item;
      } else {
        done.add(item);
      }
    } else {
      (item.isDated ? open : notices).add(item);
    }
  }

  // A merged row that is half saved comes from among the done ones.
  final byTime = open.indexed.toList()
    ..sort((a, b) {
      final c = a.$2.time!.compareTo(b.$2.time!);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  open.setAll(0, [for (final (_, item) in byTime) item]);

  final doseLimit = now.add(todayDoseAhead);
  final shown = {
    for (final item in open)
      if (item.kind == TodayKind.dose && !item.time!.isAfter(doseLimit))
        item.id,
  };
  Duration away(TodayItem item) => item.time!.difference(now).abs();
  final others =
      [
        for (final item in open)
          if (!shown.contains(item.id)) item,
      ].asMap().entries.toList()..sort((a, b) {
        final byDistance = away(a.value).compareTo(away(b.value));
        return byDistance != 0 ? byDistance : a.key.compareTo(b.key);
      });
  for (final entry in others) {
    if (shown.length >= todayOpenRows) break;
    shown.add(entry.value.id);
  }

  List<TodayItem> hidden({required bool earlier}) => [
    for (final item in open)
      if (!shown.contains(item.id) && item.time!.isBefore(now) == earlier) item,
  ];
  // A line that opens to one row takes the room of that row.
  for (final earlier in [true, false]) {
    final rows = hidden(earlier: earlier);
    if (rows.length == 1) shown.add(rows.single.id);
  }
  return TodayLayout(
    open: [
      for (final item in open)
        if (shown.contains(item.id)) item,
    ],
    folds: {
      TodayFold.earlier: hidden(earlier: true),
      TodayFold.later: hidden(earlier: false),
      TodayFold.notices: notices,
      TodayFold.done: done,
    },
    justDone: last,
  );
}

/// The row a fold line names under its count: the first dose, so that a
/// medicine is in sight even while it is folded, else the first row; the
/// last one answered for what is done.
TodayItem todayFoldPreview(TodayFold fold, List<TodayItem> items) {
  if (fold == TodayFold.done) {
    return items.reduce(
      (a, b) => (b.doneAt ?? b.time!).isBefore(a.doneAt ?? a.time!) ? a : b,
    );
  }
  for (final item in items) {
    if (item.kind == TodayKind.dose) return item;
  }
  return items.first;
}

/// Who answered [log]: `(null, true)` for the signed-in account [me] (and
/// for a log that names no account: stored before households, or on a
/// backend without them), else the member's name as the household knows it
/// now, or the name stored with the log.
(String?, bool) todayWhoDid(
  CareLog log,
  String? me,
  List<HouseholdMember> carers,
) {
  final by = log.loggedBy;
  if (by == null || by == me) return (null, true);
  for (final member in carers) {
    if (member.userId == by && member.name.trim().isNotEmpty) {
      return (member.name.trim(), false);
    }
  }
  return (log.loggedByName.trim(), false);
}

TodayKind _kindOf(CarePlanItem item) {
  if (item.isMedication) return TodayKind.dose;
  return switch (item.kind) {
    CareKind.feeding => TodayKind.meal,
    CareKind.walk => TodayKind.walk,
    _ => TodayKind.routine,
  };
}

/// Today's rows for every pet in [pets], in the order of the list.
///
/// [plans] holds each pet's care plan (meals, walks, routines and
/// medicine reminders); [settings] its food, for what a meal tick logs.
/// [low] is the basket's running-low products, [firstDays] each pet's
/// first 30 days, [essentials] what each pet's profile is missing; any of
/// them may lack a pet that is still loading or not allowed.
List<TodayItem> todayItems({
  required List<Pet> pets,
  required Map<String, CarePlan> plans,
  required DateTime now,
  Map<String, CareSettings> settings = const {},
  List<BasketLine> low = const [],
  Map<String, FirstDaysView?> firstDays = const {},
  Map<String, PetCompleteness> essentials = const {},
  String? me,
  Map<String, List<HouseholdMember>> carers = const {},
}) {
  final ids = {for (final pet in pets) pet.id};
  final items = <TodayItem>[];
  for (final pet in pets) {
    final plan = plans[pet.id];
    if (plan == null) continue;
    final food = settings[pet.id];
    for (final entry in entriesOn(plan, now)) {
      final kind = _kindOf(entry.item);
      final log = entry.log;
      final (doneBy, byMe) = log == null
          ? (null, true)
          : todayWhoDid(log, me, carers[pet.id] ?? const []);
      final grams = kind == TodayKind.meal ? food?.portionGrams : null;
      items.add(
        TodayItem(
          id: '${pet.id}:${entry.item.id}',
          kind: kind,
          petId: pet.id,
          title: entry.item.title,
          time: entry.due,
          entry: entry,
          doneBy: doneBy,
          doneByMe: byMe,
          portionGrams: grams,
          portionCalories: grams == null ? null : food?.caloriesOf(grams),
        ),
      );
    }
  }
  for (final line in low) {
    final petId = line.item.petId;
    if (petId.isNotEmpty && !ids.contains(petId)) continue;
    items.add(
      TodayItem(
        id: 'basket:${line.item.id}',
        kind: TodayKind.runsOut,
        petId: petId,
        title: line.item.name,
        line: line,
      ),
    );
  }
  for (final pet in pets) {
    final view = firstDays[pet.id];
    if (view != null && view.isRunning && view.next != null) {
      items.add(
        TodayItem(
          id: 'firstdays:${pet.id}',
          kind: TodayKind.firstDays,
          petId: pet.id,
          firstDays: view,
        ),
      );
    }
    final info = essentials[pet.id];
    if (info != null && info.shouldRemind && info.next != null) {
      items.add(
        TodayItem(
          id: 'essentials:${pet.id}',
          kind: TodayKind.essentials,
          petId: pet.id,
          essentials: info,
        ),
      );
    }
  }
  return orderToday(items, petOrder: [for (final pet in pets) pet.id]);
}

/// [items] in the order of the list: what is still to do and has a time,
/// earliest first (so whatever is overdue comes first); then the undated
/// rows (runs out, first days, essentials); then what is done, by time.
/// Ties go by the pets' order ([petOrder]) and then by title.
List<TodayItem> orderToday(
  Iterable<TodayItem> items, {
  List<String> petOrder = const [],
}) {
  int group(TodayItem item) => item.isDone
      ? 2
      : item.isDated
      ? 0
      : 1;
  int petIndex(TodayItem item) {
    final i = petOrder.indexOf(item.petId);
    return i < 0 ? petOrder.length : i;
  }

  int compare(TodayItem a, TodayItem b) {
    final byGroup = group(a).compareTo(group(b));
    if (byGroup != 0) return byGroup;
    final at = a.time;
    final bt = b.time;
    if (at != null && bt != null) {
      final byTime = at.compareTo(bt);
      if (byTime != 0) return byTime;
    } else if (at != null || bt != null) {
      return at == null ? 1 : -1;
    } else {
      final byKind = a.kind.index.compareTo(b.kind.index);
      if (byKind != 0) return byKind;
      final days = (a.line?.daysLeft ?? 0).compareTo(b.line?.daysLeft ?? 0);
      if (days != 0) return days;
    }
    final byPet = petIndex(a).compareTo(petIndex(b));
    if (byPet != 0) return byPet;
    final byTitle = a.title.compareTo(b.title);
    return byTitle != 0 ? byTitle : a.id.compareTo(b.id);
  }

  // A stable sort: equal rows keep the order they came in.
  final indexed = items.toList().asMap().entries.toList()
    ..sort((a, b) {
      final c = compare(a.value, b.value);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
  return [for (final e in indexed) e.value];
}
