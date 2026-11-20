import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/auth_controller.dart';
import '../../l10n/l10n.dart';
import '../../navigation/app_router.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/primary_button.dart';
import 'widgets/auth_scaffold.dart';

/// The account exists and waits for the link in the confirmation email.
///
/// Reached from Sign up, and from Sign in with an address that is not
/// confirmed yet, so a missing email has a way out in both places: send it
/// again, or go back to signing in once the link has been opened.
class CheckInboxScreen extends ConsumerStatefulWidget {
  const CheckInboxScreen({super.key, required this.email});

  static const resendKey = Key('check-inbox-resend');
  static const backKey = Key('check-inbox-back');

  final String email;

  @override
  ConsumerState<CheckInboxScreen> createState() => _CheckInboxScreenState();
}

class _CheckInboxScreenState extends ConsumerState<CheckInboxScreen> {
  bool _sending = false;

  Future<void> _resend() async {
    setState(() => _sending = true);
    final sent = await ref
        .read(authControllerProvider.notifier)
        .resendConfirmation(email: widget.email);
    if (!mounted) return;
    setState(() => _sending = false);
    final l10n = context.l10n;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            sent ? l10n.authConfirmResent : l10n.authConfirmResendFailed,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuthScaffold(
      title: l10n.authConfirmTitle,
      subtitle: l10n.authConfirmSentTo(widget.email),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.authConfirmHint,
            style: AppText.body.copyWith(color: AppColors.brown),
          ),
          const SizedBox(height: 22),
          PrimaryButton(
            key: CheckInboxScreen.resendKey,
            label: l10n.authConfirmResend,
            loading: _sending,
            onPressed: _resend,
          ),
          const SizedBox(height: 6),
          TextButton(
            key: CheckInboxScreen.backKey,
            onPressed: () => context.go(AppRoutes.login),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44)),
            child: Text(l10n.authConfirmBack),
          ),
        ],
      ),
    );
  }
}
