import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_icon.dart';
import '../community_words.dart';

/// A text field with a round send button, pinned under a list: the comment
/// field of a post and the message field of a chat room.
///
/// The field leads and the button follows: the button is on the right in
/// English and on the left in Hebrew, and its arrow (which Flutter mirrors
/// by itself) points the way the line reads.
class MessageBar extends StatelessWidget {
  const MessageBar({
    super.key,
    required this.controller,
    required this.hint,
    required this.sendTooltip,
    required this.onSend,
    this.sending = false,
    this.inputFormatters,
    this.leading,
    this.above,
  });

  final TextEditingController controller;
  final String hint;
  final String sendTooltip;
  final VoidCallback onSend;

  /// Shows a spinner in the send button and disables it.
  final bool sending;
  final List<TextInputFormatter>? inputFormatters;

  /// Before the field: the chat's "add a photo" button.
  final Widget? leading;

  /// Over the field: what is being answered, the photo to send.
  final Widget? above;

  @override
  Widget build(BuildContext context) {
    final bar = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        8,
        AppSpacing.screen,
        12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Expanded(
            // What is being typed reads in its own direction, as it will
            // once it is sent; an empty field follows the screen.
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                textDirection: contentDirection(context, value.text),
                inputFormatters: inputFormatters,
                style: AppText.body.copyWith(fontSize: 15),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: AppText.body.copyWith(
                    fontSize: 15,
                    color: AppColors.brown.withValues(alpha: 0.6),
                  ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          IconButton.filled(
            onPressed: sending ? null : onSend,
            tooltip: sendTooltip,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.coralDark,
              foregroundColor: AppColors.white,
              disabledBackgroundColor: AppColors.coralDark.withValues(
                alpha: 0.6,
              ),
              disabledForegroundColor: AppColors.white,
              fixedSize: const Size(48, 48),
            ),
            icon: sending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.white,
                    ),
                  )
                : const AppIcon(Icons.send_rounded, size: 22),
          ),
        ],
      ),
    );
    if (above == null) return bar;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [above!, bar],
    );
  }
}
