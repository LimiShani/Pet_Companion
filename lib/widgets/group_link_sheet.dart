import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/l10n.dart';
import '../platform/group_links.dart';
import '../platform/share_targets.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'app_icon.dart';
import 'app_toast.dart';
import 'primary_button.dart';

/// The sheet where an ad's author or a household's owner pastes the
/// invite link of a WhatsApp or Telegram group they made: what to copy in
/// WhatsApp, a field (with Paste), who will see it ([audience]), Save, and
/// Remove when there is a link. [save] gets the tidied link, or null to
/// remove it, and throws when the server refuses.
Future<void> showGroupLinkSheet(
  BuildContext context, {
  required String? current,
  required String audience,
  required Future<void> Function(String? link) save,
}) => showModalBottomSheet<void>(
  context: context,
  sheetAnimationStyle: AppMotion.sheetStyle(context),
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        24,
      ),
      child: GroupLinkSheet(current: current, audience: audience, save: save),
    ),
  ),
);

class GroupLinkSheet extends ConsumerStatefulWidget {
  const GroupLinkSheet({
    super.key,
    required this.current,
    required this.audience,
    required this.save,
  });

  final String? current;
  final String audience;
  final Future<void> Function(String? link) save;

  static const fieldKey = Key('group-link-field');
  static const pasteKey = Key('group-link-paste');
  static const saveKey = Key('group-link-save');
  static const removeKey = Key('group-link-remove');

  @override
  ConsumerState<GroupLinkSheet> createState() => _GroupLinkSheetState();
}

class _GroupLinkSheetState extends ConsumerState<GroupLinkSheet> {
  late final _field = TextEditingController(text: widget.current ?? '');
  bool _busy = false;
  bool _showProblem = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || !mounted) return;
    setState(() {
      // WhatsApp copies a whole sentence; keep only the link when there is one.
      _field.text = groupInviteLink(text) ?? text.trim();
      _showProblem = false;
    });
  }

  Future<void> _send(String? link) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await widget.save(link);
      navigator.pop();
      if (messenger != null) {
        showAppToastOn(
          messenger,
          link == null ? l10n.groupLinkRemoved : l10n.groupLinkSaved,
          kind: AppToastKind.success,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (messenger != null) showAppToastOn(messenger, l10n.groupLinkFailed);
    }
  }

  void _save() {
    final link = groupInviteLink(_field.text);
    if (link == null) {
      setState(() => _showProblem = true);
      return;
    }
    _field.text = link;
    _send(link);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text(l10n.groupLinkTitle, style: AppText.sectionTitle),
        ),
        Text(
          l10n.groupLinkHelp,
          style: AppText.body.copyWith(color: AppColors.brown),
        ),
        const SizedBox(height: 16),
        TextField(
          key: GroupLinkSheet.fieldKey,
          controller: _field,
          enabled: !_busy,
          keyboardType: TextInputType.url,
          autocorrect: false,
          textDirection: TextDirection.ltr,
          onChanged: (_) {
            if (_showProblem) setState(() => _showProblem = false);
          },
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            labelText: l10n.groupLinkLabel,
            hintText: 'https://chat.whatsapp.com/…',
            errorText: _showProblem ? l10n.groupLinkBad : null,
            errorMaxLines: 3,
            suffixIcon: TextButton(
              key: GroupLinkSheet.pasteKey,
              onPressed: _busy ? null : _paste,
              child: Text(l10n.groupLinkPaste),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.audience,
          style: AppText.secondary.copyWith(color: AppColors.brown),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          key: GroupLinkSheet.saveKey,
          label: l10n.groupLinkSave,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
        if (widget.current != null) ...[
          const SizedBox(height: 8),
          TextButton(
            key: GroupLinkSheet.removeKey,
            onPressed: _busy ? null : () => _send(null),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: Text(l10n.groupLinkRemove),
          ),
        ],
      ],
    );
  }
}

/// "Open the WhatsApp group" (or Telegram): opens [link] in its app.
class GroupLinkButton extends ConsumerWidget {
  const GroupLinkButton({super.key, required this.link, this.filled = false});

  final String link;

  /// A filled button where it is the page's main action.
  final bool filled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final label = Text(
      groupAppOf(link) == GroupApp.whatsApp
          ? l10n.groupOpenWhatsApp
          : l10n.groupOpenTelegram,
    );
    const icon = AppIcon(Icons.groups_rounded);
    Future<void> open() async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      final failed = l10n.groupOpenFailed;
      final opened = await ref
          .read(shareLauncherProvider)
          .openLink(Uri.parse(link));
      if (!opened && messenger != null) showAppToastOn(messenger, failed);
    }

    const size = Size(0, 48);
    return filled
        ? FilledButton.icon(
            onPressed: open,
            style: FilledButton.styleFrom(minimumSize: size),
            icon: icon,
            label: label,
          )
        : OutlinedButton.icon(
            onPressed: open,
            style: OutlinedButton.styleFrom(minimumSize: size),
            icon: icon,
            label: label,
          );
  }
}
