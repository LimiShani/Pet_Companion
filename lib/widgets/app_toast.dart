import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'app_icon.dart';

/// What a toast is about: a plain message, or a success it confirms with
/// a coral check disc before the text.
enum AppToastKind { plain, success }

/// A short message at the bottom of the screen, replacing the one that is
/// still up. The look (white, rounded, ink text, coral action) comes from
/// the theme's snack bar style, so every plain `SnackBar` in the app
/// matches; this helper adds the success disc and an optional action.
void showAppToast(
  BuildContext context,
  String text, {
  AppToastKind kind = AppToastKind.plain,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  showAppToastOn(
    messenger,
    text,
    kind: kind,
    actionLabel: actionLabel,
    onAction: onAction,
    duration: duration,
  );
}

/// As [showAppToast], for when the page that asked is about to close:
/// take the messenger first, close the page, then show the message.
void showAppToastOn(
  ScaffoldMessengerState messenger,
  String text, {
  AppToastKind kind = AppToastKind.plain,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: AppToastContent(text, kind: kind),
        action: actionLabel == null || onAction == null
            ? null
            : SnackBarAction(label: actionLabel, onPressed: onAction),
        duration: duration ?? const Duration(seconds: 4),
      ),
    );
}

/// The inside of a toast: the text, after a check disc for a success.
class AppToastContent extends StatelessWidget {
  const AppToastContent(this.text, {super.key, this.kind = AppToastKind.plain});

  final String text;
  final AppToastKind kind;

  /// The check disc of a success toast, for tests.
  static const successIconKey = Key('toast-success-icon');

  @override
  Widget build(BuildContext context) {
    final label = Text(text);
    if (kind == AppToastKind.plain) return label;
    return Row(
      children: [
        Container(
          key: successIconKey,
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            color: AppColors.coralDark,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const AppIcon(
            Icons.check_rounded,
            size: 16,
            color: AppColors.white,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: label),
      ],
    );
  }
}
