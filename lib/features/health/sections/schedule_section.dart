import '../../../access/feature_gate.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../../models/pet.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_icon.dart';
import '../../../platform/feature_ui.dart' show AddTab;
import '../../../widgets/add_sheet.dart';
import '../../../widgets/empty_state.dart';
import '../../../services/pet_records/data/health_models.dart';
import '../../../services/pet_records/data/species_settings.dart';
import '../../../presentation/health_format.dart';
import '../../../presentation/health_strings.dart';
import '../records/record_detail_screen.dart';
import '../records/record_form_screen.dart';
import '../schedule/medicine_form_screen.dart';
import '../schedule/record_dose_sheet.dart';
import '../schedule/routines_screen.dart';
import '../schedule/small_buttons.dart';
import '../schedule/unanswered_doses.dart';
import '../../../presentation/schedule/routine_form_screen.dart';
import '../../../services/pet_records/state/health_providers.dart';
import '../../../services/pet_records/state/schedule_logic.dart';
import '../../../presentation/health_widgets.dart';

/// The pet's health day: today's medicines, Needs review and Upcoming. A
/// medicine opens "Record dose". A reminder nobody answered is never
/// counted as missed: it waits under Needs review.
///
/// Meals and walks are not here: they are ticked in Home's Today. All that
/// was set up, they included, is one row at the end, which opens
/// [RoutinesScreen].
class ScheduleSection extends ConsumerWidget {
  const ScheduleSection({super.key, required this.pet, required this.data});

  final Pet pet;
  final PetHealthData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final now = ref.watch(healthClockProvider)();
    final plan = data.plan;
    final planned = upcomingRecords(data.records, now);
    final reviewRecords = recordsNeedingReview(data.records, now);
    final l10n = context.healthL10n;
    final format = HealthFormat.of(context);

    if (plan.isEmpty && planned.isEmpty && reviewRecords.isEmpty) {
      return EmptyState(
        icon: Icons.event_available_rounded,
        title: l10n.scheduleEmpty,
        message: l10n.scheduleEmptyNote(pet.name),
        actionLabel: l10n.addToSchedule,
        // The tab's Add sheet (an appointment, a medicine, a routine).
        onAction: AddFab.available(ref, AddTab.health)
            ? () => showAddSheet(
                context,
                tab: AddTab.health,
                title: l10n.addToHealth,
                petId: pet.id,
              )
            : null,
      );
    }

    final entries = [
      for (final e in entriesOn(plan, now))
        if (e.item.isMedication || !_tickedOnHome(e.item.kind)) e,
    ];
    final open = [
      for (final e in entries)
        if (!e.isAnswered) e,
    ];
    final answered = [
      for (final e in entries)
        if (e.isAnswered) e,
    ];
    final todayRecords = [
      for (final r in planned)
        if (isSameDay(r.scheduledAt, now)) r,
    ];
    final upcoming = [
      for (final r in planned)
        if (!isSameDay(r.scheduledAt, now)) r,
    ];
    final reviewEntries = entriesNeedingReview(plan, now);

    // Today's open items, reminders and appointments together, by time.
    final today = <(DateTime, Widget)>[
      for (final e in open)
        (
          e.due,
          e.item.isMedication
              ? _MedicineRow(pet: pet, entry: e)
              : _RoutineRow(
                  pet: pet,
                  entry: e,
                  onTick: () => _tick(context, ref, e),
                ),
        ),
      for (final r in todayRecords)
        (
          r.scheduledAt,
          _PlannedRow(
            record: r,
            now: now,
            onTap: () => openRecordDetail(context, pet, r),
          ),
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    // "Medicines today", unless something else is on today as well.
    final onlyMedicines =
        todayRecords.isEmpty && entries.every((e) => e.item.isMedication);
    final homeRoutines = plan.items.any(
      (i) => !i.isMedication && _tickedOnHome(i.kind),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HealthSectionTitle(
          onlyMedicines ? l10n.medicinesToday : context.l10n.commonToday,
          detail: l10n.sectionDetailDay(format.shortDay(now)),
        ),
        if (today.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 8),
            child: Text(
              answered.isNotEmpty
                  ? l10n.allAnsweredToday
                  : homeRoutines
                  ? l10n.nothingDueTodayHome
                  : l10n.nothingDueToday,
              style: AppText.body.copyWith(color: AppColors.brown),
            ),
          ),
        for (final (_, row) in today) ...[row, const SizedBox(height: 8)],
        if (answered.isNotEmpty) _DoneToday(pet: pet, entries: answered),
        if (reviewEntries.isNotEmpty || reviewRecords.isNotEmpty) ...[
          const SizedBox(height: 8),
          HealthSectionTitle(
            l10n.needsReview,
            count: reviewEntries.length + reviewRecords.length,
          ),
          // One question per medicine, however many days went by.
          for (final doses in entriesByMedicine(reviewEntries)) ...[
            if (doses.length == 1)
              _ReviewEntryRow(pet: pet, entry: doses.single)
            else
              UnansweredDosesCard(pet: pet, doses: doses),
            const SizedBox(height: 8),
          ],
          for (final record in reviewRecords) ...[
            _ReviewRecordRow(pet: pet, record: record),
            const SizedBox(height: 8),
          ],
          FinePrint(l10n.needsReviewNote(needsReviewDays), center: false),
        ],
        const SizedBox(height: 8),
        HealthSectionTitle(
          l10n.upcoming,
          count: upcoming.isEmpty ? null : upcoming.length,
        ),
        if (upcoming.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 8),
            child: Text(
              l10n.noUpcoming,
              style: AppText.body.copyWith(color: AppColors.brown),
            ),
          ),
        if (upcoming.isNotEmpty)
          _UpcomingList(pet: pet, records: upcoming, now: now),
        if (!plan.isEmpty) ...[
          const SizedBox(height: 8),
          _PlanRow(pet: pet, plan: plan),
        ],
      ],
    );
  }

  /// The routines that are ticked in Home's Today and not here.
  static bool _tickedOnHome(CareKind kind) =>
      kind == CareKind.feeding || kind == CareKind.walk;

  Future<void> _tick(
    BuildContext context,
    WidgetRef ref,
    ScheduleEntry entry,
  ) async {
    try {
      await ref
          .read(carePlanProvider(pet.id).notifier)
          .record(
            item: entry.item,
            dueOn: entry.due,
            status: CareLogStatus.done,
          );
    } catch (error) {
      if (context.mounted) {
        showHealthSnack(context, healthErrorOf(context, error));
      }
    }
  }
}

/// A routine due today: ticked with one tap.
class _RoutineRow extends StatelessWidget {
  const _RoutineRow({
    required this.pet,
    required this.entry,
    required this.onTick,
  });

  final Pet pet;
  final ScheduleEntry entry;
  final VoidCallback onTick;

  @override
  Widget build(BuildContext context) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final item = entry.item;
    final l10n = context.healthL10n;
    final settings = SpeciesSettings.of(pet.species);
    final kindLabel = l10n.routineKind(settings, item.kind);
    return HealthCard(
      key: ValueKey('today-${item.id}'),
      onTap: () => openRoutineForm(context, pet, item: item),
      padding: const EdgeInsetsDirectional.only(
        start: 4,
        end: 14,
        top: 6,
        bottom: 6,
      ),
      child: Row(
        children: [
          Semantics(
            label: l10n.markNamedAsDone(item.title),
            child: Checkbox(
              key: ValueKey('tick-${item.id}'),
              value: false,
              onChanged: (_) => onTick(),
              materialTapTargetSize: MaterialTapTargetSize.padded,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TypedText(item.title, style: AppText.cardTitle),
                // A routine named after its kind does not say it twice.
                if (!routineNamedAfterKind(
                  item.title,
                  kindLabel,
                  settings.routineLabel(item.kind),
                ))
                  Text(
                    kindLabel,
                    style: AppText.secondary.copyWith(color: AppColors.brown),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            HealthFormat.of(context).timeOfDay(item.time),
            style: AppText.cardTitle,
          ),
        ],
      ),
    );
  }
}

/// A medicine reminder due today: opens "Record dose".
class _MedicineRow extends StatelessWidget {
  const _MedicineRow({required this.pet, required this.entry});

  final Pet pet;
  final ScheduleEntry entry;

  @override
  Widget build(BuildContext context) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final item = entry.item;
    final medication = entry.medication;
    final dose = medication?.dose.trim() ?? '';
    final l10n = context.healthL10n;
    final format = HealthFormat.of(context);
    return HealthCard(
      key: ValueKey('today-${item.id}'),
      onTap: medication == null
          ? null
          : () => openMedicineForm(context, pet, medication: medication),
      padding: const EdgeInsetsDirectional.only(
        start: 14,
        end: 10,
        top: 10,
        bottom: 10,
      ),
      child: Row(
        children: [
          const IconDisc(Icons.medication_rounded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TypedText(item.title, style: AppText.cardTitle),
                Text(
                  format.dots([dose, l10n.dueAt(format.timeOfDay(item.time))]),
                  style: AppText.secondary.copyWith(color: AppColors.brown),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Outlined: the Quick log is the screen's one filled button.
          OutlinedButton(
            key: ValueKey('record-${item.id}'),
            onPressed: () => showRecordDoseSheet(context, pet, entry: entry),
            style: smallOutlinedButton(),
            child: Text(l10n.recordDose),
          ),
        ],
      ),
    );
  }
}

/// What was answered today, folded into one row.
class _DoneToday extends ConsumerStatefulWidget {
  const _DoneToday({required this.pet, required this.entries});

  final Pet pet;
  final List<ScheduleEntry> entries;

  @override
  ConsumerState<_DoneToday> createState() => _DoneTodayState();
}

class _DoneTodayState extends ConsumerState<_DoneToday> {
  bool _open = false;

  /// "Joint tablets given 08:05", "Breakfast 07:30": one answered reminder.
  static String _line(HealthFormat format, ScheduleEntry entry) {
    final l10n = format.l10n;
    final log = entry.log!;
    final title = entry.item.title;
    if (entry.item.isMedication) {
      return switch (log.status) {
        CareLogStatus.done =>
          log.doneAt == null
              ? l10n.doneLineGiven(title)
              : l10n.doneLineGivenAt(title, format.time(log.doneAt!)),
        CareLogStatus.skipped => l10n.doneLineNotGiven(title),
        CareLogStatus.unknown => l10n.doneLineNotSure(title),
      };
    }
    return log.status == CareLogStatus.done
        ? l10n.doneLineAt(title, format.timeOfDay(entry.item.time))
        : l10n.doneLineSkipped(title);
  }

  Future<void> _undo(ScheduleEntry entry) async {
    try {
      await ref
          .read(carePlanProvider(widget.pet.id).notifier)
          .removeLog(entry.log!);
    } catch (error) {
      if (mounted) showHealthSnack(context, healthErrorOf(context, error));
    }
  }

  @override
  Widget build(BuildContext context) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final entries = widget.entries;
    final l10n = context.healthL10n;
    final format = HealthFormat.of(context);
    return HealthCard(
      key: const Key('done-today'),
      color: AppColors.sage,
      onTap: () => setState(() => _open = !_open),
      padding: const EdgeInsetsDirectional.only(
        start: 14,
        end: 10,
        top: 10,
        bottom: 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppIcon(Icons.check_circle_rounded, color: AppColors.ink),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.doneTodayCount(entries.length),
                      style: AppText.cardTitle,
                    ),
                    if (!_open)
                      Text(
                        format.dots([
                          for (final entry in entries) _line(format, entry),
                        ]),
                        style: AppText.secondary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              AppIcon(
                _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                color: AppColors.ink,
              ),
            ],
          ),
          if (_open)
            for (final entry in entries)
              Row(
                children: [
                  Expanded(
                    child: Text(_line(format, entry), style: AppText.secondary),
                  ),
                  HealthLink(
                    l10n.undo,
                    key: ValueKey('undo-${entry.item.id}'),
                    color: AppColors.ink,
                    onPressed: () => _undo(entry),
                  ),
                ],
              ),
        ],
      ),
    );
  }
}

/// A planned appointment or due date, with a date badge.
class _PlannedRow extends StatelessWidget {
  const _PlannedRow({
    required this.record,
    required this.now,
    required this.onTap,
  });

  final HealthRecord record;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final at = record.scheduledAt;
    // The day of a follow-up comes from the vet; its time means nothing.
    final followUp = record.followUpOf != null;
    final l10n = context.healthL10n;
    final format = HealthFormat.of(context);
    final detail = followUp
        ? format.dots([l10n.recordKind(record.kind), l10n.dateGivenByVet])
        : format.dots([
            l10n.recordKind(record.kind),
            format.weekdayTime(at),
            record.clinic,
          ]);

    return HealthCard(
      key: ValueKey('planned-${record.id}'),
      onTap: onTap,
      padding: const EdgeInsetsDirectional.only(
        start: 10,
        end: 8,
        top: 10,
        bottom: 10,
      ),
      child: Row(
        children: [
          Semantics(
            label: format.date(at),
            excludeSemantics: true,
            child: Container(
              constraints: const BoxConstraints(minWidth: 52),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.peach,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${at.day}', style: AppText.pillValue),
                  Text(format.badgeMonth(at, now), style: AppText.label),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TypedText(
                  followUp ? l10n.followUpDue(record.title) : record.title,
                  style: AppText.cardTitle,
                ),
                Text(
                  detail,
                  style: AppText.secondary.copyWith(color: AppColors.brown),
                ),
              ],
            ),
          ),
          const AppIcon(Icons.chevron_right_rounded, color: AppColors.brown),
        ],
      ),
    );
  }
}

/// A medicine reminder of a past day that nobody answered.
class _ReviewEntryRow extends ConsumerWidget {
  const _ReviewEntryRow({required this.pet, required this.entry});

  final Pet pet;
  final ScheduleEntry entry;

  Future<void> _answer(
    BuildContext context,
    WidgetRef ref,
    CareLogStatus status,
  ) async {
    try {
      await ref
          .read(carePlanProvider(pet.id).notifier)
          .record(
            item: entry.item,
            dueOn: entry.due,
            status: status,
            // "Given" without more detail: at the time it was due.
            doneAt: status == CareLogStatus.done ? entry.due : null,
          );
    } catch (error) {
      if (context.mounted) {
        showHealthSnack(context, healthErrorOf(context, error));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final l10n = context.healthL10n;
    final format = HealthFormat.of(context);
    // Part of the keys below: the same in every language.
    final tag = '${entry.item.id}-${format.date(entry.due)}';
    return HealthCard(
      key: ValueKey('review-$tag'),
      onTap: () => showRecordDoseSheet(context, pet, entry: entry),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconDisc(Icons.medication_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TypedText(entry.item.title, style: AppText.cardTitle),
                    Text(
                      format.dots([
                        format.weekdayDate(entry.due),
                        format.time(entry.due),
                        l10n.noAnswerRecorded,
                      ]),
                      style: AppText.secondary.copyWith(color: AppColors.brown),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: ValueKey('review-given-$tag'),
                style: smallFilledButton(),
                onPressed: () => _answer(context, ref, CareLogStatus.done),
                child: Text(l10n.given),
              ),
              OutlinedButton(
                key: ValueKey('review-not-given-$tag'),
                style: smallOutlinedButton(),
                onPressed: () => _answer(context, ref, CareLogStatus.skipped),
                child: Text(l10n.notGiven),
              ),
              OutlinedButton(
                key: ValueKey('review-not-sure-$tag'),
                style: smallOutlinedButton(),
                onPressed: () => _answer(context, ref, CareLogStatus.unknown),
                child: Text(l10n.notSure),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// An appointment or due date whose day has passed without an answer.
class _ReviewRecordRow extends ConsumerWidget {
  const _ReviewRecordRow({required this.pet, required this.record});

  final Pet pet;
  final HealthRecord record;

  Future<void> _done(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(healthRecordsProvider(pet.id).notifier)
          .setDone(record, record.scheduledAt);
      if (context.mounted) {
        showHealthSnack(context, context.healthL10n.movedToHistory);
      }
    } catch (error) {
      if (context.mounted) {
        showHealthSnack(context, healthErrorOf(context, error));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final at = record.scheduledAt;
    final l10n = context.healthL10n;
    final format = HealthFormat.of(context);
    return HealthCard(
      key: ValueKey('review-record-${record.id}'),
      onTap: () => openRecordDetail(context, pet, record),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconDisc(recordKindIcon(record.kind)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TypedText(record.title, style: AppText.cardTitle),
                    Text(
                      format.dots([
                        format.weekdayDate(at),
                        format.time(at),
                        l10n.notMarkedAsDone,
                      ]),
                      style: AppText.secondary.copyWith(color: AppColors.brown),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: ValueKey('review-done-${record.id}'),
                style: smallFilledButton(),
                onPressed: () => _done(context, ref),
                child: Text(l10n.itHappened),
              ),
              OutlinedButton(
                key: ValueKey('review-change-${record.id}'),
                style: smallOutlinedButton(),
                onPressed: () => openRecordForm(context, pet, record: record),
                child: Text(l10n.changeOrDelete),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The dates ahead: the next [shown], and a button for the others.
class _UpcomingList extends StatefulWidget {
  const _UpcomingList({
    required this.pet,
    required this.records,
    required this.now,
  });

  static const shown = 3;

  final Pet pet;
  final List<HealthRecord> records;
  final DateTime now;

  @override
  State<_UpcomingList> createState() => _UpcomingListState();
}

class _UpcomingListState extends State<_UpcomingList> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final records = widget.records;
    // A button in place of a single row would save nothing.
    final fold = !_all && records.length > _UpcomingList.shown + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final record in fold ? records.take(_UpcomingList.shown) : records)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _PlannedRow(
              record: record,
              now: widget.now,
              onTap: () => openRecordDetail(context, widget.pet, record),
            ),
          ),
        if (fold)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: HealthLink(
              context.healthL10n.showAllUpcoming(records.length),
              key: const Key('upcoming-show-all'),
              onPressed: () => setState(() => _all = true),
            ),
          ),
      ],
    );
  }
}

/// "Medicines and routines · 2 medicines, 5 routines": opens
/// [RoutinesScreen].
class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.pet, required this.plan});

  final Pet pet;
  final CarePlan plan;

  @override
  Widget build(BuildContext context) {
    final l10n = context.healthL10n;
    final medicines = plan.medications.length;
    final routines = plan.items.where((item) => !item.isMedication).length;
    return HealthCard(
      key: const Key('open-routines'),
      onTap: () => openRoutines(context, pet),
      padding: const EdgeInsetsDirectional.only(
        start: 14,
        end: 10,
        top: 12,
        bottom: 12,
      ),
      child: Row(
        children: [
          const IconDisc(Icons.checklist_rounded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.medicinesAndRoutines, style: AppText.cardTitle),
                Text(
                  HealthFormat.of(context).commas([
                    if (medicines > 0) l10n.medicinesCount(medicines),
                    if (routines > 0) l10n.routinesCount(routines),
                  ]),
                  style: AppText.secondary.copyWith(color: AppColors.brown),
                ),
              ],
            ),
          ),
          const AppIcon(Icons.chevron_right_rounded, color: AppColors.brown),
        ],
      ),
    );
  }
}
