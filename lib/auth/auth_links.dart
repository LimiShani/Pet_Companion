/// The links Supabase Auth may open the app with.
library;

/// Where the password-reset email sends the owner: the app's own scheme,
/// registered on Android and iOS, opening the new-password screen. Must be
/// on the project's redirect allowlist (docs/feature_access_operations.md).
const passwordResetLink = 'petloop://auth/reset-password';

/// Whether supabase_flutter may exchange an incoming link for a session.
///
/// Only the password-reset link the app itself asked for qualifies: our
/// scheme and host, the reset path, a PKCE `code` in the query, nothing in
/// the fragment and no token parameters. The code is useless without the
/// verifier this install stored when it sent the email, so a forged link
/// cannot sign the phone into another account.
///
/// Without this rule supabase_flutter accepts any link carrying
/// `access_token` (in the query or the fragment), validates the token and
/// replaces the signed-in session with it: another app or a web page could
/// hand the owner a session of an attacker's account and everything typed
/// from then on would land there.
bool isAuthCallbackLink(Uri uri) {
  if (uri.scheme != 'petloop' || uri.host != 'auth') return false;
  if (uri.path != '/reset-password') return false;
  if (uri.fragment.isNotEmpty) return false;
  final query = uri.queryParameters;
  if (!query.containsKey('code')) return false;
  const tokenParameters = {
    'access_token',
    'refresh_token',
    'token_type',
    'expires_in',
    'expires_at',
    'provider_token',
    'provider_refresh_token',
  };
  return tokenParameters.every((key) => !query.containsKey(key));
}
