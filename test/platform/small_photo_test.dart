import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pet_companion/platform/small_photo.dart';

img.Image _photo(int width, int height, {int channels = 3}) {
  final random = Random(1);
  final photo = img.Image(width: width, height: height, numChannels: channels);
  for (final pixel in photo) {
    pixel.setRgba(pixel.x % 256, pixel.y % 256, random.nextInt(40), 255);
  }
  return photo;
}

void main() {
  test('a large photo becomes a much smaller JPEG of the same shape', () {
    for (final (w, h) in [(1280, 960), (960, 1280)]) {
      final full = img.encodeJpg(_photo(w, h), quality: 75);
      final small = smallPhoto(full)!;
      final read = img.decodeJpg(small)!;
      expect(max(read.width, read.height), smallPhotoSide);
      expect(read.width / read.height, closeTo(w / h, 0.01));
      expect(small.length, lessThan(full.length * 0.6));
    }
  });

  test('nothing is made from a small photo or a damaged file', () {
    expect(smallPhoto(img.encodeJpg(_photo(700, 500))), isNull);
    expect(smallPhoto(Uint8List.fromList([1, 2, 3])), isNull);
  });

  test('see-through parts become white, not black', () {
    final photo = _photo(1200, 1200, channels: 4);
    for (final pixel in photo) {
      if (pixel.x < 400) pixel.setRgba(0, 0, 0, 0);
    }
    final read = img.decodeJpg(smallPhoto(img.encodePng(photo))!)!;
    expect(read.getPixel(100, 300).r, greaterThan(240));
  });
}
