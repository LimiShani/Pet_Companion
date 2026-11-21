/// Phone numbers as WhatsApp and the database take them (E.164: "+",
/// the country code, the number, nothing else; 9 to 15 digits).
library;

final _e164 = RegExp(r'^\+[1-9][0-9]{8,14}$');

/// [typed] in E.164, or null when it is not a phone number. Spaces, dashes,
/// dots and brackets are dropped; "00" stands for "+"; a number starting
/// with a single 0 is local to [countryCode] (Israel unless told
/// otherwise): "050-123-4567" is "+972501234567".
String? toE164(String typed, {String countryCode = '972'}) {
  final text = typed.trim();
  if (text.isEmpty || RegExp(r'[^0-9+\-\s().]').hasMatch(text)) return null;
  var digits = text.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.indexOf('+') > 0) return null;
  if (digits.startsWith('+')) {
    digits = digits.substring(1);
  } else if (digits.startsWith('00')) {
    digits = digits.substring(2);
  } else if (digits.startsWith('0')) {
    digits = '$countryCode${digits.substring(1)}';
  }
  final number = '+$digits';
  return _e164.hasMatch(number) ? number : null;
}
