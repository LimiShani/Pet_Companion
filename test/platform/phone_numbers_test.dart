import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/platform/phone_numbers.dart';

void main() {
  test('Israeli numbers as people type them', () {
    for (final typed in [
      '050-123-4567',
      '0501234567',
      ' 050 123 4567 ',
      '+972 50-123-4567',
      '+972501234567',
      '00972501234567',
      '(050) 123.4567',
    ]) {
      expect(toE164(typed), '+972501234567', reason: typed);
    }
  });

  test('other countries with their code', () {
    expect(toE164('+44 7700 900123'), '+447700900123');
    expect(toE164('0044 7700 900123'), '+447700900123');
    expect(toE164('07700 900123', countryCode: '44'), '+447700900123');
  });

  test('anything else is not a number', () {
    for (final typed in [
      '',
      'hello',
      '050-123',
      '+0 123 456 789',
      '50+1234567',
      '+972 50 123 4567 ext 2',
      '+9725012345678901234',
    ]) {
      expect(toE164(typed), isNull, reason: typed);
    }
  });
}
