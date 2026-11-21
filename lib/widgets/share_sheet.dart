import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/l10n.dart';
import '../platform/share_targets.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'app_icon.dart';
import 'app_toast.dart';

/// Where the sheet remembers the app used last, so it comes first.
const lastShareTargetKey = 'share.lastTarget';

/// Every Share button of the app: "Share with friends", a preview of what
/// goes out, then WhatsApp, Telegram and Messenger (those the phone has),
/// Copy, and More (the phone's own sheet).
Future<void> showShareSheet(BuildContext context, ShareContent content) =>
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheetStyle(context),
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          24,
        ),
        child: ShareSheet(content: content),
      ),
    );

class ShareSheet extends StatelessWidget {
  const ShareSheet({super.key, required this.content});

  final ShareContent content;

  static const previewKey = Key('share-preview');

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 12),
          child: Text(l10n.shareSheetTitle, style: AppText.sectionTitle),
        ),
        Container(
          key: previewKey,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(AppSpacing.fieldRadius),
          ),
          child: Text(
            content.message,
            style: AppText.body,
            maxLines: 6,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 16),
        ShareTargetsRow(content: content),
      ],
    );
  }
}

/// The row of share tiles. Tapping one closes the sheet it sits in, then
/// opens the other app with the message typed.
class ShareTargetsRow extends ConsumerStatefulWidget {
  const ShareTargetsRow({super.key, required this.content});

  final ShareContent content;

  static Key targetKey(ShareTarget target) => Key('share-${target.name}');
  static const copyKey = Key('share-copy');
  static const moreKey = Key('share-more');

  @override
  ConsumerState<ShareTargetsRow> createState() => _ShareTargetsRowState();
}

class _ShareTargetsRowState extends ConsumerState<ShareTargetsRow> {
  Set<ShareTarget> _installed = const {};

  @override
  void initState() {
    super.initState();
    ref.read(shareLauncherProvider).installed().then((found) {
      if (mounted) setState(() => _installed = found);
    });
  }

  /// The apps this phone has, the one used last first.
  List<ShareTarget> get _targets {
    final last = ref.read(settingsStoreProvider).read(lastShareTargetKey);
    final targets = [
      for (final target in ShareTarget.values)
        if (_installed.contains(target)) target,
    ];
    final used = targets.where((t) => t.name == last).firstOrNull;
    if (used != null) {
      targets
        ..remove(used)
        ..insert(0, used);
    }
    return targets;
  }

  Future<void> _open(ShareTarget target) async {
    final launcher = ref.read(shareLauncherProvider);
    final store = ref.read(settingsStoreProvider);
    final content = widget.content;
    Navigator.of(context).pop();
    unawaited(store.write(lastShareTargetKey, target.name));
    // Messenger takes no words without a link, and an app may refuse:
    // the phone's own sheet still has it.
    if (!await launcher.openIn(target, content)) {
      await launcher.shareWithPhone(content);
    }
  }

  Future<void> _copy() async {
    final launcher = ref.read(shareLauncherProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final copied = context.l10n.shareCopied;
    Navigator.of(context).pop();
    await launcher.copy(widget.content.message);
    if (messenger != null) {
      showAppToastOn(messenger, copied, kind: AppToastKind.success);
    }
  }

  Future<void> _more() async {
    final launcher = ref.read(shareLauncherProvider);
    Navigator.of(context).pop();
    await launcher.shareWithPhone(widget.content);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: 4,
      runSpacing: 12,
      children: [
        for (final target in _targets)
          _Tile(
            key: ShareTargetsRow.targetKey(target),
            label: shareTargetName(target),
            icon: _icon(target),
            color: _color(target),
            onTap: () => _open(target),
          ),
        _Tile(
          key: ShareTargetsRow.copyKey,
          label: l10n.shareCopy,
          icon: Icons.copy_rounded,
          color: AppColors.yellow,
          iconColor: AppColors.ink,
          onTap: _copy,
        ),
        _Tile(
          key: ShareTargetsRow.moreKey,
          label: l10n.shareMore,
          icon: Icons.more_horiz_rounded,
          color: AppColors.white,
          iconColor: AppColors.ink,
          onTap: _more,
        ),
      ],
    );
  }
}

/// The apps' own names, the same in every language.
String shareTargetName(ShareTarget target) => switch (target) {
  ShareTarget.whatsApp => 'WhatsApp',
  ShareTarget.telegram => 'Telegram',
  ShareTarget.messenger => 'Messenger',
};

IconData _icon(ShareTarget target) => switch (target) {
  ShareTarget.whatsApp => Icons.chat_rounded,
  ShareTarget.telegram => Icons.send_rounded,
  ShareTarget.messenger => Icons.forum_rounded,
};

// Each app's colour, deep enough that a white icon passes 3:1.
Color _color(ShareTarget target) => switch (target) {
  ShareTarget.whatsApp => const Color(0xFF1F7A4D),
  ShareTarget.telegram => const Color(0xFF1F7AB8),
  ShareTarget.messenger => const Color(0xFF6E44D0),
};

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.iconColor = AppColors.white,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.fieldRadius),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 62),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: color == AppColors.white
                        ? Border.all(color: AppColors.neutral, width: 1.5)
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: AppIcon(icon, color: iconColor, size: 24),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: AppText.label.copyWith(color: AppColors.ink),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
