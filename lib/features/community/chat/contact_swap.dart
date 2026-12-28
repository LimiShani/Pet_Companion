import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/auth_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../notifications/push.dart';
import '../../../platform/app_resume.dart';
import '../../../platform/contact_launcher.dart';
import '../../../platform/phone_numbers.dart';
import '../../../platform/session.dart';
import '../../../services/community/data/community_models.dart';
import '../../../services/community/data/contact_swap_repository.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_motion.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_toast.dart';
import '../../../widgets/primary_button.dart';
import '../community_words.dart';

/// Where the phone remembers the number [userId] gave last, to fill the
/// field next time. It stays on this phone, is offered to that account only
/// and goes at sign-out (`accountKeyPrefixes`).
String lastContactPhoneKey(String userId) => 'contactSwap.phone.$userId';

/// What a chat of two shows about continuing on WhatsApp.
class ContactSwapView {
  const ContactSwapView({this.swap, this.otherPhone});

  final ContactSwap? swap;

  /// Set once both agreed.
  final String? otherPhone;
}

/// The request of direct chat [channelId], and the other person's number
/// once both agreed. Loads again when a push arrives or the app comes back.
final contactSwapProvider = FutureProvider.autoDispose
    .family<ContactSwapView, String>((ref, channelId) async {
      ref.watch(sessionEpochProvider);
      ref.watch(pushArrivalsProvider);
      ref.watch(appResumesProvider);
      final repo = ref.watch(contactSwapRepositoryProvider);
      final swap = await repo.swap(channelId);
      String? phone;
      if (swap?.status == ContactSwapStatus.accepted) {
        try {
          phone = await repo.otherPhone(channelId);
        } on ContactSwapException {
          phone = null;
        }
      }
      return ContactSwapView(swap: swap, otherPhone: phone);
    });

String _failureText(CommunityL10n l10n, Object error, String name) =>
    switch (error) {
      ContactSwapException(failure: ContactSwapFailure.declinedRecently) =>
        l10n.swapDeclinedRecently(name),
      ContactSwapException(failure: ContactSwapFailure.rateLimited) =>
        l10n.swapRateLimited,
      ContactSwapException(failure: ContactSwapFailure.invalidPhone) =>
        l10n.swapPhoneBad,
      _ => l10n.swapFailed,
    };

/// Asks for the member's WhatsApp number (filled with the one given last)
/// and returns it in E.164, or null when they close the sheet.
Future<String?> askContactPhone(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) => showModalBottomSheet<String>(
  context: context,
  sheetAnimationStyle: AppMotion.sheetStyle(context),
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        24,
      ),
      child: _PhoneSheet(title: title, body: body, action: action),
    ),
  ),
);

class _PhoneSheet extends ConsumerStatefulWidget {
  const _PhoneSheet({
    required this.title,
    required this.body,
    required this.action,
  });

  final String title;
  final String body;
  final String action;

  @override
  ConsumerState<_PhoneSheet> createState() => _PhoneSheetState();
}

class _PhoneSheetState extends ConsumerState<_PhoneSheet> {
  late final String? _userId = ref.read(authControllerProvider).value?.id;
  late final _field = TextEditingController(
    text: switch (_userId) {
      final id? =>
        ref.read(settingsStoreProvider).read(lastContactPhoneKey(id)),
      null => null,
    },
  );
  bool _bad = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _done() {
    final phone = toE164(_field.text);
    if (phone == null) {
      setState(() => _bad = true);
      return;
    }
    if (_userId case final id?) {
      ref.read(settingsStoreProvider).write(lastContactPhoneKey(id), phone);
    }
    Navigator.of(context).pop(phone);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.communityL10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text(widget.title, style: AppText.sectionTitle),
        ),
        Text(widget.body, style: AppText.body.copyWith(color: AppColors.brown)),
        const SizedBox(height: 16),
        TextField(
          key: ContactSwapKeys.phoneField,
          controller: _field,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          textDirection: TextDirection.ltr,
          onChanged: (_) {
            if (_bad) setState(() => _bad = false);
          },
          onSubmitted: (_) => _done(),
          decoration: InputDecoration(
            labelText: l10n.swapPhoneLabel,
            hintText: '050-123-4567',
            errorText: _bad ? l10n.swapPhoneBad : null,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          key: ContactSwapKeys.phoneDone,
          label: widget.action,
          onPressed: _done,
        ),
      ],
    );
  }
}

abstract final class ContactSwapKeys {
  static const banner = Key('contact-swap-banner');
  static const tile = Key('contact-swap-tile');
  static const start = Key('contact-swap-start');
  static const agree = Key('contact-swap-agree');
  static const notNow = Key('contact-swap-not-now');
  static const withdraw = Key('contact-swap-withdraw');
  static const open = Key('contact-swap-open');
  static const stop = Key('contact-swap-stop');
  static const phoneField = Key('contact-swap-phone');
  static const phoneDone = Key('contact-swap-phone-done');
}

/// The actions of [chat] (a chat of two), for the banner and the details.
class _Actions {
  _Actions(this.context, this.ref, this.chat);

  final BuildContext context;
  final WidgetRef ref;
  final PrivateChat chat;

  CommunityL10n get l10n => context.communityL10n;
  String get name => l10n.inLine(l10n.memberName(chat.directName));
  ContactSwapRepository get repo => ref.read(contactSwapRepositoryProvider);

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = this.l10n;
    final name = this.name;
    try {
      await action();
      if (done != null && messenger != null) {
        showAppToastOn(messenger, done, kind: AppToastKind.success);
      }
    } catch (error) {
      if (messenger != null) {
        showAppToastOn(messenger, _failureText(l10n, error, name));
      }
    } finally {
      ref.invalidate(contactSwapProvider(chat.id));
    }
  }

  Future<void> start() async {
    final phone = await askContactPhone(
      context,
      title: l10n.swapStart,
      body: l10n.swapStartBody(name),
      action: l10n.swapSend(name),
    );
    if (phone == null || !context.mounted) return;
    final sent = l10n.swapSent(name);
    final accepted = l10n.swapAccepted;
    await _run(() async {
      final status = await repo.request(chat.id, phone);
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger != null) {
        showAppToastOn(
          messenger,
          status == ContactSwapStatus.accepted ? accepted : sent,
          kind: AppToastKind.success,
        );
      }
    });
  }

  Future<void> agree() async {
    final phone = await askContactPhone(
      context,
      title: l10n.swapAgreeTitle(name),
      body: l10n.swapAgreeBody(name),
      action: l10n.swapAgree,
    );
    if (phone == null || !context.mounted) return;
    await _run(
      () => repo.answer(chat.id, accept: true, phone: phone),
      done: l10n.swapAccepted,
    );
  }

  Future<void> notNow() => _run(() => repo.answer(chat.id, accept: false));

  Future<void> cancel({bool stopping = false}) => _run(
    () => repo.cancel(chat.id),
    done: stopping ? l10n.swapStopped : null,
  );

  Future<void> open(String phone) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failed = l10n.swapOpenFailed;
    final opened = await ref.read(contactLauncherProvider).whatsApp(phone, '');
    if (!opened && messenger != null) showAppToastOn(messenger, failed);
  }
}

/// At the top of a chat of two: the other person's request, with Share my
/// number and Not now; "Waiting for Maya" with Withdraw; or, once both
/// agreed, Open WhatsApp with Maya. Nothing otherwise.
class ContactSwapBanner extends ConsumerWidget {
  const ContactSwapBanner({super.key, required this.chat});

  final PrivateChat chat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!chat.direct || chat.closed) return const SizedBox.shrink();
    final view = ref.watch(contactSwapProvider(chat.id)).value;
    final swap = view?.swap;
    if (swap == null || swap.status == ContactSwapStatus.declined) {
      return const SizedBox.shrink();
    }
    final me = ref.watch(authControllerProvider.select((a) => a.value?.id));
    final actions = _Actions(context, ref, chat);
    final l10n = actions.l10n;
    final name = actions.name;
    final phone = view?.otherPhone;

    final (String text, String? detail, List<Widget> buttons) = switch (swap) {
      ContactSwap(status: ContactSwapStatus.accepted) when phone != null => (
        l10n.swapAccepted,
        null,
        [
          FilledButton.icon(
            key: ContactSwapKeys.open,
            onPressed: () => actions.open(phone),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            icon: const AppIcon(Icons.chat_rounded),
            label: Text(l10n.swapOpen(name)),
          ),
        ],
      ),
      ContactSwap(status: ContactSwapStatus.pending) when !swap.askedBy(me) => (
        l10n.swapAsked(name),
        l10n.swapAskedBody,
        [
          FilledButton(
            key: ContactSwapKeys.agree,
            onPressed: actions.agree,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            child: Text(l10n.swapAgree),
          ),
          TextButton(
            key: ContactSwapKeys.notNow,
            onPressed: actions.notNow,
            style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            child: Text(l10n.swapNotNow),
          ),
        ],
      ),
      ContactSwap(status: ContactSwapStatus.pending) => (
        l10n.swapWaiting(name),
        null,
        [
          TextButton(
            key: ContactSwapKeys.withdraw,
            onPressed: actions.cancel,
            style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            child: Text(l10n.swapWithdraw),
          ),
        ],
      ),
      _ => ('', null, const <Widget>[]),
    };
    if (text.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        10,
        AppSpacing.screen,
        0,
      ),
      child: Container(
        key: ContactSwapKeys.banner,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        decoration: BoxDecoration(
          color: AppColors.sage.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(AppSpacing.surfaceRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: AppText.body.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 2),
              Text(
                detail,
                style: AppText.secondary.copyWith(color: AppColors.brown),
              ),
            ],
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, children: buttons),
          ],
        ),
      ),
    );
  }
}

/// In the details of a chat of two: Continue on WhatsApp; or what the
/// banner offers, and Stop sharing numbers once both agreed.
class ContactSwapTile extends ConsumerWidget {
  const ContactSwapTile({super.key, required this.chat});

  final PrivateChat chat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!chat.direct || chat.closed) return const SizedBox.shrink();
    final view = ref.watch(contactSwapProvider(chat.id)).value;
    final swap = view?.swap;
    final me = ref.watch(authControllerProvider.select((a) => a.value?.id));
    final actions = _Actions(context, ref, chat);
    final l10n = actions.l10n;
    final name = actions.name;
    final accent = AppText.body.copyWith(
      fontWeight: FontWeight.w800,
      color: AppColors.coralDark,
    );

    final Widget tile = switch (swap) {
      ContactSwap(status: ContactSwapStatus.accepted) => Column(
        children: [
          if (view?.otherPhone case final phone?)
            ListTile(
              key: ContactSwapKeys.open,
              leading: const AppIcon(
                Icons.chat_rounded,
                color: AppColors.coralDark,
              ),
              title: Text(l10n.swapOpen(name), style: accent),
              onTap: () => actions.open(phone),
            ),
          ListTile(
            key: ContactSwapKeys.stop,
            leading: const AppIcon(Icons.phonelink_erase_rounded),
            title: Text(l10n.swapStop),
            onTap: () => actions.cancel(stopping: true),
          ),
        ],
      ),
      ContactSwap(status: ContactSwapStatus.pending) when swap.askedBy(me) =>
        ListTile(
          key: ContactSwapKeys.withdraw,
          leading: const AppIcon(Icons.hourglass_top_rounded),
          title: Text(l10n.swapWaiting(name)),
          subtitle: Text(l10n.swapWithdraw),
          onTap: actions.cancel,
        ),
      ContactSwap(status: ContactSwapStatus.pending) => ListTile(
        key: ContactSwapKeys.agree,
        leading: const AppIcon(Icons.chat_rounded, color: AppColors.coralDark),
        title: Text(l10n.swapAsked(name), style: accent),
        subtitle: Text(l10n.swapAgree),
        onTap: actions.agree,
      ),
      _ => ListTile(
        key: ContactSwapKeys.start,
        leading: const AppIcon(Icons.chat_rounded, color: AppColors.coralDark),
        title: Text(l10n.swapStart, style: accent),
        subtitle:
            swap?.status == ContactSwapStatus.declined && swap!.askedBy(me)
            ? Text(l10n.swapDeclined(name))
            : null,
        onTap: actions.start,
      ),
    };
    return Card(
      key: ContactSwapKeys.tile,
      clipBehavior: Clip.antiAlias,
      child: tile,
    );
  }
}
