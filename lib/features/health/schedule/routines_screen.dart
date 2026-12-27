import '../../../access/feature_gate.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../../models/pet.dart';
import '../../../presentation/health_format.dart';
import '../../../presentation/health_strings.dart';
import '../../../presentation/health_widgets.dart';
import '../../../presentation/schedule/routine_form_screen.dart';
import '../../../services/care/data/care_models.dart' show walksPet;
import '../../../services/pet_records/data/health_models.dart';
import '../../../services/pet_records/data/species_settings.dart';
import '../../../services/pet_records/state/health_providers.dart';
import '../../../services/pet_records/state/schedule_logic.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/empty_state.dart';
import 'medicine_form_screen.dart';
import 'record_dose_sheet.dart';
import 'small_buttons.dart';
import '../../../navigation/tab_pages.dart';

/// Opens everything set up for [pet]: its medicines, meals, walks and other
/// routines.
Future<void> openRoutines(BuildContext context, Pet pet) =>
    openTabPage<void>(context, (_) => RoutinesScreen(pet: pet));

/// Everything set up for a pet, by kind. A row opens its form. What is due
/// today is not marked here: that is Home's Today and Health's Schedule.
class RoutinesScreen extends ConsumerWidget {
  const RoutinesScreen({super.key, required this.pet});

  final Pet pet;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final l10n = context.healthL10n;
    final value = ref.watch(carePlanProvider(pet.id));
    final plan = value.value;
    return HealthPage(
      petId: pet.id,
      title: l10n.petsRoutines(pet.name),
      child: plan != null
          ? _content(context, plan, ref.watch(healthClockProvider)())
          : value.hasError
          ? HealthLoadError(
              title: l10n.loadFailedHealth(pet.name),
              error: value.error!,
              onRetry: () => ref.invalidate(carePlanProvider(pet.id)),
            )
          : const HealthLoading(),
    );
  }

  Widget _content(BuildContext context, CarePlan plan, DateTime now) {
    final l10n = context.healthL10n;
    // The last one was deleted in its form.
    if (plan.isEmpty) {
      return EmptyState(
        icon: Icons.event_available_rounded,
        title: l10n.scheduleEmpty,
        message: l10n.scheduleEmptyNote(pet.name),
      );
    }
    final settings = SpeciesSettings.of(pet.species);
    final routines = [
      for (final item in plan.items)
        if (!item.isMedication) item,
    ]..sort((a, b) => minutesOf(a.time).compareTo(minutesOf(b.time)));
    List<CarePlanItem> where(bool Function(CareKind kind) test) => [
      for (final item in routines)
        if (test(item.kind)) item,
    ];
    final sections = <(String, List<Widget>)>[
      (
        l10n.medicines,
        [
          for (final medication in plan.medications)
            MedicineCard(
              pet: pet,
              medication: medication,
              plan: plan,
              now: now,
            ),
        ],
      ),
      for (final (title, items) in [
        (l10n.routinesMeals, where((k) => k == CareKind.feeding)),
        (
          walksPet(pet.species) ? l10n.routinesWalks : l10n.routinesPlay,
          where((k) => k == CareKind.walk),
        ),
        (
          l10n.routinesOther,
          where((k) => k != CareKind.feeding && k != CareKind.walk),
        ),
      ])
        (
          title,
          [
            for (final item in items)
              RoutineCard(
                item: item,
                // Under "Meals" or "Walks" a row does not say it again.
                kindLabel:
                    item.kind == CareKind.feeding || item.kind == CareKind.walk
                    ? null
                    : l10n.routineKind(settings, item.kind),
                kindLabelInEnglish: settings.routineLabel(item.kind),
                onTap: () => openRoutineForm(context, pet, item: item),
              ),
          ],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, cards) in sections)
          if (cards.isNotEmpty) ...[
            HealthSectionTitle(title),
            for (final card in cards) ...[card, const SizedBox(height: 8)],
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

/// Whether a routine's title already says its kind (in the language of the
/// screen, or in English for one that was created in English): the kind is
/// then not said twice.
bool routineNamedAfterKind(
  String title,
  String kindLabel,
  String kindLabelInEnglish,
) => title.trim() == kindLabel || title.trim() == kindLabelInEnglish;

/// A medicine in the care plan: its instructions and reminder times. The
/// days of its reminders are said in the owner's week.
class MedicineCard extends ConsumerWidget {
  const MedicineCard({
    super.key,
    required this.pet,
    required this.medication,
    required this.plan,
    required this.now,
  });

  final Pet pet;
  final Medication medication;
  final CarePlan plan;
  final DateTime now;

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
    final week = ref.watch(weekSettingsProvider);
    final items = plan.itemsOf(medication.id);
    final asNeeded = items.isEmpty;
    final active = medication.isActiveOn(now);
    final instructions = format.instructions(medication);
    final reminders = asNeeded
        ? l10n.onlyWhenNeeded
        : format.dots([
            format.commas([
              for (final item in items) format.timeOfDay(item.time),
            ]),
            format.days(items.first.days, week),
          ]);
    final ends = medication.endsOn;
    final starts = medication.startsOn;

    return HealthCard(
      key: ValueKey('medicine-${medication.id}'),
      onTap: () => openMedicineForm(context, pet, medication: medication),
      padding: const EdgeInsetsDirectional.only(
        start: 14,
        end: 10,
        top: 12,
        bottom: 12,
      ),
      child: Row(
        children: [
          const IconDisc(Icons.medication_rounded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TypedText(medication.displayName, style: AppText.cardTitle),
                if (instructions.isNotEmpty)
                  Text(
                    instructions,
                    style: AppText.secondary.copyWith(color: AppColors.brown),
                  ),
                Text(
                  reminders,
                  style: AppText.secondary.copyWith(color: AppColors.brown),
                ),
                if (!active)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 4),
                    child: HealthTag(
                      ends != null && dateOnly(now).isAfter(ends)
                          ? l10n.medicineEnded(format.date(ends))
                          : starts != null
                          ? l10n.medicineStarts(format.date(starts))
                          : l10n.medicineNotActive,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (asNeeded && active)
            OutlinedButton(
              key: ValueKey('record-as-needed-${medication.id}'),
              style: smallOutlinedButton(),
              onPressed: () =>
                  showRecordDoseSheet(context, pet, medication: medication),
              child: Text(l10n.recordDose),
            )
          else
            const AppIcon(Icons.chevron_right_rounded, color: AppColors.brown),
        ],
      ),
    );
  }
}

/// A routine in the care plan. Its days are said in the owner's week.
class RoutineCard extends ConsumerWidget {
  const RoutineCard({
    super.key,
    required this.item,
    required this.kindLabel,
    required this.kindLabelInEnglish,
    required this.onTap,
  });

  final CarePlanItem item;

  /// What the routine's kind is called for this pet's species; `null` where
  /// the list around it says so.
  final String? kindLabel;
  final String kindLabelInEnglish;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FeatureGate(
    capability: 'health.schedule.view',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final format = HealthFormat.of(context);
    final week = ref.watch(weekSettingsProvider);
    final kind = kindLabel;
    return HealthCard(
      key: ValueKey('routine-${item.id}'),
      onTap: onTap,
      padding: const EdgeInsetsDirectional.only(
        start: 14,
        end: 10,
        top: 12,
        bottom: 12,
      ),
      child: Row(
        children: [
          IconDisc(
            careKindIcon(item.kind),
            color: careKindArea(item.kind).disc,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TypedText(item.title, style: AppText.cardTitle),
                Text(
                  format.dots([
                    // A routine named after its kind does not say it twice.
                    if (kind != null &&
                        !routineNamedAfterKind(
                          item.title,
                          kind,
                          kindLabelInEnglish,
                        ))
                      kind,
                    format.timeOfDay(item.time),
                    format.days(item.days, week),
                  ]),
                  style: AppText.secondary.copyWith(color: AppColors.brown),
                ),
                if (!item.active)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 4),
                    child: HealthTag(format.l10n.paused),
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
