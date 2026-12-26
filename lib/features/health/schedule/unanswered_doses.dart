import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../access/feature_gate.dart';
import '../../../l10n/l10n.dart';
import '../../../models/pet.dart';
import '../../../presentation/health_format.dart';
import '../../../presentation/health_widgets.dart';
import '../../../services/pet_records/data/health_models.dart';
import '../../../services/pet_records/state/health_providers.dart';
import '../../../services/pet_records/state/schedule_logic.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_toast.dart';
import 'record_dose_sheet.dart';
import 'small_buttons.dart';

/// Stores [answers] together and says so, with an "Undo" that takes all of
/// them back. Returns whether every answer was stored; says what went wrong
/// when not (those stored before it stay).
Future<bool> _saveAnswers(
  BuildContext context,
  Pet pet,
  Map<ScheduleEntry, CareLogStatus> answers,
) async {
  // The card is gone once its doses are answered, so nothing after the
  // save may depend on it.
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.healthL10n;
  final format = HealthFormat.of(context);
  final provider = carePlanProvider(pet.id);

  Future<void> undo(List<CareLog> logs) async {
    // Keeps the plan loaded even if the page was left meanwhile.
    final keep = container.listen(provider, (_, _) {});
    try {
      await container.read(provider.future);
      for (final log in logs) {
        await container.read(provider.notifier).removeLog(log);
      }
    } catch (error) {
      if (messenger.mounted) showAppToastOn(messenger, format.error(error));
    } finally {
      keep.close();
    }
  }

  try {
    final logs = await container.read(provider.notifier).answerDoses(answers);
    if (messenger.mounted) {
      showAppToastOn(
        messenger,
        l10n.answersSaved(logs.length),
        actionLabel: l10n.undo,
        onAction: () => undo(logs),
      );
    }
    return true;
  } catch (error) {
    if (messenger.mounted) showAppToastOn(messenger, format.error(error));
    return false;
  }
}

/// A medicine with two or more reminders of the past days that nobody
/// answered: one question for all of them, or "Pick days" for a mixed week.
class UnansweredDosesCard extends ConsumerStatefulWidget {
  const UnansweredDosesCard({
    super.key,
    required this.pet,
    required this.doses,
  });

  final Pet pet;

  /// The unanswered doses of one medicine, newest first.
  final List<ScheduleEntry> doses;

  static Key cardKey(String medicine) => ValueKey('review-medicine-$medicine');
  static Key allGivenKey(String medicine) =>
      ValueKey('review-all-given-$medicine');
  static Key pickDaysKey(String medicine) =>
      ValueKey('review-pick-days-$medicine');
  static Key notSureKey(String medicine) =>
      ValueKey('review-all-not-sure-$medicine');

  @override
  ConsumerState<UnansweredDosesCard> createState() =>
      _UnansweredDosesCardState();
}

class _UnansweredDosesCardState extends ConsumerState<UnansweredDosesCard> {
  bool _busy = false;

  Future<void> _answerAll(CareLogStatus status) async {
    setState(() => _busy = true);
    await _saveAnswers(context, widget.pet, {
      for (final dose in widget.doses) dose: status,
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: _buildAuthorized,
  );

  Widget _buildAuthorized(BuildContext context) {
    final l10n = context.healthL10n;
    final format = HealthFormat.of(context);
    final doses = widget.doses;
    final medicine = medicineKey(doses.first);
    final from = format.date(doses.last.due);
    final to = format.date(doses.first.due);
    return HealthCard(
      key: UnansweredDosesCard.cardKey(medicine),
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
                    TypedText(doses.first.item.title, style: AppText.cardTitle),
                    Text(
                      format.dots([
                        l10n.dosesWithoutAnswer(doses.length),
                        from == to ? to : l10n.dosesFromTo(from, to),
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
                key: UnansweredDosesCard.allGivenKey(medicine),
                style: smallFilledButton(),
                onPressed: _busy ? null : () => _answerAll(CareLogStatus.done),
                child: Text(l10n.allGiven),
              ),
              OutlinedButton(
                key: UnansweredDosesCard.pickDaysKey(medicine),
                style: smallOutlinedButton(),
                onPressed: _busy
                    ? null
                    : () => showHealthSheet<void>(
                        context,
                        PickDosesSheet(pet: widget.pet, medicine: medicine),
                      ),
                child: Text(l10n.pickDays),
              ),
              OutlinedButton(
                key: UnansweredDosesCard.notSureKey(medicine),
                style: smallOutlinedButton(),
                onPressed: _busy
                    ? null
                    : () => _answerAll(CareLogStatus.unknown),
                child: Text(l10n.notSure),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The unanswered doses of one medicine, each with its own answer. Nothing
/// is stored before "Save answers", and a dose without one stays open.
class PickDosesSheet extends ConsumerStatefulWidget {
  const PickDosesSheet({super.key, required this.pet, required this.medicine});

  final Pet pet;

  /// [medicineKey] of the doses.
  final String medicine;

  static const saveKey = Key('pick-doses-save');

  /// The dose [tag] (`<reminder>-<dd.MM.yy>`): its row, and its answers.
  static Key doseKey(String tag) => ValueKey('pick-dose-$tag');
  static Key answerKey(String tag, CareLogStatus status) =>
      ValueKey('pick-${status.name}-$tag');

  @override
  ConsumerState<PickDosesSheet> createState() => _PickDosesSheetState();
}

class _PickDosesSheetState extends ConsumerState<PickDosesSheet> {
  /// The answers chosen so far, by the dose's tag.
  final _answers = <String, CareLogStatus>{};
  bool _busy = false;

  /// The doses still without an answer, as the plan has them now.
  List<ScheduleEntry> _doses(CarePlan? plan, DateTime now) => [
    if (plan != null)
      for (final entry in entriesNeedingReview(plan, now))
        if (medicineKey(entry) == widget.medicine) entry,
  ];

  String _tag(HealthFormat format, ScheduleEntry dose) =>
      '${dose.item.id}-${format.date(dose.due)}';

  Future<void> _save(Map<ScheduleEntry, CareLogStatus> answers) async {
    setState(() => _busy = true);
    final saved = await _saveAnswers(context, widget.pet, answers);
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  /// The full sheet of one dose, for a note or another time. Closes this
  /// one when that was the last dose.
  Future<void> _openDose(ScheduleEntry dose) async {
    await showRecordDoseSheet(context, widget.pet, entry: dose);
    if (!mounted) return;
    final plan = ref.read(carePlanProvider(widget.pet.id)).value;
    if (_doses(plan, ref.read(healthClockProvider)()).isEmpty) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: _buildAuthorized,
  );

  Widget _buildAuthorized(BuildContext context) {
    final l10n = context.healthL10n;
    final format = HealthFormat.of(context);
    final now = ref.watch(healthClockProvider)();
    final doses = _doses(ref.watch(carePlanProvider(widget.pet.id)).value, now);
    final chosen = {
      for (final dose in doses) dose: ?_answers[_tag(format, dose)],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(
          doses.isEmpty
              ? l10n.medicine
              : doses.first.medication?.displayName ?? doses.first.item.title,
          subtitle: l10n.whatHappenedEachDose,
        ),
        const SizedBox(height: 8),
        for (final dose in doses) _doseRow(context, format, dose),
        const SizedBox(height: 14),
        FilledButton(
          key: PickDosesSheet.saveKey,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(kHealthTapTarget),
          ),
          onPressed: _busy || chosen.isEmpty ? null : () => _save(chosen),
          child: Text(l10n.saveAnswers),
        ),
      ],
    );
  }

  Widget _doseRow(
    BuildContext context,
    HealthFormat format,
    ScheduleEntry dose,
  ) {
    final l10n = format.l10n;
    final tag = _tag(format, dose);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: PickDosesSheet.doseKey(tag),
            onTap: _busy ? null : () => _openDose(dose),
            borderRadius: BorderRadius.circular(AppSpacing.fieldRadius),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kHealthTapTarget),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      format.dots([
                        format.weekdayDate(dose.due),
                        format.time(dose.due),
                      ]),
                      style: AppText.cardTitle,
                    ),
                  ),
                  const AppIcon(
                    Icons.chevron_right_rounded,
                    color: AppColors.brown,
                  ),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (status, label) in [
                (CareLogStatus.done, l10n.given),
                (CareLogStatus.skipped, l10n.notGiven),
                (CareLogStatus.unknown, l10n.notSure),
              ])
                ChoiceChip(
                  key: PickDosesSheet.answerKey(tag, status),
                  label: Text(label),
                  selected: _answers[tag] == status,
                  showCheckmark: false,
                  // Tapping the chosen answer again clears it.
                  onSelected: _busy
                      ? null
                      : (on) => setState(
                          () => on
                              ? _answers[tag] = status
                              : _answers.remove(tag),
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
