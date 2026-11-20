import '../../../access/feature_gate.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_config.dart';
import '../../../l10n/l10n.dart';
import '../../../models/pet.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/coral_header.dart';
import '../../../widgets/primary_button.dart';
import '../../../widgets/unsaved_changes_guard.dart';
import '../../../services/pet_records/data/health_models.dart';
import '../../../services/pet_records/data/species_settings.dart';
import '../../../presentation/health_format.dart';
import '../../../presentation/health_strings.dart';
import '../../../services/pet_records/state/health_providers.dart';
import '../../../presentation/health_widgets.dart';
import '../../../presentation/more_details.dart';
import 'attachments.dart';

/// Opens the add / edit record page over the whole app. Returns the saved
/// record, or `null` when the owner went back or deleted it.
///
/// [kind] preselects the kind of a new record. [planned] starts a new
/// record on tomorrow morning, which saves it as an upcoming item.
Future<HealthRecord?> openRecordForm(
  BuildContext context,
  Pet pet, {
  HealthRecord? record,
  RecordKind? kind,
  bool planned = false,
}) => pushHealthPage<HealthRecord>(
  context,
  RecordFormScreen(pet: pet, record: record, kind: kind, planned: planned),
);

/// One form for every kind of record; the fields follow the kind. Only the
/// title is required. A date that is still ahead saves the record as an
/// upcoming item in the Schedule; any other date puts it in the History.
class RecordFormScreen extends ConsumerStatefulWidget {
  const RecordFormScreen({
    super.key,
    required this.pet,
    this.record,
    this.kind,
    this.planned = false,
  });

  final Pet pet;

  /// The record being edited, or `null` to add one.
  final HealthRecord? record;
  final RecordKind? kind;
  final bool planned;

  @override
  ConsumerState<RecordFormScreen> createState() => _RecordFormScreenState();
}

class _RecordFormScreenState extends ConsumerState<RecordFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.record?.title ?? '');
  late final _product = TextEditingController(
    text: widget.record?.productName ?? '',
  );
  late final _clinic = TextEditingController(text: widget.record?.clinic ?? '');
  late final _notes = TextEditingController(text: widget.record?.notes ?? '');
  late final _cost = TextEditingController(
    text: _costText(widget.record?.costAmount),
  );
  late RecordKind _kind;
  late DateTime _day;
  late TimeOfDay _time;
  DateTime? _nextDue;
  final _pending = <PickedFile>[];
  final _previews = <PickedFile, Future<Uint8List>>{};
  bool _saving = false;

  /// Whether "More details" is open. An edited record opens it when a
  /// field folded in it has something in it.
  late bool _moreOpen;

  /// Whether the edited record's files were seen yet: the first time they
  /// are, "More details" opens to show them.
  bool _documentsSeen = false;

  /// The fields a failed save scrolls to.
  final _titleAnchor = GlobalKey();
  final _nextDueAnchor = GlobalKey();
  final _costAnchor = GlobalKey();
  final _notesAnchor = GlobalKey();

  /// The fields as the page opened, to tell whether anything changed.
  late final List<Object?> _initial;

  /// What is wrong: a message of the form, or what saving threw (worded
  /// when it is shown).
  Object? _error;

  /// The id of the record this form has stored: the edited record's, or a
  /// new record's once it was saved and only its follow-up failed, so that
  /// saving again updates it instead of storing it twice.
  late String _storedId = widget.record?.id ?? '';

  bool get _editing => widget.record != null;
  String get _petId => widget.pet.id;

  /// An existing record keeps its own currency; a new cost is in the app's.
  String get _currency =>
      widget.record?.costCurrency ?? AppConfig.defaultCurrency;

  static String _costText(double? amount) =>
      amount == null ? '' : formatNumber(amount, decimals: 2);
  DateTime get _now => ref.read(healthClockProvider)();
  DateTime get _at => atTime(_day, _time);
  bool get _ahead => _at.isAfter(_now);

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    final now = _now;
    if (record != null) {
      _kind = record.kind;
      _day = dateOnly(record.when);
      _time = TimeOfDay.fromDateTime(record.when);
      _nextDue = record.nextDueOn;
    } else {
      _kind =
          widget.kind ??
          SpeciesSettings.of(widget.pet.species).recordKinds.first;
      if (widget.planned) {
        _day = addDays(now, 1);
        _time = const TimeOfDay(hour: 9, minute: 0);
      } else {
        _day = dateOnly(now);
        _time = TimeOfDay.fromDateTime(now);
      }
    }
    _moreOpen =
        record != null &&
        ((record.kind.hasProduct && record.productName.trim().isNotEmpty) ||
            record.nextDueOn != null ||
            // A planned record shows its vet above the fold.
            (!_ahead && record.clinic.trim().isNotEmpty) ||
            record.costAmount != null ||
            record.notes.trim().isNotEmpty);
    _initial = _fields();
  }

  List<Object?> _fields() => [
    for (final c in [_title, _product, _clinic, _notes, _cost]) c.text,
    _kind,
    _day,
    _time,
    _nextDue,
    _pending.length,
  ];

  bool get _dirty => !_saving && !listEquals(_fields(), _initial);

  @override
  void dispose() {
    for (final c in [_title, _product, _clinic, _notes, _cost]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDay() async {
    final now = _now;
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 30),
      lastDate: DateTime(now.year + 10, 12, 31),
      currentDate: now,
      helpText: context.healthL10n.fieldDate,
    );
    if (picked != null && mounted) setState(() => _day = dateOnly(picked));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: context.healthL10n.fieldTime,
    );
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _pickNextDue() async {
    final now = _now;
    final first = addDays(_day, 1);
    final current = _nextDue;
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && !current.isBefore(first)
          ? current
          : first,
      firstDate: first,
      lastDate: DateTime(now.year + 20, 12, 31),
      currentDate: now,
      helpText: context.healthL10n.nextDueHelp,
    );
    if (picked != null && mounted) setState(() => _nextDue = dateOnly(picked));
  }

  Future<void> _attach() async {
    final file = await pickAttachment(context);
    if (file == null || !mounted) return;
    final record = widget.record;
    if (record == null) {
      setState(() => _pending.add(file));
      return;
    }
    try {
      await ref
          .read(healthDocumentsProvider(_petId).notifier)
          .add(record.id, file);
    } catch (error) {
      if (mounted) showHealthSnack(context, healthErrorOf(context, error));
    }
  }

  Future<void> _removeDocument(HealthDocument document) async {
    final confirmed = await confirmDelete(
      context,
      title: context.healthL10n.removeFileTitle,
      message: context.healthL10n.removeFileMessage(document.fileName),
      confirmLabel: context.healthL10n.remove,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(healthDocumentsProvider(_petId).notifier).remove(document);
    } catch (error) {
      if (mounted) showHealthSnack(context, healthErrorOf(context, error));
    }
  }

  String? _titleProblem(String? value) {
    final l10n = context.healthL10n;
    final v = value?.trim() ?? '';
    if (v.isEmpty) return l10n.validRecordTitle;
    if (v.length > 120) return l10n.validTitleTooLong(120);
    return null;
  }

  String? _costProblem(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return null;
    return parseMoney(v) == null ? context.healthL10n.validAmount : null;
  }

  String? _notesProblem(String? value) =>
      (value?.length ?? 0) > 4000 ? context.healthL10n.validNotesTooLong : null;

  /// Opens "More details" when a field folded in it is wrong, and scrolls
  /// to [anchor], the first wrong field on the page.
  void _revealFolded(GlobalKey anchor) {
    if (_moreOpen) return;
    setState(() => _moreOpen = true);
    MoreDetails.scrollToOnceOpen(anchor);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      final cost = _costProblem(_cost.text) != null;
      final notes = _notesProblem(_notes.text) != null;
      if (cost || notes) {
        _revealFolded(
          _titleProblem(_title.text) != null
              ? _titleAnchor
              : cost
              ? _costAnchor
              : _notesAnchor,
        );
      }
      return;
    }
    final ahead = _ahead;
    final nextDue = _kind.hasNextDue && !ahead ? _nextDue : null;
    if (nextDue != null && !nextDue.isAfter(_day)) {
      setState(() => _error = context.healthL10n.validNextDueAfter);
      _revealFolded(_nextDueAnchor);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final at = _at;
    try {
      final saved = await ref
          .read(healthRecordsProvider(_petId).notifier)
          .save(
            HealthRecord(
              id: _storedId,
              petId: _petId,
              kind: _kind,
              title: _title.text.trim(),
              notes: _notes.text.trim(),
              scheduledAt: at,
              doneAt: ahead ? null : at,
              clinic: _clinic.text.trim(),
              productName: _kind.hasProduct ? _product.text.trim() : '',
              nextDueOn: nextDue,
              followUpOf: widget.record?.followUpOf,
              costAmount: _cost.text.trim().isEmpty
                  ? null
                  : parseMoney(_cost.text),
              costCurrency: _currency,
            ),
          );
      Object? fileProblem;
      for (final file in _pending) {
        try {
          await ref
              .read(healthDocumentsProvider(_petId).notifier)
              .add(saved.id, file);
        } catch (error) {
          fileProblem = error;
        }
      }
      if (!mounted) return;
      if (fileProblem != null) {
        showHealthSnack(
          context,
          context.healthL10n.savedButFileNotAttached(
            healthErrorOf(context, fileProblem),
          ),
        );
      }
      Navigator.of(context).pop(saved);
    } catch (error) {
      if (error is FollowUpNotSaved) _storedId = error.saved.id;
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error;
        });
      }
    }
  }

  Future<void> _delete() async {
    final record = widget.record!;
    final confirmed = await confirmDelete(
      context,
      title: context.healthL10n.deleteRecordTitle,
      message: context.healthL10n.deleteRecordMessage(record.title),
    );
    if (!confirmed || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref.read(healthRecordsProvider(_petId).notifier).delete(record);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FeatureGate(
    capability: 'health.records.edit',
    hidden: false,
    builder: (context) =>
        Consumer(builder: (context, ref, _) => _buildAuthorized(context, ref)),
  );

  Widget _buildAuthorized(BuildContext context, WidgetRef ref) {
    final record = widget.record;
    final kinds = SpeciesSettings.of(widget.pet.species).recordKinds;
    final ahead = _ahead;
    final documents = record == null
        ? const <HealthDocument>[]
        : [
            for (final d
                in ref.watch(healthDocumentsProvider(_petId)).value ??
                    const <HealthDocument>[])
              if (d.recordId == record.id) d,
          ];
    final given = _kind.hasNextDue || _kind == RecordKind.medicine;
    final l10n = context.healthL10n;
    final format = HealthFormat.of(context);
    final error = _error;
    if (!_documentsSeen && documents.isNotEmpty) {
      _documentsSeen = true;
      _moreOpen = true;
    }
    final clinic = TextFormField(
      key: const Key('record-clinic'),
      controller: _clinic,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(labelText: l10n.vetOrClinicOptional),
    );

    final page = HealthPage(
      petId: _petId,
      title: _editing
          ? l10n.editRecord
          : widget.planned
          ? l10n.newAppointment
          : l10n.newRecord,
      actions: [
        if (_editing)
          CoralHeaderAction(
            icon: Icons.delete_outline_rounded,
            tooltip: l10n.deleteRecord,
            onPressed: _saving ? null : _delete,
          ),
      ],
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormLabel(l10n.whatKindOfRecord),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final kind in kinds)
                  ChoiceChip(
                    key: ValueKey('kind-${kind.name}'),
                    label: Text(l10n.recordKind(kind)),
                    selected: kind == _kind,
                    onSelected: (_) => setState(() => _kind = kind),
                  ),
              ],
            ),
            FormLabel(l10n.details),
            KeyedSubtree(
              key: _titleAnchor,
              child: TextFormField(
                key: const Key('record-title'),
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: l10n.fieldTitle),
                validator: _titleProblem,
              ),
            ),
            const SizedBox(height: 10),
            PickerTile(
              key: const Key('record-date'),
              icon: Icons.event_rounded,
              label: ahead
                  ? l10n.plannedFor
                  : given
                  ? l10n.dateGiven
                  : l10n.fieldDate,
              value: format.date(_day),
              onTap: _pickDay,
            ),
            const SizedBox(height: 10),
            PickerTile(
              key: const Key('record-time'),
              icon: Icons.schedule_rounded,
              label: l10n.fieldTime,
              value: format.timeOfDay(_time),
              onTap: _pickTime,
            ),
            if (ahead) ...[
              const SizedBox(height: 6),
              FinePrint(l10n.recordAheadNote, center: false),
              const SizedBox(height: 10),
              clinic,
            ],
            const SizedBox(height: 8),
            MoreDetails(
              expanded: _moreOpen,
              onToggle: () => setState(() => _moreOpen = !_moreOpen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 4),
                  if (_kind.hasProduct) ...[
                    TextFormField(
                      key: const Key('record-product'),
                      controller: _product,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.productOptional,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_kind.hasNextDue && !ahead) ...[
                    KeyedSubtree(
                      key: _nextDueAnchor,
                      child: PickerTile(
                        key: const Key('record-next-due'),
                        icon: Icons.event_repeat_rounded,
                        label: l10n.nextDueOptional,
                        value: _nextDue == null
                            ? l10n.notSet
                            : format.date(_nextDue!),
                        placeholder: _nextDue == null,
                        onTap: _pickNextDue,
                        onClear: _nextDue == null
                            ? null
                            : () => setState(() => _nextDue = null),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FinePrint(l10n.nextDueNote, center: false),
                    const SizedBox(height: 10),
                  ],
                  if (!ahead) ...[clinic, const SizedBox(height: 10)],
                  KeyedSubtree(
                    key: _costAnchor,
                    child: TextFormField(
                      key: const Key('record-cost'),
                      controller: _cost,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                      ],
                      textInputAction: TextInputAction.next,
                      // An amount: left to right on every screen, beside its
                      // sign.
                      textDirection: TextDirection.ltr,
                      textAlign: context.isRtl
                          ? TextAlign.end
                          : TextAlign.start,
                      decoration: InputDecoration(
                        labelText: ahead
                            ? l10n.expectedCostOptional
                            : l10n.costOptional,
                        prefixText: '${currencySymbol(_currency)} ',
                      ),
                      validator: _costProblem,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FinePrint(
                    ahead ? l10n.costNoteExpected : l10n.costNotePaid,
                    center: false,
                  ),
                  const SizedBox(height: 10),
                  KeyedSubtree(
                    key: _notesAnchor,
                    child: TextFormField(
                      key: const Key('record-notes'),
                      controller: _notes,
                      minLines: 2,
                      maxLines: 6,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: l10n.notesOptional,
                        hintText: l10n.notesHint,
                      ),
                      validator: _notesProblem,
                    ),
                  ),
                  FormLabel(l10n.attachments),
                  for (final document in documents)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 8),
                      child: DocumentRow(
                        document: document,
                        onRemove: () => _removeDocument(document),
                      ),
                    ),
                  for (final file in _pending)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 8),
                      child: AttachmentRow(
                        name: file.name,
                        sizeBytes: file.bytes.length,
                        isPdf: file.mimeType == 'application/pdf',
                        bytes: _previews.putIfAbsent(
                          file,
                          () => Future.value(file.bytes),
                        ),
                        onRemove: () => setState(() => _pending.remove(file)),
                      ),
                    ),
                  OutlinedButton.icon(
                    key: const Key('record-attach'),
                    onPressed: _saving ? null : _attach,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(kHealthTapTarget),
                    ),
                    icon: const AppIcon(Icons.attach_file_rounded),
                    label: Text(l10n.addPhotoOrPdf),
                  ),
                ],
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error is String ? error : format.error(error),
                style: AppText.body.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 22),
            PrimaryButton(
              label: l10n.saveRecord,
              loading: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([_title, _product, _clinic, _notes, _cost]),
      builder: (context, child) =>
          UnsavedChangesGuard(dirty: _dirty, child: child!),
      child: page,
    );
  }
}
