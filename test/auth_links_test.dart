import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/auth/auth_links.dart';

void main() {
  group('isAuthCallbackLink', () {
    test('accepts the password-reset link with a PKCE code', () {
      expect(
        isAuthCallbackLink(Uri.parse('$passwordResetLink?code=abc-123')),
        isTrue,
      );
      expect(
        isAuthCallbackLink(
          Uri.parse('$passwordResetLink?code=abc-123&type=recovery'),
        ),
        isTrue,
      );
    });

    test('refuses a link carrying tokens, in the query or the fragment', () {
      const tokens =
          'access_token=eyJ.attacker&refresh_token=r&expires_in=3600&token_type=bearer';
      expect(isAuthCallbackLink(Uri.parse('$passwordResetLink#$tokens')), isFalse);
      expect(isAuthCallbackLink(Uri.parse('$passwordResetLink?$tokens')), isFalse);
      expect(
        isAuthCallbackLink(Uri.parse('$passwordResetLink?code=x&$tokens')),
        isFalse,
      );
      expect(
        isAuthCallbackLink(Uri.parse('$passwordResetLink?code=x#$tokens')),
        isFalse,
      );
      expect(
        isAuthCallbackLink(
          Uri.parse('$passwordResetLink?code=x#access_token=y&type=recovery'),
        ),
        isFalse,
      );
    });

    test('refuses other paths, hosts and schemes', () {
      expect(isAuthCallbackLink(Uri.parse('petloop://auth/?code=x')), isFalse);
      expect(isAuthCallbackLink(Uri.parse('petloop://auth/login?code=x')), isFalse);
      expect(isAuthCallbackLink(Uri.parse('petloop://join/ABCD?code=x')), isFalse);
      expect(
        isAuthCallbackLink(Uri.parse('https://example.com/reset-password?code=x')),
        isFalse,
      );
      expect(isAuthCallbackLink(Uri.parse(passwordResetLink)), isFalse);
      expect(
        isAuthCallbackLink(Uri.parse('$passwordResetLink?error=access_denied')),
        isFalse,
      );
    });
  });
}
