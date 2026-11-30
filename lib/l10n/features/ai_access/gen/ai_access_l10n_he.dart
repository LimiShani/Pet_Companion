// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'ai_access_l10n.dart';

// ignore_for_file: type=lint

/// The translations for Hebrew (`he`).
class AiAccessL10nHe extends AiAccessL10n {
  AiAccessL10nHe([String locale = 'he']) : super(locale);

  @override
  String get title => 'עוזרי AI מחוברים';

  @override
  String get youRowLine => 'עוזר AI יוכל להוסיף תזכורות ורשומות בשבילך';

  @override
  String youRowCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count עוזרים מחוברים',
      two: 'שני עוזרים מחוברים',
      one: 'עוזר אחד מחובר',
    );
    return '$_temp0';
  }

  @override
  String get sectionAssistants => 'עוזרים';

  @override
  String get sectionDisconnected => 'מנותקים';

  @override
  String get emptyTitle => 'עדיין לא חובר עוזר';

  @override
  String get emptyMessage => 'חבר את Claude או עוזר אחר כדי להוסיף תזכורות ורשומות בשיחה איתו.';

  @override
  String get loadFailed => 'לא הצלחנו לטעון את החיבורים';

  @override
  String connectedOn(String date) {
    return 'חובר \u2068$date\u2069';
  }

  @override
  String lastUsed(String date) {
    return 'שימוש אחרון \u2068$date\u2069';
  }

  @override
  String get neverUsed => 'עדיין לא היה בשימוש';

  @override
  String disconnectedOn(String date) {
    return 'נותק \u2068$date\u2069';
  }

  @override
  String get disconnectedTag => 'מנותק';

  @override
  String get badge => 'עם AI';

  @override
  String get scopeRead => 'לראות את החיות ואת היום';

  @override
  String get scopeCare => 'להוסיף תזכורות ולרשום טיפול';

  @override
  String get scopeHealth => 'להוסיף רשומות בריאות';

  @override
  String get scopeChat => 'לשלוח הודעות בצ\'אט';

  @override
  String get scopeChatDetail => 'רק בצ\'אטים הפרטיים שלך. ההודעות מסומנות \"עם AI\".';

  @override
  String get sectionScopes => 'מה מותר לו';

  @override
  String get sectionActivity => 'מה הוא עשה';

  @override
  String get activityEmpty => 'עדיין כלום. כל מה שהוא יוסיף יופיע כאן, עם ביטול למשך יום.';

  @override
  String get undo => 'ביטול';

  @override
  String get undone => 'בוטל';

  @override
  String get undoneSnack => 'בוטל.';

  @override
  String get undoExpired => 'מאוחר מדי לבטל את זה; אפשר לשנות באפליקציה.';

  @override
  String get disconnect => 'ניתוק';

  @override
  String disconnectConfirmTitle(String name) {
    return 'לנתק את \u2068$name\u2069?';
  }

  @override
  String get disconnectConfirmBody => 'הוא לא יוכל יותר לפעול ב-WeGotPets. מה שהוא הוסיף נשאר.';

  @override
  String get disconnectAction => 'ניתוק';

  @override
  String disconnectedSnack(String name) {
    return '\u2068$name\u2069 נותק.';
  }

  @override
  String get howToTitle => 'איך מחברים';

  @override
  String get howToIntro => 'תן לעוזר את הכתובת הזאת. הוא יבקש ממך להיכנס ל-WeGotPets ולבחור מה מותר לו.';

  @override
  String get serverUrlLabel => 'כתובת השרת';

  @override
  String get copy => 'העתקה';

  @override
  String get copiedSnack => 'הועתק.';

  @override
  String get stepClaudeAi => 'Claude.ai: הגדרות, Connectors, Add custom connector, הדבקת הכתובת.';

  @override
  String get stepClaudeCode => 'Claude Code: claude mcp add --transport http wegotpets <address>';

  @override
  String get stepChatGpt => 'ChatGPT: הגדרות, Connectors, Add, הדבקת הכתובת.';

  @override
  String get toolCreateReminder => 'נוספה תזכורת';

  @override
  String get toolScheduleHealthEvent => 'תוכנן אירוע בריאות';

  @override
  String get toolReportHealthIssue => 'נפתח מעקב אחרי בעיה';

  @override
  String get toolAddHealthEntry => 'נוספה רשומת בריאות';

  @override
  String get toolLogCareDone => 'נרשם טיפול';

  @override
  String get toolSendChatMessage => 'נשלחה הודעה בצ\'אט';

  @override
  String get toolOther => 'פעולה';

  @override
  String get errOffline => 'בדוק את החיבור ונסה שוב.';

  @override
  String get errNotAvailable => 'עוזרי AI מחוברים לא זמינים כרגע.';

  @override
  String get errNotFound => 'זה כבר לא קיים.';
}
