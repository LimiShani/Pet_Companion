import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../access/access_provider.dart';
import '../../l10n/l10n.dart';
import '../../models/pet.dart';
import '../../platform/feature_ui.dart';
import '../../presentation/care_widgets.dart' show CarePillButton;
import '../../presentation/dashboard_card.dart' show CardTitleRow;
import '../../presentation/first_days_words.dart';
import '../../presentation/health_strings.dart';
import '../../presentation/schedule/routine_form_screen.dart';
import '../../services/budget/state/budget_providers.dart';
import '../../services/care/data/care_models.dart';
import '../../services/care/state/care_logic.dart';
import '../../services/pet_records/data/health_models.dart';
import '../../services/pet_records/state/health_providers.dart';
import '../../services/today/today_providers.dart';
import '../../state/pets_provider.dart';
import '../../theme/app_area.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/area_disc.dart';
import '../../widgets/pop_scale.dart';
import 'all_done_moment.dart';

/// Home's "Today" card, right under the hero: the day of every pet in one
/// list (meals, walks, routines, doses; the basket products running low,
/// the first 30 days' next step and a profile to finish), with a tick to
/// do or a chevron to open. A long day folds: see [todayLayout].
/// See `docs/improvement_plan.md` (1a · Today).
class TodayCard extends ConsumerWidget {
  const TodayCard({super.key});

  static const cardKey = Key('today-card');
  static const setUpKey = Key('today-set-up-feeding');

  /// The line about the pets whose rows could not be loaded.
  static const loadFailedKey = Key('today-load-failed');

  /// The line that [fold]'s rows are folded into.
  static Key foldKey(TodayFold fold) => ValueKey('today-fold-${fold.name}');

  /// The tick of the row with [id] ([TodayItem.id]).
  static Key tickKey(String id) => ValueKey('today-tick-$id');

  /// The row with [id] ([TodayItem.id]).
  static Key rowKey(String id) => ValueKey('today-row-$id');

  /// The chevron of a row with [id] that only opens a page.
  static Key chevronKey(String id) => ValueKey('today-chevron-$id');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.todayL10n;
    final value = ref.watch(todayProvider);
    final day = value.value;
    final celebrate = ref.watch(celebrateAllDoneProvider);
    final Widget body;
    String? line;
    var allDone = false;
    if (day == null) {
      body = value.hasError
          ? _LoadFailed(text: l10n.loadFailed)
          // A quiet blank while the plans load: a spinner would only
          // flicker.
          : const SizedBox(height: 48);
    } else {
      final progress = todayProgress(day.items);
      final date = _dayLabel(context, day.now);
      allDone =
          celebrate &&
          day.failedPets.isEmpty &&
          progress.total > 0 &&
          progress.done == progress.total;
      line = progress.total == 0
          ? date
          : allDone
          ? l10n.allDone
          : l10n.headerDone(date, progress.done, progress.total);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (day.failedPets.isNotEmpty)
            _LoadFailed(
              key: loadFailedKey,
              text: l10n.loadFailedFor(day.failedPets.join(', ')),
            ),
          if (!day.isEmpty)
            _TodayList(day: day)
          else if (day.failedPets.isEmpty)
            const _EmptyDay(),
        ],
      );
    }

    final card = _TodayKeeper(
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.cardGap),
        child: Material(
          key: cardKey,
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: CardTitleRow(
                    title: l10n.title,
                    trailing: line,
                    trailingIcon: allDone ? const AllDoneDisc() : null,
                  ),
                ),
                const SizedBox(height: 4),
                body,
              ],
            ),
          ),
        ),
      ),
    );
    if (!celebrate) return card;
    return AllDoneMoment(
      allDone: allDone,
      dayKey: day == null ? '' : DateFormat('yyyy-MM-dd').format(day.now),
      child: card,
    );
  }

  /// "Tue 10 June" / "יום ג׳ 10 ביוני".
  static String _dayLabel(BuildContext context, DateTime now) {
    final locale = AppFormat.of(context).localeName;
    try {
      return DateFormat('EEE d MMMM', locale).format(now);
    } catch (_) {
      // Before the date symbols are loaded (a plain unit test).
      return AppFormat.of(context).date(now);
    }
  }
}

/// What could not be loaded; a tap tries again.
class _LoadFailed extends ConsumerWidget {
  const _LoadFailed({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) => InkWell(
    onTap: () => retryToday(ref),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(text, style: AppText.body),
      ),
    ),
  );
}

/// Keeps the Today list's data active while Home is covered by a page
/// (the feeding page, a sheet's page), for the reason given on
/// `HealthKeeper`: what is logged up there must reach the list at once,
/// not in the middle of the frame that uncovers Home.
class _TodayKeeper extends StatefulWidget {
  const _TodayKeeper({required this.child});

  final Widget child;

  @override
  State<_TodayKeeper> createState() => _TodayKeeperState();
}

class _TodayKeeperState extends State<_TodayKeeper> {
  ProviderContainer? _container;
  ProviderSubscription<AsyncValue<TodayDay>>? _subscription;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final container = ProviderScope.containerOf(context);
    if (!identical(container, _container)) {
      _container = container;
      _subscription?.close();
      _subscription = container.listen(todayProvider, (_, _) {});
    }
  }

  @override
  void dispose() {
    _subscription?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The rows: up to four that are still to do, then one line for each group
/// that is folded away ([TodayFold]), then the row that was just answered.
class _TodayList extends StatefulWidget {
  const _TodayList({required this.day});

  final TodayDay day;

  @override
  State<_TodayList> createState() => _TodayListState();
}

class _TodayListState extends State<_TodayList> {
  final _unfolded = <TodayFold>{};

  /// What was answered last while the list was on screen: one row's id, or
  /// the ids behind a merged row.
  List<String> _justDone = const [];

  /// While a merged row is being written ([_justDone]), what its pets will
  /// be: done, or open again. Each pet's plan reports by itself, and the
  /// row must not come apart in between.
  bool? _writing;

  /// The merged rows opened to their pets, by the ids of the pets' rows, so
  /// that a row stays open when one of its pets leaves it.
  final _opened = <String>{};

  @override
  void didUpdateWidget(_TodayList old) {
    super.didUpdateWidget(old);
    final wasOpen = {
      for (final item in old.day.items)
        if (!item.isDone) item.id,
    };
    for (final item in widget.day.items) {
      if (!item.isDone || !wasOpen.contains(item.id)) continue;
      if (_writing == true && _justDone.contains(item.id)) continue;
      _justDone = [item.id];
      _writing = null;
    }
    final writing = _writing;
    if (writing != null &&
        widget.day.items
            .where((item) => _justDone.contains(item.id))
            .every((item) => item.isDone == writing)) {
      _writing = null;
      if (!writing) _justDone = const [];
    }
  }

  /// A merged row is about to be ticked ([done]) or taken back.
  void _answering(TodayItem merged, bool done) => setState(() {
    _justDone = [for (final member in merged.members) member.id];
    _writing = done;
  });

  /// It could not be saved for every pet: those that were fold away, and
  /// the others are a row again.
  void _failed() => setState(() {
    _justDone = const [];
    _writing = null;
  });

  void _toggleMembers(TodayItem merged) => setState(() {
    final ids = [for (final member in merged.members) member.id];
    ids.any(_opened.contains) ? _opened.removeAll(ids) : _opened.addAll(ids);
  });

  void _toggle(TodayFold fold) => setState(
    () =>
        _unfolded.contains(fold) ? _unfolded.remove(fold) : _unfolded.add(fold),
  );

  @override
  Widget build(BuildContext context) {
    final day = widget.day;
    final namePet = day.petCount > 1;
    final layout = todayLayout(day.items, day.now, justDone: _justDone);
    List<Widget> row(TodayItem item) {
      final opened =
          item.isMerged && item.members.any((m) => _opened.contains(m.id));
      return [
        TodayRow(
          key: TodayCard.rowKey(item.id),
          item: item,
          now: day.now,
          namePet: namePet,
          opened: opened,
          onToggle: () => _toggleMembers(item),
          onAnswering: (done) => _answering(item, done),
          onFailed: _failed,
        ),
        if (opened)
          for (final member in item.members)
            TodayRow(
              key: TodayCard.rowKey(member.id),
              item: member,
              now: day.now,
              namePet: false,
              underMerged: true,
            ),
      ];
    }

    final justDone = layout.justDone;
    // One flat list of keyed rows: a row that moves from one group to
    // another keeps its state, and with it the tick that is filling.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in layout.open) ...row(item),
        for (final fold in TodayFold.values)
          if (layout.folds[fold] case final items? when items.isNotEmpty) ...[
            if (items.length > 1)
              _FoldRow(
                key: TodayCard.foldKey(fold),
                fold: fold,
                items: items,
                namePet: namePet,
                open: _unfolded.contains(fold),
                onTap: () => _toggle(fold),
              ),
            if (items.length == 1 || _unfolded.contains(fold))
              for (final item in items) ...row(item),
          ],
        if (justDone != null) ...row(justDone),
      ],
    );
  }
}

/// One line in place of several rows: how many there are, and the one worth
/// knowing about without opening it ([todayFoldPreview]).
class _FoldRow extends ConsumerWidget {
  const _FoldRow({
    super.key,
    required this.fold,
    required this.items,
    required this.namePet,
    required this.open,
    required this.onTap,
  });

  final TodayFold fold;
  final List<TodayItem> items;
  final bool namePet;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.todayL10n;
    final count = items.length;
    final (icon, label) = switch (fold) {
      TodayFold.earlier => (Icons.history_rounded, l10n.foldEarlier(count)),
      TodayFold.later => (Icons.schedule_rounded, l10n.foldLater(count)),
      TodayFold.notices => (Icons.lightbulb_rounded, l10n.foldNotices(count)),
      TodayFold.done => (Icons.done_all_rounded, l10n.foldDone(count)),
    };
    final preview = todayFoldPreview(fold, items);
    final petNames = ref.watch(
      petsProvider.select((pets) => _namesOf(pets, preview)),
    );
    final title = _titleOf(context, preview, petNames, namePet: namePet);
    // A notice's second line would only repeat how far along it is.
    final when = fold == TodayFold.notices
        ? null
        : _subtitleOf(context, preview);
    return Semantics(
      button: true,
      expanded: open,
      onTapHint: open ? l10n.hideFold : l10n.showFold,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.fieldRadius),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                AreaDisc(icon, area: AppArea.you),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: AppText.cardTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (!open)
                        Text(
                          when == null ? title : _join(title, when),
                          style: AppText.secondary.copyWith(
                            color: AppColors.brown,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 44,
                  child: AppIcon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.brown,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Dinner · Kelly · 19:30": a fold line's preview. Each part keeps its own
/// direction, but the whole is not isolated again: in Hebrew a wrapper
/// around a title that is already made of isolated parts reads as left to
/// right, and would turn the pet and the title around.
String _join(String title, String when) {
  String part(String s) => s.contains('\u2068') ? s : isolate(s);
  return '${part(title)} · ${part(when)}';
}

Pet? _petOf(List<Pet> pets, String id) {
  for (final pet in pets) {
    if (pet.id == id) return pet;
  }
  return null;
}

/// The pets a row is for: "Kelly", or "Soya, Mimi, Kelly".
String? _namesOf(List<Pet> pets, TodayItem item) {
  final names = [for (final id in item.petIds) ?_petOf(pets, id)?.name];
  return names.isEmpty ? null : names.join(', ');
}

/// What a row says: the item's name, with the pet's when [namePet].
String _titleOf(
  BuildContext context,
  TodayItem item,
  String? petName, {
  required bool namePet,
}) {
  final l10n = context.todayL10n;
  final String base;
  switch (item.kind) {
    case TodayKind.essentials:
      // Already names the pet: "Finish Soya's profile".
      return context.petsL10n.finishProfile(petName ?? '');
    case TodayKind.runsOut:
      final days = item.line?.daysLeft ?? 0;
      base = days < 0
          ? l10n.ranOut(item.title)
          : l10n.runsOutIn(days, item.title);
    case TodayKind.firstDays:
      final next = item.firstDays?.next;
      base = next == null
          ? ''
          : firstDaysTaskText(context.firstDaysL10n, next.task.id);
    default:
      base = item.title;
  }
  return namePet && petName != null && petName.isNotEmpty
      ? l10n.withPet(base, petName)
      : base;
}

/// Under a row's title: when it is due, or when it was done and by whom.
String? _subtitleOf(BuildContext context, TodayItem item) {
  final l10n = context.todayL10n;
  final format = AppFormat.of(context);
  switch (item.kind) {
    case TodayKind.runsOut:
      return null;
    case TodayKind.firstDays:
      final view = item.firstDays;
      return view == null
          ? null
          : l10n.firstDaysLine(format.integer(view.shownDay));
    case TodayKind.essentials:
      final info = item.essentials;
      return info == null
          ? null
          : context.petsL10n.essentialsStillToAdd(
              info.missing.length,
              info.total,
            );
    default:
      break;
  }
  final at = item.isDone ? item.doneAt : item.time;
  if (at == null) return null;
  final time = format.time(at);
  if (!item.isDone) {
    final last = format.time(item.lastTime ?? at);
    return last == time ? time : l10n.timeSpan(time, last);
  }
  final who = item.doneByMe ? l10n.you : (item.doneBy ?? '');
  if (item.isSkipped) {
    return who.isEmpty ? l10n.notDoneAt(time) : l10n.notDoneBy(time, who);
  }
  return who.isEmpty ? time : l10n.doneBy(time, who);
}

/// "Nothing planned today." and, for a pet without meal times, "Set up
/// feeding" (the selected pet's feeding page).
class _EmptyDay extends ConsumerWidget {
  const _EmptyDay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.todayL10n;
    final pet = ref.watch(selectedPetProvider);
    final plan = pet.id.isEmpty
        ? null
        : ref.watch(carePlanProvider(pet.id)).value;
    final noMeals =
        plan != null && !plan.items.any((i) => i.kind == CareKind.feeding);
    final canSetUp = noMeals && ref.watch(capabilityProvider('care.edit'));
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.empty,
            style: AppText.body.copyWith(color: AppColors.brown),
          ),
          if (canSetUp) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CarePillButton(
                key: TodayCard.setUpKey,
                label: l10n.setUpFeeding,
                onPressed: () =>
                    openFeature<Object>(context, 'feeding', pet.id),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One row of the Today list: a disc in its area's colour, the title (with
/// the pet's name when the account has several pets), when and who, and
/// one control at the end: a tick for something to do (filled once done),
/// or a chevron for a row that only opens a page.
///
/// Tapping the rest of the row opens what it is about (the meal, walk or
/// dose sheet, the routine, the basket, the first 30 days, the checklist).
///
/// A merged row ([TodayItem.isMerged]) ticks for all of its pets; tapping
/// the rest of it shows a row for each pet under it ([underMerged]).
class TodayRow extends ConsumerStatefulWidget {
  const TodayRow({
    super.key,
    required this.item,
    required this.now,
    required this.namePet,
    this.opened = false,
    this.underMerged = false,
    this.onToggle,
    this.onAnswering,
    this.onFailed,
  });

  final TodayItem item;

  /// The rows of a merged row's pets are shown.
  final bool opened;

  /// One pet's row under a merged one: it says only whose it is and when.
  final bool underMerged;

  /// Shows or hides a merged row's pets.
  final VoidCallback? onToggle;

  /// A merged row is about to be written: done, or taken back.
  final ValueChanged<bool>? onAnswering;

  /// A merged row could not be written for every pet.
  final VoidCallback? onFailed;

  /// When the list was worked out (what the row shows; a tick reads the
  /// clock again).
  final DateTime now;

  /// Add the pet's name to the title.
  final bool namePet;

  /// The ticked row's opacity.
  static const doneOpacity = 0.62;

  @override
  ConsumerState<TodayRow> createState() => _TodayRowState();
}

class _TodayRowState extends ConsumerState<TodayRow> {
  bool _busy = false;

  /// A tick that is being written: the circle is already filled.
  bool _ticking = false;

  TodayItem get _item => widget.item;

  Pet? _pet() => _petOf(ref.read(petsProvider), _item.petId);

  /// What a tick needs: the meal or walk the care pages log, else the
  /// Schedule's.
  String get _editCapability =>
      _item.kind == TodayKind.meal || _item.kind == TodayKind.walk
      ? 'care.edit'
      : 'health.schedule.edit';

  CareEntry? get _careEntry {
    final entry = _item.entry;
    if (entry == null) return null;
    return CareEntry(
      time: entry.due,
      title: entry.item.title,
      item: entry.item,
      log: entry.log,
    );
  }

  Future<void> _open() async {
    final item = _item;
    if (item.isMerged) {
      widget.onToggle?.call();
      return;
    }
    switch (item.kind) {
      case TodayKind.meal:
        await openFeature<Object>(context, 'log-meal', item.petId, {
          'entry': _careEntry,
        });
      case TodayKind.walk:
        await openFeature<Object>(context, 'walk-sheet', item.petId, {
          'entry': _careEntry,
        });
      case TodayKind.dose:
        await openFeature<Object>(context, 'record-dose', item.petId, {
          'entry': item.entry,
        });
      case TodayKind.routine:
        final pet = _pet();
        final entry = item.entry;
        if (pet != null &&
            entry != null &&
            ref.read(capabilityProvider('health.schedule.edit'))) {
          await openRoutineForm(context, pet, item: entry.item);
        }
      case TodayKind.runsOut:
        ref.read(storeViewProvider.notifier).show(StoreView.basket);
        await openFeature<Object>(context, 'basket', item.petId);
      case TodayKind.firstDays:
        await openFeature<Object>(context, 'first-days', item.petId);
      case TodayKind.essentials:
        await openFeature<Object>(context, 'pet-checklist', item.petId);
    }
  }

  Future<void> _tick() async {
    if (_busy) return;
    final item = _item;
    final now = ref.read(healthClockProvider)();
    if (item.isDone && !item.canUndo(now)) {
      await _open();
      return;
    }
    // The tick fills (and pops) at once, before the log is written: the
    // row's own `isDone` follows once the list has been worked out again,
    // and the ring comes back on its own if the write fails.
    setState(() {
      _busy = true;
      _ticking = !item.isDone;
    });
    if (!item.isDone) HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.maybeOf(context);
    String errorText(Object error) => healthErrorOf(context, error);
    try {
      final controller = ref.read(todayControllerProvider.notifier);
      if (item.isMerged) {
        widget.onAnswering?.call(!item.isDone);
        await (item.isDone
            ? controller.undoAll(item)
            : controller.tickAll(item));
      } else if (item.isDone) {
        await controller.undo(item);
      } else {
        await controller.tick(item);
      }
    } catch (error) {
      if (item.isMerged && mounted) widget.onFailed?.call();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(errorText(error))));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _ticking = false;
        });
      }
    }
  }

  (IconData, AppArea) _disc(Pet? pet) => switch (_item.kind) {
    TodayKind.meal => (Icons.restaurant_rounded, AppArea.care),
    TodayKind.walk =>
      pet == null || walksPet(pet.species)
          ? (Icons.directions_walk_rounded, AppArea.care)
          : (Icons.toys_rounded, AppArea.care),
    TodayKind.routine => (Icons.cleaning_services_rounded, AppArea.care),
    TodayKind.dose => (Icons.medication_rounded, AppArea.health),
    TodayKind.runsOut => (Icons.shopping_basket_rounded, AppArea.store),
    TodayKind.firstDays => (Icons.flag_rounded, AppArea.care),
    TodayKind.essentials => (Icons.fact_check_rounded, AppArea.care),
  };

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final l10n = context.todayL10n;
    final pet = ref.watch(
      petsProvider.select((pets) => _petOf(pets, item.petId)),
    );
    final names = ref.watch(
      petsProvider.select((pets) => _namesOf(pets, item)),
    );
    // A pet's row under a merged one says only its name, but its tick still
    // says what it is for.
    final full = _titleOf(
      context,
      item,
      names,
      namePet: widget.namePet || widget.underMerged,
    );
    final title = widget.underMerged ? names ?? '' : full;
    final subtitle = _subtitleOf(context, item);
    final done = item.isDone;
    final canEdit =
        item.isTickable && ref.watch(capabilityProvider(_editCapability));
    final (icon, area) = _disc(pet);

    final Widget trailing;
    if (canEdit) {
      final undo = done && item.canUndo(widget.now);
      trailing = Semantics(
        // Its own stop for a screen reader: the row around it opens.
        container: true,
        onTap: _busy ? null : _tick,
        button: true,
        checked: done,
        label: !done
            ? l10n.markDone(full)
            : undo
            ? l10n.undoDone(full)
            : l10n.doneSemantics(full),
        excludeSemantics: true,
        child: InkResponse(
          key: TodayCard.tickKey(item.id),
          onTap: _busy ? null : _tick,
          radius: 24,
          child: SizedBox(
            width: 44,
            height: 48,
            child: Center(child: _TickCircle(done: done || _ticking)),
          ),
        ),
      );
    } else {
      trailing = SizedBox(
        key: TodayCard.chevronKey(item.id),
        width: 44,
        height: 48,
        child: const Center(
          child: AppIcon(Icons.chevron_right_rounded, color: AppColors.brown),
        ),
      );
    }

    final row = InkWell(
      onTap: _open,
      borderRadius: BorderRadius.circular(AppSpacing.fieldRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              // Under a merged row: in line with its text, without a disc.
              if (widget.underMerged)
                const SizedBox(width: AreaDisc.defaultSize)
              else
                AreaDisc(icon, area: area),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppText.cardTitle.copyWith(
                        decoration: done ? TextDecoration.lineThrough : null,
                        decorationColor: AppColors.ink,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null)
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              subtitle,
                              style: AppText.secondary.copyWith(
                                color: AppColors.brown,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          // The row opens to its pets.
                          if (item.isMerged) ...[
                            const SizedBox(width: 2),
                            AppIcon(
                              widget.opened
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 18,
                              color: AppColors.brown,
                            ),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              trailing,
            ],
          ),
        ),
      ),
    );
    // A done row fades to its resting opacity rather than snapping.
    return AnimatedOpacity(
      opacity: done ? TodayRow.doneOpacity : 1,
      duration: AppMotion.of(context, AppMotion.settle),
      curve: AppMotion.curve,
      child: !item.isMerged
          ? row
          : Semantics(
              expanded: widget.opened,
              onTapHint: widget.opened ? l10n.hidePets : l10n.showPets,
              child: row,
            ),
    );
  }
}

/// The tick: an empty 26 px ring in coral dark, or a filled circle with a
/// white check once done. Filling in, it pops a little (1 → 1.18 → 1);
/// emptying, the fill just drains.
class _TickCircle extends StatelessWidget {
  const _TickCircle({required this.done});

  final bool done;

  /// The pop's size at its top.
  static const popPeak = 1.18;

  @override
  Widget build(BuildContext context) => PopScale(
    on: done,
    peak: popPeak,
    duration: AppMotion.emphasis,
    child: AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.quick),
      curve: AppMotion.curve,
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? AppColors.coralDark
            : AppColors.coralDark.withValues(alpha: 0),
        border: Border.all(color: AppColors.coralDark, width: 2),
      ),
      alignment: Alignment.center,
      child: AnimatedScale(
        scale: done ? 1 : 0,
        duration: AppMotion.of(context, AppMotion.quick),
        curve: AppMotion.curve,
        child: const AppIcon(
          Icons.check_rounded,
          size: 18,
          color: AppColors.white,
        ),
      ),
    ),
  );
}
