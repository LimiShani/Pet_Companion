import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/platform/group_links.dart';

const _code = 'Fq3kL9mZp2Qw7Rt5Xy8Bv1';

void main() {
  test('a WhatsApp invite link, however it was copied', () {
    const tidy = 'https://chat.whatsapp.com/$_code';
    for (final pasted in [
      tidy,
      '  $tidy  ',
      'chat.whatsapp.com/$_code',
      'http://chat.whatsapp.com/$_code',
      '$tidy?mode=ac_t',
      'Follow this link to join my WhatsApp group: $tidy',
      'הצטרפו לקבוצה שלי בוואטסאפ: $tidy',
    ]) {
      expect(groupInviteLink(pasted), tidy, reason: pasted);
    }
    expect(groupAppOf(tidy), GroupApp.whatsApp);
  });

  test('a Telegram invite link', () {
    expect(
      groupInviteLink('https://t.me/+AbCdEfGh_12345'),
      'https://t.me/+AbCdEfGh_12345',
    );
    expect(
      groupInviteLink('telegram.me/+AbCdEfGh_12345'),
      'https://t.me/+AbCdEfGh_12345',
    );
    expect(
      groupInviteLink('https://t.me/joinchat/AbCdEfGh12345'),
      'https://t.me/joinchat/AbCdEfGh12345',
    );
    expect(groupAppOf('https://t.me/+AbCdEfGh_12345'), GroupApp.telegram);
  });

  test('anything else is not a group link', () {
    for (final pasted in [
      '',
      'hello',
      'https://wa.me/972501234567',
      'https://chat.whatsapp.com/',
      'https://chat.whatsapp.com/short',
      'https://chat.whatsapp.com/$_code/extra',
      'https://chat.whatsapp.com.evil.example/$_code',
      'https://evil.example/chat.whatsapp.com/$_code',
      'https://t.me/somechannel',
      'https://t.me/+short',
      'javascript:alert(1)',
    ]) {
      expect(groupInviteLink(pasted), isNull, reason: pasted);
    }
  });
}
