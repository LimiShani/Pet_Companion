import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pet_companion/auth/fake_auth_repository.dart';
import 'package:pet_companion/features/auth/check_inbox_screen.dart';
import 'package:pet_companion/features/auth/login_screen.dart';
import 'package:pet_companion/l10n/l10n.dart';

import 'helpers.dart';

// A project with "Confirm email" on: sign-up ends at the inbox, and a
// missing email has a way out from both Sign up and Sign in.

const _email = 'noa@example.com';
const _password = 'walkies123';

final _en = lookupAppL10n(englishLocale);
final _inbox = find.byType(CheckInboxScreen);

Future<FakeAuthRepository> _pump(
  WidgetTester tester, {
  AppLanguage? language,
  Size size = const Size(390, 844),
}) async {
  final auth = FakeAuthRepository(latency: Duration.zero, confirmEmails: true);
  await pumpApp(tester, language: language, size: size, auth: auth);
  return auth;
}

Future<void> _signUp(WidgetTester tester, {AppL10n? l10n}) async {
  final words = l10n ?? _en;
  final link = find.text(words.authCreateAnAccount);
  await tester.ensureVisible(link);
  await tester.pumpAndSettle();
  await tester.tap(link);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).at(0), 'Noa');
  await tester.enterText(find.byType(TextFormField).at(1), _email);
  await tester.enterText(find.byType(TextFormField).at(2), _password);
  await tester.enterText(find.byType(TextFormField).at(3), _password);
  final submit = find.text(words.authCreateAccount);
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('signing up ends at the inbox, naming the address', (tester) async {
    await _pump(tester);
    await _signUp(tester);

    expect(_inbox, findsOneWidget);
    expect(find.text(_en.authConfirmTitle), findsOneWidget);
    expect(find.text(_en.authConfirmSentTo(_email)), findsOneWidget);
    expect(find.text(_en.authErrConfirmEmailSent), findsNothing, reason: 'a page, not a passing message');
  });

  testWidgets('the email can be sent again, and a refusal says to wait', (tester) async {
    final auth = await _pump(tester);
    await _signUp(tester);

    await tester.tap(find.byKey(CheckInboxScreen.resendKey));
    await tester.pumpAndSettle();
    expect(auth.resentTo, [_email]);
    expect(find.text(_en.authConfirmResent), findsOneWidget);

    auth.failResend = true;
    await tester.tap(find.byKey(CheckInboxScreen.resendKey));
    await tester.pumpAndSettle();
    expect(auth.resentTo, [_email]);
    expect(find.text(_en.authConfirmResendFailed), findsOneWidget);
  });

  testWidgets('back to sign in, then in once the link was opened', (tester) async {
    final auth = await _pump(tester);
    await _signUp(tester);

    await tester.tap(find.byKey(CheckInboxScreen.backKey));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    auth.confirm(_email);
    await tester.enterText(find.byType(TextFormField).at(0), _email);
    await tester.enterText(find.byType(TextFormField).at(1), _password);
    await tester.tap(find.text(_en.authSignIn));
    await tester.pumpAndSettle();
    expect(_inbox, findsNothing);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('signing in before confirming leads to the same page', (tester) async {
    final auth = await _pump(tester);
    await _signUp(tester);
    await tester.tap(find.byKey(CheckInboxScreen.backKey));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), _email);
    await tester.enterText(find.byType(TextFormField).at(1), _password);
    await tester.tap(find.text(_en.authSignIn));
    await tester.pumpAndSettle();

    expect(_inbox, findsOneWidget);
    await tester.tap(find.byKey(CheckInboxScreen.resendKey));
    await tester.pumpAndSettle();
    expect(auth.resentTo, [_email]);
  });

  testWidgets('in Hebrew it reads right to left and fits a small phone', (tester) async {
    final he = lookupAppL10n(hebrewLocale);
    await _pump(tester, language: AppLanguage.hebrew, size: const Size(320, 568));
    await _signUp(tester, l10n: he);

    expect(_inbox, findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text(he.authConfirmTitle), findsOneWidget);
    expect(Directionality.of(tester.element(_inbox)), TextDirection.rtl);
  });
}
