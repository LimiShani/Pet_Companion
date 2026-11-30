// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'ai_access_l10n.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AiAccessL10nEn extends AiAccessL10n {
  AiAccessL10nEn([String locale = 'en']) : super(locale);

  @override
  String get title => 'Connected AI';

  @override
  String get youRowLine => 'Let an assistant add reminders and notes for you';

  @override
  String youRowCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count assistants connected',
      one: '1 assistant connected',
    );
    return '$_temp0';
  }

  @override
  String get sectionAssistants => 'Assistants';

  @override
  String get sectionDisconnected => 'Disconnected';

  @override
  String get emptyTitle => 'No assistant connected yet';

  @override
  String get emptyMessage => 'Connect Claude or another assistant to add reminders and notes by talking to it.';

  @override
  String get loadFailed => 'Could not load your connections';

  @override
  String connectedOn(String date) {
    return 'Connected $date';
  }

  @override
  String lastUsed(String date) {
    return 'Last used $date';
  }

  @override
  String get neverUsed => 'Not used yet';

  @override
  String disconnectedOn(String date) {
    return 'Disconnected $date';
  }

  @override
  String get disconnectedTag => 'Disconnected';

  @override
  String get badge => 'with AI';

  @override
  String get scopeRead => 'See pets and today\'s plan';

  @override
  String get scopeCare => 'Add reminders and log care';

  @override
  String get scopeHealth => 'Add health notes';

  @override
  String get scopeChat => 'Send chat messages';

  @override
  String get scopeChatDetail => 'In your private chats only. Messages are marked \"with AI\".';

  @override
  String get sectionScopes => 'What it may do';

  @override
  String get sectionActivity => 'What it did';

  @override
  String get activityEmpty => 'Nothing yet. Whatever it adds shows here, with Undo for a day.';

  @override
  String get undo => 'Undo';

  @override
  String get undone => 'Undone';

  @override
  String get undoneSnack => 'Undone.';

  @override
  String get undoExpired => 'Too late to undo this one; change it in the app instead.';

  @override
  String get disconnect => 'Disconnect';

  @override
  String disconnectConfirmTitle(String name) {
    return 'Disconnect $name?';
  }

  @override
  String get disconnectConfirmBody => 'It will not be able to act in WeGotPets any more. What it added stays.';

  @override
  String get disconnectAction => 'Disconnect';

  @override
  String disconnectedSnack(String name) {
    return '$name is disconnected.';
  }

  @override
  String get howToTitle => 'How to connect';

  @override
  String get howToIntro => 'Give your assistant this address. It will ask you to sign in to WeGotPets and choose what it may do.';

  @override
  String get serverUrlLabel => 'Server address';

  @override
  String get copy => 'Copy';

  @override
  String get copiedSnack => 'Copied.';

  @override
  String get stepClaudeAi => 'Claude.ai: Settings, Connectors, Add custom connector, paste the address.';

  @override
  String get stepClaudeCode => 'Claude Code: claude mcp add --transport http wegotpets <address>';

  @override
  String get stepChatGpt => 'ChatGPT: Settings, Connectors, Add, paste the address.';

  @override
  String get toolCreateReminder => 'Reminder added';

  @override
  String get toolScheduleHealthEvent => 'Health event planned';

  @override
  String get toolReportHealthIssue => 'Problem followed';

  @override
  String get toolAddHealthEntry => 'Health entry added';

  @override
  String get toolLogCareDone => 'Care logged';

  @override
  String get toolSendChatMessage => 'Chat message sent';

  @override
  String get toolOther => 'Action';

  @override
  String get errOffline => 'Check your connection and try again.';

  @override
  String get errNotAvailable => 'Connected AI is not available right now.';

  @override
  String get errNotFound => 'This is gone already.';
}
