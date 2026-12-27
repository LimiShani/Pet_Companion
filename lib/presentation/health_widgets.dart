import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/coral_header.dart';
import '../widgets/directional_icon.dart';
import '../widgets/empty_state.dart';
import 'health_format.dart';
import '../services/pet_records/state/health_keeper.dart';
import '../widgets/app_toast.dart';
import '../theme/app_motion.dart';
import '../widgets/app_loader.dart';

/// Minimum size of anything tappable in Health.
const kHealthTapTarget = 48.0;

/// Something a person typed (a name, a title, a note), shown in its own
/// direction: an English title stays left-to-right on a Hebrew screen, and
/// the other way round. Text without letters follows the screen.
class TypedText extends StatelessWidget {
  const TypedText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      textDirection: directionOfText(
        text,
        fallback: Directionality.of(context),
      ),
    );
  }
}

/// [icon] as Health draws it: an icon that points forward (the walking
/// figure) is mirrored on a right-to-left screen, and the question mark,
/// which Flutter would mirror by itself, never is.
class HealthIcon extends StatelessWidget {
  const HealthIcon(this.icon, {super.key, this.size, this.color});

  final IconData icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (iconPointsForward(icon)) {
      return MirroredIcon(icon, size: size, color: color);
    }
    if (icon == Icons.help_outline_rounded) {
      return FixedIcon(icon, size: size, color: color);
    }
    return AppIcon(icon, size: size, color: color);
  }
}

/// A section heading with an optional count pill and a trailing action.
class HealthSectionTitle extends StatelessWidget {
  const HealthSectionTitle(
    this.title, {
    super.key,
    this.count,
    this.detail,
    this.trailing,
  });

  final String title;
  final int? count;

  /// Quieter text after the title ("· Tue 10 June").
  final String? detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 4, bottom: 8),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title,
              style: AppText.sectionTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: const BoxDecoration(
                color: AppColors.yellow,
                borderRadius: BorderRadius.all(Radius.circular(999)),
              ),
              child: Text(
                '$count',
                style: AppText.label.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
          if (detail != null) ...[
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                detail!,
                style: AppText.secondary.copyWith(color: AppColors.brown),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ] else
            const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

/// A round icon disc, in the Health area's peach unless told otherwise
/// (see `AppArea`: a routine of daily care takes Care's tint).
class IconDisc extends StatelessWidget {
  const IconDisc(
    this.icon, {
    super.key,
    this.size = 40,
    this.color = AppColors.peach,
    this.iconColor = AppColors.ink,
  });

  final IconData icon;
  final double size;
  final Color color;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: HealthIcon(icon, size: size * 0.55, color: iconColor),
    );
  }
}

/// A rounded card. White by default; peach for the tab's accent surface.
class HealthCard extends StatelessWidget {
  const HealthCard({
    super.key,
    required this.child,
    this.color = AppColors.white,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    this.radius = AppSpacing.surfaceRadius,
  });

  final Widget child;
  final Color color;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    return Material(
      color: color,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}

/// A dashed-looking prompt card inviting the owner to add something.
class HealthPromptCard extends StatelessWidget {
  const HealthPromptCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.surfaceRadius),
        side: const BorderSide(color: AppColors.peach, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              IconDisc(icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.cardTitle),
                    Text(
                      message,
                      style: AppText.secondary.copyWith(color: AppColors.brown),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const AppIcon(
                Icons.chevron_right_rounded,
                color: AppColors.brown,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small text link with an optional icon, at least 48 px tall.
class HealthLink extends StatelessWidget {
  const HealthLink(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.color = AppColors.coralDark,
    this.padding = 8,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;

  /// The room on each side of the label; less where links share a line.
  final double padding;

  @override
  Widget build(BuildContext context) {
    final style = TextButton.styleFrom(
      foregroundColor: color,
      minimumSize: const Size(kHealthTapTarget, kHealthTapTarget),
      padding: EdgeInsets.symmetric(horizontal: padding),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    return icon == null
        ? TextButton(onPressed: onPressed, style: style, child: text)
        : TextButton.icon(
            onPressed: onPressed,
            style: style,
            icon: AppIcon(icon, size: 18),
            label: text,
          );
  }
}

/// A label above a value, for detail cards ("Date given / 14.03.25"). The
/// value may be something the owner typed, so it keeps its own direction.
class LabeledValue extends StatelessWidget {
  const LabeledValue(this.label, this.value, {super.key, this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.label.copyWith(color: AppColors.brown)),
          const SizedBox(height: 2),
          TypedText(value, style: AppText.cardTitle),
          ?trailing,
        ],
      ),
    );
  }
}

/// A small rounded tag ("Next due 14.03.26", "Paused", "WhatsApp").
class HealthTag extends StatelessWidget {
  const HealthTag(this.label, {super.key, this.icon, this.highlight = false});

  final String label;
  final IconData? icon;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: highlight ? AppColors.yellow : AppColors.cream,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        border: Border.all(
          color: highlight ? AppColors.yellow : const Color(0xFFE7D9B5),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AppIcon(
              icon,
              size: 14,
              color: highlight ? AppColors.ink : AppColors.brown,
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: AppText.label.copyWith(
                color: highlight ? AppColors.ink : AppColors.brown,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// The quiet line under forms and sheets.
class FinePrint extends StatelessWidget {
  const FinePrint(this.text, {super.key, this.center = true});

  final String text;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: AppText.label.copyWith(
        color: AppColors.brown,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

/// A tappable field that shows a value picked elsewhere (a date, a time).
class PickerTile extends StatelessWidget {
  const PickerTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
    this.placeholder = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  /// Shows a clear button when set.
  final VoidCallback? onClear;

  /// Draws [value] as a hint (nothing chosen yet).
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final l10n = context.healthL10n;
    return Semantics(
      button: true,
      label: l10n.labelWithValue(label, value),
      excludeSemantics: true,
      child: Material(
        color: AppColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.fieldRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: 14,
                end: 6,
                top: 8,
                bottom: 8,
              ),
              child: Row(
                children: [
                  AppIcon(icon, color: AppColors.brown, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: AppText.label.copyWith(color: AppColors.brown),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          value,
                          style: AppText.bodyLarge.copyWith(
                            color: placeholder
                                ? AppColors.brown.withValues(alpha: 0.55)
                                : AppColors.ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (onClear != null)
                    IconButton(
                      onPressed: onClear,
                      tooltip: l10n.clearField(label),
                      icon: const AppIcon(Icons.close_rounded, size: 20),
                      color: AppColors.brown,
                    )
                  else
                    const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The small brown caption above a group of form fields.
class FormLabel extends StatelessWidget {
  const FormLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 16, bottom: 6, start: 2),
      child: Text(text, style: AppText.label.copyWith(color: AppColors.brown)),
    );
  }
}

/// A full page over the tab: coral header with a back arrow, then a
/// scrolling body. Used by every Health form and detail page.
class HealthPage extends StatelessWidget {
  const HealthPage({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.petId,
    this.onRefresh,
  });

  final String title;
  final List<Widget> actions;
  final Widget child;

  /// Pull to refresh, for a page whose content changes while it is open.
  final Future<void> Function()? onRefresh;

  /// The pet whose health data the page reads and changes. When set, that
  /// data stays loaded and up to date for as long as the page is open,
  /// wherever it was opened from.
  final String? petId;

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      body: Column(
        children: [
          CoralHeader(title: title, showBack: true, actions: actions),
          Expanded(child: _refreshable(_scroll(context))),
        ],
      ),
    );
    final id = petId;
    return id == null
        ? page
        : HealthKeeper(petId: id, keep: HealthKeep.everything, child: page);
  }

  Widget _scroll(BuildContext context) => SingleChildScrollView(
    // A short page can still be pulled down to refresh.
    physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
    padding: EdgeInsetsDirectional.fromSTEB(
      AppSpacing.screen,
      8,
      AppSpacing.screen,
      24 +
          MediaQuery.viewInsetsOf(context).bottom +
          MediaQuery.paddingOf(context).bottom,
    ),
    child: child,
  );

  Widget _refreshable(Widget scroll) {
    final refresh = onRefresh;
    return refresh == null
        ? scroll
        : RefreshIndicator(onRefresh: refresh, child: scroll);
  }
}

/// Pushes [page] over the whole app, without the bottom bar: a form or a
/// photo. Pages to read or browse open with `openTabPage`.
Future<T?> pushHealthPage<T>(BuildContext context, Widget page) => Navigator.of(
  context,
  rootNavigator: true,
).push<T>(MaterialPageRoute(builder: (_) => page));

/// Opens [child] as a bottom sheet over the whole app. The sheet scrolls
/// and stays above the keyboard.
Future<T?> showHealthSheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => HealthSheetBody(child: child),
  );
}

/// The scrolling frame of a Health bottom sheet.
class HealthSheetBody extends StatelessWidget {
  const HealthSheetBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
      child: SingleChildScrollView(
        // Above the keyboard when it is open, else above the phone's own
        // navigation bar (three-button navigation is ~48 px tall and the
        // sheet runs under it), so the last row can always be reached.
        padding: EdgeInsetsDirectional.fromSTEB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          24 + math.max(media.viewInsets.bottom, media.viewPadding.bottom),
        ),
        child: child,
      ),
    );
  }
}

/// The title of a bottom sheet. Both lines may carry something that was
/// typed (a medicine's name, a phone number), so each keeps its direction.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TypedText(title, style: AppText.heading),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          TypedText(
            subtitle!,
            style: AppText.secondary.copyWith(color: AppColors.brown),
          ),
        ],
      ],
    );
  }
}

/// Asks before something is deleted. Returns whether the owner confirmed.
/// [confirmLabel] is "Delete" unless given.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(context.l10n.commonCancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel ?? context.l10n.commonDelete),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// A short message at the bottom of the screen, with an optional action.
void showHealthSnack(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  showAppToast(context, message, actionLabel: actionLabel, onAction: onAction);
}

/// The loading state of a section.
class HealthLoading extends StatelessWidget {
  const HealthLoading({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 48),
    child: Center(child: AppLoader()),
  );
}

/// The "could not load" state of a section, with a retry button.
class HealthLoadError extends StatelessWidget {
  const HealthLoadError({
    super.key,
    required this.title,
    required this.error,
    required this.onRetry,
  });

  /// What failed, as a whole line: "Could not load the vets".
  final String title;

  /// What was thrown; it is put into words here.
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_rounded,
      title: title,
      message: HealthFormat.of(context).error(error),
      actionLabel: context.l10n.commonTryAgain,
      onAction: onRetry,
    );
  }
}
