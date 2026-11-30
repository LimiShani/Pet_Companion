import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'ai_access_l10n_en.dart';
import 'ai_access_l10n_he.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AiAccessL10n
/// returned by `AiAccessL10n.of(context)`.
///
/// Applications need to include `AiAccessL10n.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/ai_access_l10n.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AiAccessL10n.localizationsDelegates,
///   supportedLocales: AiAccessL10n.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AiAccessL10n.supportedLocales
/// property.
abstract class AiAccessL10n {
  AiAccessL10n(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AiAccessL10n of(BuildContext context) {
    return Localizations.of<AiAccessL10n>(context, AiAccessL10n)!;
  }

  static const LocalizationsDelegate<AiAccessL10n> delegate = _AiAccessL10nDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('he')
  ];

  /// The feature's name: the AI assistants the account let in. A row on the You page and the page's header.
  ///
  /// In en, this message translates to:
  /// **'Connected AI'**
  String get title;

  /// The You page's row while no assistant is connected.
  ///
  /// In en, this message translates to:
  /// **'Let an assistant add reminders and notes for you'**
  String get youRowLine;

  /// No description provided for @youRowCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 assistant connected} other{{count} assistants connected}}'**
  String youRowCount(int count);

  /// No description provided for @sectionAssistants.
  ///
  /// In en, this message translates to:
  /// **'Assistants'**
  String get sectionAssistants;

  /// No description provided for @sectionDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get sectionDisconnected;

  /// No description provided for @emptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No assistant connected yet'**
  String get emptyTitle;

  /// No description provided for @emptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Connect Claude or another assistant to add reminders and notes by talking to it.'**
  String get emptyMessage;

  /// No description provided for @loadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your connections'**
  String get loadFailed;

  /// No description provided for @connectedOn.
  ///
  /// In en, this message translates to:
  /// **'Connected {date}'**
  String connectedOn(String date);

  /// No description provided for @lastUsed.
  ///
  /// In en, this message translates to:
  /// **'Last used {date}'**
  String lastUsed(String date);

  /// No description provided for @neverUsed.
  ///
  /// In en, this message translates to:
  /// **'Not used yet'**
  String get neverUsed;

  /// No description provided for @disconnectedOn.
  ///
  /// In en, this message translates to:
  /// **'Disconnected {date}'**
  String disconnectedOn(String date);

  /// No description provided for @disconnectedTag.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get disconnectedTag;

  /// The small pill on a reminder, a note or a message an assistant made.
  ///
  /// In en, this message translates to:
  /// **'with AI'**
  String get badge;

  /// No description provided for @scopeRead.
  ///
  /// In en, this message translates to:
  /// **'See pets and today\'s plan'**
  String get scopeRead;

  /// No description provided for @scopeCare.
  ///
  /// In en, this message translates to:
  /// **'Add reminders and log care'**
  String get scopeCare;

  /// No description provided for @scopeHealth.
  ///
  /// In en, this message translates to:
  /// **'Add health notes'**
  String get scopeHealth;

  /// No description provided for @scopeChat.
  ///
  /// In en, this message translates to:
  /// **'Send chat messages'**
  String get scopeChat;

  /// No description provided for @scopeChatDetail.
  ///
  /// In en, this message translates to:
  /// **'In your private chats only. Messages are marked \"with AI\".'**
  String get scopeChatDetail;

  /// No description provided for @sectionScopes.
  ///
  /// In en, this message translates to:
  /// **'What it may do'**
  String get sectionScopes;

  /// No description provided for @sectionActivity.
  ///
  /// In en, this message translates to:
  /// **'What it did'**
  String get sectionActivity;

  /// No description provided for @activityEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet. Whatever it adds shows here, with Undo for a day.'**
  String get activityEmpty;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @undone.
  ///
  /// In en, this message translates to:
  /// **'Undone'**
  String get undone;

  /// No description provided for @undoneSnack.
  ///
  /// In en, this message translates to:
  /// **'Undone.'**
  String get undoneSnack;

  /// No description provided for @undoExpired.
  ///
  /// In en, this message translates to:
  /// **'Too late to undo this one; change it in the app instead.'**
  String get undoExpired;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @disconnectConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect {name}?'**
  String disconnectConfirmTitle(String name);

  /// No description provided for @disconnectConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'It will not be able to act in WeGotPets any more. What it added stays.'**
  String get disconnectConfirmBody;

  /// No description provided for @disconnectAction.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnectAction;

  /// No description provided for @disconnectedSnack.
  ///
  /// In en, this message translates to:
  /// **'{name} is disconnected.'**
  String disconnectedSnack(String name);

  /// No description provided for @howToTitle.
  ///
  /// In en, this message translates to:
  /// **'How to connect'**
  String get howToTitle;

  /// No description provided for @howToIntro.
  ///
  /// In en, this message translates to:
  /// **'Give your assistant this address. It will ask you to sign in to WeGotPets and choose what it may do.'**
  String get howToIntro;

  /// No description provided for @serverUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get serverUrlLabel;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copiedSnack.
  ///
  /// In en, this message translates to:
  /// **'Copied.'**
  String get copiedSnack;

  /// No description provided for @stepClaudeAi.
  ///
  /// In en, this message translates to:
  /// **'Claude.ai: Settings, Connectors, Add custom connector, paste the address.'**
  String get stepClaudeAi;

  /// No description provided for @stepClaudeCode.
  ///
  /// In en, this message translates to:
  /// **'Claude Code: claude mcp add --transport http wegotpets <address>'**
  String get stepClaudeCode;

  /// No description provided for @stepChatGpt.
  ///
  /// In en, this message translates to:
  /// **'ChatGPT: Settings, Connectors, Add, paste the address.'**
  String get stepChatGpt;

  /// No description provided for @toolCreateReminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder added'**
  String get toolCreateReminder;

  /// No description provided for @toolScheduleHealthEvent.
  ///
  /// In en, this message translates to:
  /// **'Health event planned'**
  String get toolScheduleHealthEvent;

  /// No description provided for @toolReportHealthIssue.
  ///
  /// In en, this message translates to:
  /// **'Problem followed'**
  String get toolReportHealthIssue;

  /// No description provided for @toolAddHealthEntry.
  ///
  /// In en, this message translates to:
  /// **'Health entry added'**
  String get toolAddHealthEntry;

  /// No description provided for @toolLogCareDone.
  ///
  /// In en, this message translates to:
  /// **'Care logged'**
  String get toolLogCareDone;

  /// No description provided for @toolSendChatMessage.
  ///
  /// In en, this message translates to:
  /// **'Chat message sent'**
  String get toolSendChatMessage;

  /// No description provided for @toolOther.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get toolOther;

  /// No description provided for @errOffline.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get errOffline;

  /// No description provided for @errNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Connected AI is not available right now.'**
  String get errNotAvailable;

  /// No description provided for @errNotFound.
  ///
  /// In en, this message translates to:
  /// **'This is gone already.'**
  String get errNotFound;
}

class _AiAccessL10nDelegate extends LocalizationsDelegate<AiAccessL10n> {
  const _AiAccessL10nDelegate();

  @override
  Future<AiAccessL10n> load(Locale locale) {
    return SynchronousFuture<AiAccessL10n>(lookupAiAccessL10n(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'he'].contains(locale.languageCode);

  @override
  bool shouldReload(_AiAccessL10nDelegate old) => false;
}

AiAccessL10n lookupAiAccessL10n(Locale locale) {


  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en': return AiAccessL10nEn();
    case 'he': return AiAccessL10nHe();
  }

  throw FlutterError(
    'AiAccessL10n.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.'
  );
}
