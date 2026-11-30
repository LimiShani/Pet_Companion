/// Group invite links: a WhatsApp or Telegram group an ad's author or a
/// household's owner made outside WeGotPets, pasted so the people it is for
/// can join with one tap. The database accepts exactly what
/// [groupInviteLink] returns (`community_private.valid_group_link`, 0042).
library;

/// The app a group lives in.
enum GroupApp { whatsApp, telegram }

final _whatsApp = RegExp(r'^[A-Za-z0-9]{16,32}$');
final _telegram = RegExp(r'^[A-Za-z0-9_-]{10,40}$');

/// Where a link may sit inside what was pasted: WhatsApp's "Invite via
/// link" copies a sentence with the link at its end.
final _linkInText = RegExp(
  r'(?:^|\s)((?:https?://)?(?:chat\.whatsapp\.com|t\.me|telegram\.me)/\S+)',
  caseSensitive: false,
);

/// The group invite link in [pasted], tidied to the one form the server
/// stores (`https://chat.whatsapp.com/<code>`, `https://t.me/+<code>`,
/// `https://t.me/joinchat/<code>`), or null when there is none. Tracking
/// after the code (`?mode=ac_t`) is dropped.
String? groupInviteLink(String pasted) {
  final match = _linkInText.firstMatch(pasted.trim());
  if (match == null) return null;
  // On its own (at the start or after a space), not inside another address.
  var text = match.group(1)!;
  if (!text.toLowerCase().startsWith('http')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  final parts = uri.pathSegments.where((part) => part.isNotEmpty).toList();
  if (host == 'chat.whatsapp.com') {
    if (parts.length != 1 || !_whatsApp.hasMatch(parts[0])) return null;
    return 'https://chat.whatsapp.com/${parts[0]}';
  }
  if (host == 't.me' || host == 'telegram.me') {
    if (parts.length == 1 && parts[0].startsWith('+')) {
      final code = parts[0].substring(1);
      return _telegram.hasMatch(code) ? 'https://t.me/+$code' : null;
    }
    if (parts.length == 2 && parts[0] == 'joinchat') {
      return _telegram.hasMatch(parts[1])
          ? 'https://t.me/joinchat/${parts[1]}'
          : null;
    }
  }
  return null;
}

/// The app [link] (a stored group link) opens in.
GroupApp groupAppOf(String link) =>
    link.startsWith('https://chat.whatsapp.com/')
    ? GroupApp.whatsApp
    : GroupApp.telegram;
