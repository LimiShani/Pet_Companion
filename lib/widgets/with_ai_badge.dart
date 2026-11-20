import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'app_icon.dart';

/// The small "with AI" pill on a reminder, a record, a note or a chat
/// message that a connected assistant made (`via_agent` on the row, see
/// docs/ai_access.md). Reads as a fact, not a warning: a sparkle on cream,
/// brown text.
class WithAiBadge extends StatelessWidget {
  const WithAiBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final label = context.aiAccessL10n.badge;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.cream,
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          border: Border.all(color: const Color(0xFFE7D9B5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppIcon(
              Icons.auto_awesome_rounded,
              size: 14,
              color: AppColors.brown,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: AppText.label.copyWith(color: AppColors.brown),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
