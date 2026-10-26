import '../../l10n/l10n.dart';
import '../../services/ai_access/data/ai_access_models.dart';

/// What a scope's switch says.
String scopeName(AiAccessL10n l10n, AiScope scope) => switch (scope) {
  AiScope.read => l10n.scopeRead,
  AiScope.careWrite => l10n.scopeCare,
  AiScope.healthWrite => l10n.scopeHealth,
  AiScope.chatWrite => l10n.scopeChat,
};

/// What a tool did, in the account's language ("Reminder added").
String toolName(AiAccessL10n l10n, String tool) => switch (tool) {
  'create_reminder' => l10n.toolCreateReminder,
  'schedule_health_event' => l10n.toolScheduleHealthEvent,
  'report_health_issue' => l10n.toolReportHealthIssue,
  'add_health_entry' => l10n.toolAddHealthEntry,
  'log_care_done' => l10n.toolLogCareDone,
  'send_chat_message' => l10n.toolSendChatMessage,
  _ => l10n.toolOther,
};

/// A connection's name, never blank.
String connectionName(AiConnection connection) =>
    connection.clientName.trim().isEmpty ? 'AI' : connection.clientName.trim();

/// What a failed Connected AI call says.
String aiAccessErrorText(AiAccessL10n l10n, Object error) {
  final failure = error is AiAccessException
      ? error.failure
      : AiAccessFailure.offline;
  return switch (failure) {
    AiAccessFailure.undoExpired => l10n.undoExpired,
    AiAccessFailure.notFound => l10n.errNotFound,
    AiAccessFailure.notAvailable ||
    AiAccessFailure.signIn => l10n.errNotAvailable,
    AiAccessFailure.offline => l10n.errOffline,
  };
}
