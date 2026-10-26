import '../../platform/feature_module.dart';
import '../../platform/feature_ui.dart';
import '../../services/ai_access/state/ai_access_providers.dart';
import '../settings/you_screen.dart' show YouScreen;
import 'ai_access_routes.dart';
import 'widgets/ai_access_slots.dart';

/// Connected AI: the assistants the account let in (Claude, ChatGPT...),
/// what they may do and what they did. The Connected AI page (from the You
/// page) and one page per connection. Design: docs/ai_access.md.
final aiAccessModule = FeatureModule(
  id: 'ai_access',
  routes: aiAccessRoutes,
  slots: {
    YouScreen.aiSlot: FeatureSlot(
      capability: AiAccessCapabilities.connect,
      build: (c, r) => const ConnectedAiMenuEntry(),
    ),
  },
  actions: {
    'connected-ai': FeatureAction.task(
      capability: AiAccessCapabilities.connect,
      open: (c, r) => openConnectedAi(c),
    ),
  },
);
