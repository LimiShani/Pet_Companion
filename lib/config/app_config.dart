import 'package:flutter/foundation.dart';

/// Build-time configuration, supplied with `--dart-define` or
/// `--dart-define-from-file=env.json` (see README). Nothing here is secret:
/// the Supabase publishable key is meant to ship in the client, and row
/// level security on the database is what protects the data.
abstract final class AppConfig {
  static const explicitDemo = bool.fromEnvironment('WEGOTPETS_DEMO');
  static const isDemo = !hasSupabase && (kDebugMode || explicitDemo);
  static void validate() {
    if (!hasSupabase && !isDemo) {
      throw StateError(
        'Release builds require Supabase settings or explicit WEGOTPETS_DEMO=true.',
      );
    }
    if ((supabaseUrl.isEmpty != supabasePublishableKey.isEmpty)) {
      throw StateError('Both Supabase settings are required.');
    }
    if (linkHost.isNotEmpty && !isLinkHost(linkHost)) {
      throw StateError(
        'WEGOTPETS_LINK_HOST is a host name only, like wegotpets.co.il '
        '(no https://, no slash).',
      );
    }
  }

  /// The host WeGotPets' shared links use (`wegotpets.co.il`), given at build
  /// time with `WEGOTPETS_LINK_HOST`. The Android build reads the same
  /// define for its App Links; iOS lists it under Associated Domains. It
  /// must serve the files in `web_links/` (see its README). Empty: shares
  /// carry no WeGotPets link and no link opens the app.
  static const linkHost = String.fromEnvironment('WEGOTPETS_LINK_HOST');

  /// Whether [value] is a bare host name: lower-case labels and dots.
  static bool isLinkHost(String value) =>
      RegExp(r'^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$').hasMatch(value);

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// The project's publishable key (`sb_publishable_...`). A legacy anon
  /// key (a long JWT) works here too.
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// True when both Supabase values were provided at build time.
  static const hasSupabase = supabaseUrl != '' && supabasePublishableKey != '';

  /// Firebase Cloud Messaging for push notifications (from the Firebase
  /// console's Android app: `google-services.json`'s current_key,
  /// mobilesdk_app_id, project_id and project_number). Push stays off
  /// without them. None of these is secret.
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
  );
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');

  static const hasFirebase =
      hasSupabase &&
      firebaseApiKey != '' &&
      firebaseAppId != '' &&
      firebaseProjectId != '' &&
      firebaseSenderId != '';

  /// The Firebase console's iOS app (`GoogleService-Info.plist`'s API_KEY
  /// and GOOGLE_APP_ID). The iPhone has push only with these as well as
  /// the values above.
  static const firebaseIosApiKey = String.fromEnvironment(
    'FIREBASE_IOS_API_KEY',
  );
  static const firebaseIosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');

  static const hasFirebaseIos =
      hasFirebase && firebaseIosApiKey != '' && firebaseIosAppId != '';

  /// The currency amounts are entered and shown in unless a record carries
  /// its own code (ISO 4217). One place to change it for the whole app.
  static const defaultCurrency = 'ILS';

  /// Where the Terms of Use and the Privacy Policy are published: GitHub
  /// Pages serving `docs/legal` (see docs/legal_pages.md). Another host
  /// is given at build time with `WEGOTPETS_LEGAL_URL` (no trailing slash).
  static const legalBaseUrl = String.fromEnvironment(
    'WEGOTPETS_LEGAL_URL',
    defaultValue: 'https://limishani.github.io/Pet_Companion/legal',
  );

  /// The Terms of Use in [languageCode] (`he` has its own page; every
  /// other language gets the English one).
  static Uri termsUrl(String languageCode) => _legalPage('terms', languageCode);

  /// The Privacy Policy in [languageCode].
  static Uri privacyUrl(String languageCode) =>
      _legalPage('privacy', languageCode);

  static Uri _legalPage(String page, String languageCode) => Uri.parse(
    '$legalBaseUrl/$page${languageCode == 'he' ? '.he' : ''}.html',
  );
}
