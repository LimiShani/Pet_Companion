import 'dart:async';

import 'app_user.dart';
import 'auth_repository.dart';

/// In-memory accounts for development. Nothing persists across restarts.
///
/// Used automatically when the app is built without Supabase configuration
/// (see README). A demo account is seeded so the app can be signed into
/// right away: see [demoEmail] and [demoPassword].
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({
    this.latency = const Duration(milliseconds: 400),
    this.confirmEmails = false,
  }) {
    _accounts[demoEmail] = _Account(
      user: const AppUser(id: 'demo', email: demoEmail, displayName: 'Alex'),
      password: demoPassword,
    );
  }

  static const demoEmail = 'demo@wegotpets.app';
  static const demoPassword = 'kelly1234';

  /// Simulated network delay so loading states are visible.
  final Duration latency;

  /// New accounts wait for the confirmation email, as on a Supabase project
  /// with "Confirm email" on.
  final bool confirmEmails;

  /// Test hooks: where the confirmation email was sent again, and whether
  /// that fails.
  final resentTo = <String>[];
  bool failResend = false;

  final _accounts = <String, _Account>{};
  final _unconfirmed = <String>{};
  final _recovery = StreamController<bool>.broadcast();
  bool _recovering = false;
  @override
  bool get isRecovering => _recovering;
  @override
  Stream<bool> get recoveryChanges => _recovery.stream;
  void beginRecovery() {
    _recovering = true;
    _recovery.add(true);
  }

  @override
  Future<void> updatePassword(String password) async {
    final user = _current;
    await _wait();
    if (user != _current) {
      throw const AuthException(
        'Your recovery session has expired.',
        AuthFailure.signInIncomplete,
      );
    }
    if (user == null) {
      throw const AuthException(
        'Your recovery session has expired.',
        AuthFailure.signInIncomplete,
      );
    }
    if (password.length < 8) {
      throw const AuthException(
        'Use at least 8 characters.',
        AuthFailure.weakPassword,
      );
    }
    _accounts[_key(user.email)] = _Account(user: user, password: password);
    _recovering = false;
    _recovery.add(false);
  }

  final _changes = StreamController<AppUser?>.broadcast();
  AppUser? _current;

  static String _key(String email) => email.trim().toLowerCase();

  Future<void> _wait() => Future<void>.delayed(latency);

  void _set(AppUser? user) {
    _current = user;
    _changes.add(user);
  }

  @override
  Stream<AppUser?> get userChanges => _changes.stream;

  @override
  Future<AppUser?> restoreSession() async {
    await _wait();
    return _current;
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    await _wait();
    final account = _accounts[_key(email)];
    if (account == null) {
      throw const AuthException(
        'No account uses that email address.',
        AuthFailure.noAccount,
      );
    }
    if (account.password != password) {
      throw const AuthException(
        'Incorrect password. Please try again.',
        AuthFailure.wrongPassword,
      );
    }
    if (_unconfirmed.contains(_key(email))) {
      throw const AuthException(
        'Please confirm your email address first. Check your inbox for the link.',
        AuthFailure.emailNotConfirmed,
      );
    }
    _set(account.user);
    return account.user;
  }

  @override
  Future<AppUser> signUp({
    required String displayName,
    required String email,
    required String password,
  }) async {
    await _wait();
    final key = _key(email);
    if (_accounts.containsKey(key)) {
      throw const AuthException(
        'An account with that email already exists.',
        AuthFailure.emailTaken,
      );
    }
    final user = AppUser(
      id: 'u${_accounts.length + 1}',
      email: key,
      displayName: displayName.trim(),
    );
    _accounts[key] = _Account(user: user, password: password);
    if (confirmEmails) {
      _unconfirmed.add(key);
      throw const AuthException(
        'Almost there: open the confirmation email we just sent, then sign in.',
        AuthFailure.confirmEmailSent,
      );
    }
    _set(user);
    return user;
  }

  @override
  Future<void> signOut() async {
    await _wait();
    _set(null);
    _recovering = false;
    _recovery.add(false);
  }

  @override
  Future<void> deleteAccount() async {
    final user = _current;
    await _wait();
    if (user == null) {
      throw const AuthException('Sign in first.', AuthFailure.signInIncomplete);
    }
    _accounts.remove(_key(user.email));
    _set(null);
    _recovering = false;
    _recovery.add(false);
  }

  @override
  Future<void> sendPasswordReset({required String email}) => _wait();

  @override
  Future<void> resendConfirmation({required String email}) async {
    await _wait();
    if (failResend) {
      throw const AuthException(
        'Too many attempts. Please wait a moment and try again.',
        AuthFailure.rateLimited,
      );
    }
    resentTo.add(_key(email));
  }

  /// Test hook: the link in the email was opened.
  void confirm(String email) => _unconfirmed.remove(_key(email));
}

class _Account {
  const _Account({required this.user, required this.password});

  final AppUser user;
  final String password;
}
