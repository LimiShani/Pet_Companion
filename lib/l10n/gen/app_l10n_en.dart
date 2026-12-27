// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_l10n.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppL10nEn extends AppL10n {
  AppL10nEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'WeGotPets';

  @override
  String get navHome => 'Home';

  @override
  String get navHealth => 'Health';

  @override
  String get navCommunity => 'Community';

  @override
  String get navStore => 'Store';

  @override
  String get commonSave => 'Save';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonAdd => 'Add';

  @override
  String get commonBack => 'Back';

  @override
  String get commonClose => 'Close';

  @override
  String get commonContinue => 'Continue';

  @override
  String get commonShare => 'Share';

  @override
  String get commonTryAgain => 'Try again';

  @override
  String get commonToday => 'Today';

  @override
  String get commonTomorrow => 'Tomorrow';

  @override
  String get commonYesterday => 'Yesterday';

  @override
  String get errorGeneric => 'Something went wrong. Please try again.';

  @override
  String get discardChangesTitle => 'Discard changes?';

  @override
  String get discardChangesBody => 'Your changes will not be saved.';

  @override
  String get discardChangesKeepEditing => 'Keep editing';

  @override
  String get discardChangesDiscard => 'Discard';

  @override
  String get petSelectorAdd => 'Add a pet';

  @override
  String get authWelcomeBack => 'Welcome back';

  @override
  String get authSignInSubtitle => 'Sign in to see how your pets are doing today.';

  @override
  String get authEmail => 'Email';

  @override
  String get authPassword => 'Password';

  @override
  String get authPasswordHint => 'Your password';

  @override
  String get authForgotPassword => 'Forgot password?';

  @override
  String get authSignIn => 'Sign in';

  @override
  String get authNewHere => 'New here?';

  @override
  String get authCreateAnAccount => 'Create an account';

  @override
  String get authForgotNeedsEmail => 'Enter your email address above first, then tap Forgot password.';

  @override
  String authResetSent(String email) {
    return 'If an account uses $email, a reset link is on its way.';
  }

  @override
  String get authResetFailed => 'Could not send a reset link. Please try again.';

  @override
  String get authConfirmTitle => 'Check your inbox';

  @override
  String authConfirmSentTo(String email) {
    return 'We sent a link to $email. Open it to confirm your account, then come back here and sign in.';
  }

  @override
  String get authConfirmHint => 'Nothing there? Look in the spam folder, or send it again.';

  @override
  String get authConfirmResend => 'Send the email again';

  @override
  String get authConfirmResent => 'Sent. It can take a minute to arrive.';

  @override
  String get authConfirmResendFailed => 'That did not work. Please wait a minute and try again.';

  @override
  String get authConfirmBack => 'Back to sign in';

  @override
  String get authCreateTitle => 'Create your account';

  @override
  String get authCreateSubtitle => 'One account for all of your pets.';

  @override
  String get authYourName => 'Your name';

  @override
  String get authYourNameHint => 'What should we call you?';

  @override
  String authPasswordMinHint(int count) {
    return 'At least $count characters';
  }

  @override
  String get authRepeatPassword => 'Repeat password';

  @override
  String get authRepeatPasswordHint => 'Same as above';

  @override
  String get authCreateAccount => 'Create account';

  @override
  String get authTerms => 'By creating an account you agree to the [Terms of Use] and [Privacy Policy].';

  @override
  String get authShowPassword => 'Show password';

  @override
  String get authHidePassword => 'Hide password';

  @override
  String get resetPasswordTitle => 'New password';

  @override
  String get resetPasswordIntro => 'Choose a new password for your account.';

  @override
  String get resetPasswordLabel => 'New password';

  @override
  String get resetPasswordConfirm => 'Confirm password';

  @override
  String get resetPasswordTooShort => 'Use at least 8 characters';

  @override
  String get resetPasswordMismatch => 'Passwords do not match';

  @override
  String get resetPasswordSave => 'Save password';

  @override
  String get validEmailEmpty => 'Enter your email address.';

  @override
  String get validEmailInvalid => 'That does not look like an email address.';

  @override
  String get validPasswordEmpty => 'Enter your password.';

  @override
  String validMinLength(int count) {
    return 'Use at least $count characters.';
  }

  @override
  String get validConfirmEmpty => 'Repeat your password.';

  @override
  String get validConfirmMismatch => 'The passwords do not match.';

  @override
  String get validNameEmpty => 'Tell us what to call you.';

  @override
  String get authErrNoAccount => 'No account uses that email address.';

  @override
  String get authErrWrongPassword => 'Incorrect password. Please try again.';

  @override
  String get authErrEmailTaken => 'An account with that email already exists.';

  @override
  String get authErrInvalidCredentials => 'Incorrect email or password. Please try again.';

  @override
  String get authErrEmailNotConfirmed => 'Please confirm your email address first. Check your inbox for the link.';

  @override
  String get authErrRateLimited => 'Too many attempts. Please wait a moment and try again.';

  @override
  String get authErrWeakPassword => 'Please choose a longer password.';

  @override
  String get authErrNetwork => 'Cannot reach the server. Check your connection and try again.';

  @override
  String get authErrSignInIncomplete => 'Sign in did not return a user. Please try again.';

  @override
  String get authErrSignUpIncomplete => 'Sign up did not return a user. Please try again.';

  @override
  String get authErrConfirmEmailSent => 'Almost there: open the confirmation email we just sent, then sign in.';

  @override
  String get accountSignOut => 'Sign out';

  @override
  String get accountDelete => 'Delete account';

  @override
  String get accountDeleteTitle => 'Delete your account?';

  @override
  String get accountDeleteBody => 'This removes your account for good: your pets, their records and documents, your photos, your posts and your messages. There is no way back.';

  @override
  String get accountDeleteWord => 'DELETE';

  @override
  String accountDeleteHint(String word) {
    return 'Type $word to confirm';
  }

  @override
  String get accountDeleteConfirm => 'Delete my account';

  @override
  String get accountDeleted => 'Your account was deleted.';

  @override
  String get accountLanguage => 'Language';

  @override
  String get languageFollowPhone => 'Follow the phone';

  @override
  String languageFollowPhoneNow(String language) {
    return 'Now: $language';
  }

  @override
  String get languagePreviewTag => 'Preview';

  @override
  String get languageNote => 'You can change this at any time. What people write stays in the language it was written in.';

  @override
  String languageSwitchTo(String language) {
    return 'Change the language: $language';
  }

  @override
  String get youTitle => 'You';

  @override
  String get youCommunitySafetySummary => 'Rules, blocked members';

  @override
  String get youAdminTools => 'Admin tools';

  @override
  String get youAdminToolsSummary => 'Feature access, directory review, park suggestions, usage';

  @override
  String get adminUsage => 'Usage';

  @override
  String get adminUsageSummary => 'Which actions people repeat';

  @override
  String get usageTitle => 'Usage';

  @override
  String get usageDaysTitle => 'Last 28 days';

  @override
  String get usageColumnDay => 'Day';

  @override
  String get usageColumnActive => 'Active';

  @override
  String get usageColumnTicks => 'Today ticks';

  @override
  String get usageNote => 'Active: accounts that used the app that day. Today ticks: the share of them that ticked a row of the Today list.';

  @override
  String get usageKindsTitle => 'Actions';

  @override
  String get usageColumnWeek => '7 days';

  @override
  String get usageColumnMonth => '28 days';

  @override
  String get usageEmptyTitle => 'No usage yet';

  @override
  String get usageEmptyMessage => 'Phones send their counts once a day, so each day shows up the day after.';

  @override
  String get usageErrorTitle => 'Could not load usage';

  @override
  String get usageErrorMessage => 'Check the connection and try again.';

  @override
  String get usageKindTodayTick => 'Today rows ticked';

  @override
  String get usageKindCareLogged => 'Care logged';

  @override
  String get usageKindDoseRecorded => 'Doses recorded';

  @override
  String get usageKindRecordAdded => 'Health records added';

  @override
  String get usageKindQuickLog => 'Quick logs';

  @override
  String get usageKindMeetupJoined => 'Meetups joined';

  @override
  String get usageKindMeetupPosted => 'Meetups posted';

  @override
  String get usageKindPostCreated => 'Posts';

  @override
  String get usageKindCommentCreated => 'Comments';

  @override
  String get usageKindChatMessageSent => 'Chat messages';

  @override
  String get usageKindDealOpened => 'Deals opened';

  @override
  String get usageKindDealShared => 'Deals shared';

  @override
  String get usageKindBasketBoughtAgain => 'Bought again';

  @override
  String get usageKindExpenseAdded => 'Expenses added';

  @override
  String get usageKindEmergencyOpened => 'Emergency opened';

  @override
  String get usageKindFindVetOpened => 'Find a vet opened';

  @override
  String get usageKindHouseholdInviteSent => 'Household invites';

  @override
  String get usageKindAppOpened => 'App opened';

  @override
  String get aboutTitle => 'About WeGotPets';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String get menuMyPets => 'My pets';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsSummary => 'Language, week, notifications';

  @override
  String get settingsWeek => 'Week';

  @override
  String get settingsFirstDay => 'First day of the week';

  @override
  String get settingsDaySaturday => 'Saturday';

  @override
  String get settingsDaySunday => 'Sunday';

  @override
  String get settingsDayMonday => 'Monday';

  @override
  String get settingsWeekdays => 'Weekdays';

  @override
  String get settingsWeekdaysSunThu => 'Sunday to Thursday';

  @override
  String get settingsWeekdaysMonFri => 'Monday to Friday';

  @override
  String settingsWeekendIs(String days) {
    return 'The weekend: $days';
  }

  @override
  String get settingsWeekNote => 'Your week: the first day and the weekdays. The Health schedule follows this choice.';

  @override
  String get settingsSavedNote => 'These settings are saved on this phone.';

  @override
  String settingsLanguageFollowing(String language) {
    return 'Follow the phone · $language';
  }

  @override
  String settingsWeekSummary(String day, String weekdays) {
    return 'Starts on $day · $weekdays';
  }

  @override
  String get legalTerms => 'Terms of Use';

  @override
  String get legalPrivacy => 'Privacy Policy';

  @override
  String get legalOpensInBrowser => 'Opens in the browser.';

  @override
  String get legalOpenFailed => 'The page could not be opened. Try again later.';

  @override
  String homePetCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pets',
      one: '1 pet',
    );
    return '$_temp0';
  }

  @override
  String get homeBreed => 'Breed';

  @override
  String get homeAge => 'Age';

  @override
  String get homeWeight => 'Weight';

  @override
  String get homeFeeding => 'Feeding';

  @override
  String get homeNoGoal => 'No goal set';

  @override
  String homeGoal(String goal) {
    return 'Goal $goal cal/day';
  }

  @override
  String get homeCalToday => 'cal today';

  @override
  String get homeCaloriesSemantics => 'Calories toward daily goal';

  @override
  String homeCaloriesOfGoal(int eaten, int goal) {
    return '$eaten of $goal';
  }

  @override
  String homeNextFeeding(String time) {
    return 'Next feeding · $time';
  }

  @override
  String get homeNextFeedingUnset => 'Next feeding · not set';

  @override
  String get homeActivity => 'Activity';

  @override
  String homeNextWalk(String time) {
    return 'Next walk · $time';
  }

  @override
  String get homeNextWalkUnset => 'Next walk · not set';

  @override
  String get homeHealth => 'Health';

  @override
  String get homeUpcoming => 'Upcoming';

  @override
  String get homeNoHealthEvents => 'No health events yet';

  @override
  String get shareSheetTitle => 'Share with friends';

  @override
  String get shareCopy => 'Copy';

  @override
  String get shareCopied => 'Copied. Paste it anywhere.';

  @override
  String get shareMore => 'More';

  @override
  String get groupLinkTitle => 'Group link';

  @override
  String get groupLinkHelp => 'Made a group in WhatsApp or Telegram? Paste its invite link here. In WhatsApp: open the group, tap its name, then Invite via link › Copy link.';

  @override
  String get groupLinkLabel => 'Invite link';

  @override
  String get groupLinkPaste => 'Paste';

  @override
  String get groupLinkBad => 'This isn\'t a WhatsApp or Telegram group invite link.';

  @override
  String get groupLinkSave => 'Save';

  @override
  String get groupLinkRemove => 'Remove the link';

  @override
  String get groupLinkSaved => 'Saved.';

  @override
  String get groupLinkRemoved => 'The link is removed.';

  @override
  String get groupLinkFailed => 'That didn\'t work. Try again in a moment.';

  @override
  String get groupLinkAdd => 'Add a WhatsApp group';

  @override
  String get groupLinkChange => 'Change the group link';

  @override
  String get groupOpenWhatsApp => 'Open the WhatsApp group';

  @override
  String get groupOpenTelegram => 'Open the Telegram group';

  @override
  String get groupOpenFailed => 'Couldn\'t open the group. Is the app on this phone?';

  @override
  String offlineBanner(String when) {
    return 'No connection. Showing what was saved at $when. Tap to try again.';
  }

  @override
  String navNewCount(String label, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new messages',
      one: '1 new message',
    );
    return '$label, $_temp0';
  }
}
