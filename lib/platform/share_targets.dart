import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// The messaging apps the share sheet offers by name. Everything else
/// (SMS, Signal, Instagram, email, Apple Messages) is under "More", the
/// phone's own share sheet.
enum ShareTarget { whatsApp, telegram, messenger }

/// What a Share button hands out: words, and the page they are about when
/// there is one (a deal's shop page today; WeGotPets' own pages once the
/// app has a link domain).
class ShareContent {
  const ShareContent(this.text, {this.link});

  final String text;
  final Uri? link;

  /// The whole message as it is sent: the words, then the link on its own
  /// line so every app turns it into a preview.
  String get message => link == null ? text : '$text\n$link';
}

/// Hands a [ShareContent] to another app. It never sends anything itself:
/// the other app opens with the message typed and the owner presses Send.
///
/// Behind an interface so tests can check what would have been opened.
abstract class ShareLauncher {
  /// Which of [ShareTarget] this phone has.
  Future<Set<ShareTarget>> installed();

  /// Opens [target] with [content] filled in. Returns whether it opened;
  /// the sheet falls back to [shareWithPhone] when it did not.
  Future<bool> openIn(ShareTarget target, ShareContent content);

  /// The phone's own share sheet ("More").
  Future<void> shareWithPhone(ShareContent content);

  /// Puts [text] on the clipboard.
  Future<void> copy(String text);

  /// Opens [link] in the app it belongs to (a WhatsApp or Telegram group
  /// invite). Returns whether something opened it.
  Future<bool> openLink(Uri link);
}

/// Opens [target] with the message typed (null when [target] cannot take
/// it by link: Messenger takes a link only, never words).
Uri? shareUri(ShareTarget target, ShareContent content) {
  final message = Uri.encodeComponent(content.message);
  return switch (target) {
    ShareTarget.whatsApp => Uri.parse('whatsapp://send?text=$message'),
    ShareTarget.telegram =>
      content.link == null
          ? Uri.parse('tg://msg?text=$message')
          : Uri.parse(
              'tg://msg_url?url=${Uri.encodeComponent('${content.link}')}'
              '&text=${Uri.encodeComponent(content.text)}',
            ),
    ShareTarget.messenger =>
      content.link == null
          ? null
          : Uri.parse(
              'fb-messenger://share?link=${Uri.encodeComponent('${content.link}')}',
            ),
  };
}

/// What [ShareLauncher.installed] asks the phone about. Android lists the
/// schemes under `<queries>` in the manifest and iOS under
/// `LSApplicationQueriesSchemes`; without them the answer is always "no".
Uri probeUri(ShareTarget target) => switch (target) {
  ShareTarget.whatsApp => Uri.parse('whatsapp://send'),
  ShareTarget.telegram => Uri.parse('tg://msg'),
  ShareTarget.messenger => Uri.parse('fb-messenger://'),
};

/// [ShareLauncher] on `url_launcher` and `share_plus`.
class PhoneShareLauncher implements ShareLauncher {
  const PhoneShareLauncher();

  @override
  Future<Set<ShareTarget>> installed() async {
    final found = <ShareTarget>{};
    for (final target in ShareTarget.values) {
      try {
        if (await canLaunchUrl(probeUri(target))) found.add(target);
      } catch (_) {
        // A platform without the plugin (tests, web): offer only More.
      }
    }
    return found;
  }

  @override
  Future<bool> openIn(ShareTarget target, ShareContent content) async {
    final uri = shareUri(target, content);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> shareWithPhone(ShareContent content) async {
    try {
      await SharePlus.instance.share(ShareParams(text: content.message));
    } catch (_) {
      // Nothing to share with on this platform; the sheet already closed.
    }
  }

  @override
  Future<void> copy(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<bool> openLink(Uri link) async {
    try {
      return await launchUrl(link, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

final shareLauncherProvider = Provider<ShareLauncher>(
  (ref) => const PhoneShareLauncher(),
);

/// One share a [RecordingShareLauncher] saw. [target] is null for the
/// phone's own sheet.
class RecordedShare {
  const RecordedShare(this.target, this.content);

  final ShareTarget? target;
  final ShareContent content;

  @override
  String toString() =>
      'RecordedShare(${target?.name ?? 'phone'}, '
      '"${content.message}")';
}

/// A [ShareLauncher] for widget tests: opens nothing, says [apps] are
/// installed and remembers every share in [shares] and every copy in
/// [copied]. Set [opens] to false to simulate an app that does not open.
class RecordingShareLauncher implements ShareLauncher {
  RecordingShareLauncher({this.apps = const {}, this.onShare});

  Set<ShareTarget> apps;
  bool opens = true;

  /// Called with each shared message (for helpers that keep a list).
  final void Function(String message)? onShare;

  final shares = <RecordedShare>[];
  final copied = <String>[];

  /// The links [openLink] was asked to open.
  final openedLinks = <Uri>[];

  /// The messages of [shares], in order.
  List<String> get messages => [for (final s in shares) s.content.message];

  @override
  Future<Set<ShareTarget>> installed() async => apps;

  @override
  Future<bool> openIn(ShareTarget target, ShareContent content) async {
    if (!opens || shareUri(target, content) == null) return false;
    shares.add(RecordedShare(target, content));
    onShare?.call(content.message);
    return true;
  }

  @override
  Future<void> shareWithPhone(ShareContent content) async {
    shares.add(RecordedShare(null, content));
    onShare?.call(content.message);
  }

  @override
  Future<void> copy(String text) async => copied.add(text);

  @override
  Future<bool> openLink(Uri link) async {
    openedLinks.add(link);
    return opens;
  }
}
