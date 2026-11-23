import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/l10n.dart';
import '../platform/app_version.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// "Version 2026.11.23.2": the installed app's version, small and quiet, so
/// a tester can say which build they have. Shows nothing until the phone
/// has told the version, or where it cannot (tests).
class AppVersionLabel extends ConsumerWidget {
  const AppVersionLabel({super.key, this.color = AppColors.brown});

  /// The text's colour: brown on the cream pages, white on the coral splash.
  final Color color;

  static const labelKey = Key('app-version');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider).value;
    if (version == null) return const SizedBox.shrink();
    return Text(
      context.l10n.aboutVersion(version),
      key: labelKey,
      textAlign: TextAlign.center,
      style: AppText.label.copyWith(color: color, fontWeight: FontWeight.w700),
    );
  }
}
