/// Connected AI: the assistants the account let in. Design and owner
/// steps: docs/ai_access.md; database: 0039_ai_access.sql.
library;

export '../../services/ai_access/data/ai_access_models.dart';
export '../../services/ai_access/data/ai_access_repository.dart';
export '../../services/ai_access/data/fake_ai_access_repository.dart';
export '../../services/ai_access/state/ai_access_providers.dart';
export 'ai_access_routes.dart';
export 'ai_access_words.dart';
export 'connected_ai_screen.dart';
export 'connection_screen.dart';
export 'module.dart';
export 'widgets/ai_access_slots.dart';
