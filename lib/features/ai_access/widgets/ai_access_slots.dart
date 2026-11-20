import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../../services/ai_access/state/ai_access_providers.dart';
import '../../../theme/app_area.dart';
import '../../settings/widgets/menu_entry.dart';
import '../ai_access_routes.dart';

/// The You page's Connected AI row: how many assistants are connected, or
/// an invitation to connect one.
class ConnectedAiMenuEntry extends ConsumerWidget {
  const ConnectedAiMenuEntry({super.key});

  static const entryKey = Key('you-connected-ai');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.aiAccessL10n;
    final active = ref.watch(aiAccessProvider).value?.active ?? const [];
    return MenuEntry(
      key: entryKey,
      icon: const Icon(Icons.auto_awesome_rounded),
      area: AppArea.you,
      title: l10n.title,
      subtitle: active.isEmpty
          ? l10n.youRowLine
          : l10n.youRowCount(active.length),
      subtitleMaxLines: 2,
      onTap: () => openConnectedAi(context),
    );
  }
}
