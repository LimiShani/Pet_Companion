import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pet_companion/features/pets/data/photo_services.dart';
import 'package:pet_companion/platform/photo_metadata.dart';

/// A small JPEG with an EXIF block, as a camera or the gallery hands it
/// over (image_picker copies the GPS tags into its resized copy).
Uint8List _jpegWithExif() {
  final image = img.Image(width: 8, height: 6);
  img.fill(image, color: image.getColor(200, 100, 50));
  image.exif.imageIfd['Make'] = 'TestCam';
  image.exif.imageIfd['Model'] = 'Pixel';
  image.exif.gpsIfd['GPSLatitudeRef'] = 'N';
  return img.encodeJpg(image, quality: 90);
}

/// A PNG with a text chunk (where XMP travels) inserted after IHDR.
Uint8List _pngWithText(Uint8List png) {
  const ihdrEnd = 8 + 12 + 13;
  final text = 'Comment\u0000lat=32.1,lng=34.8'.codeUnits;
  final chunk = BytesBuilder()
    ..add((ByteData(4)..setUint32(0, text.length)).buffer.asUint8List())
    ..add('tEXt'.codeUnits)
    ..add(text)
    ..add([0, 0, 0, 0]);
  return Uint8List.fromList([
    ...png.sublist(0, ihdrEnd),
    ...chunk.toBytes(),
    ...png.sublist(ihdrEnd),
  ]);
}

void main() {
  test('a JPEG loses its EXIF block and keeps its picture', () {
    final original = _jpegWithExif();
    expect(img.decodeJpg(original)!.exif.isEmpty, isFalse, reason: 'fixture');

    final clean = stripPhotoMetadata(original);

    expect(clean.reencoded, isFalse);
    expect(clean.mimeType, isNull);
    expect(clean.bytes.length, lessThan(original.length));
    final decoded = img.decodeJpg(clean.bytes)!;
    expect(decoded.exif.isEmpty, isTrue);
    expect(decoded.width, 8);
    expect(decoded.getPixel(3, 3), img.decodeJpg(original)!.getPixel(3, 3));
  });

  test('a JPEG without metadata comes back as it is', () {
    final plain = img.encodeJpg(img.Image(width: 4, height: 4));
    expect(identical(stripPhotoMetadata(plain).bytes, plain), isTrue);
  });

  test('a PNG loses its text and EXIF chunks and keeps its picture', () {
    final plain = img.encodePng(img.Image(width: 4, height: 4));
    final withText = _pngWithText(plain);
    expect(withText.length, greaterThan(plain.length), reason: 'fixture');

    final clean = stripPhotoMetadata(withText);

    expect(clean.reencoded, isFalse);
    expect(clean.bytes, plain);
    expect(identical(stripPhotoMetadata(plain).bytes, plain), isTrue);
  });

  test('bytes that are no picture are returned untouched', () {
    final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
    final clean = stripPhotoMetadata(bytes);
    expect(identical(clean.bytes, bytes), isTrue);
    expect(clean.reencoded, isFalse);
    expect(identical(stripPhotoMetadata(bytes, reencode: false).bytes, bytes), isTrue);
  });

  test('a damaged JPEG is written again without metadata', () {
    final original = _jpegWithExif();
    // A wrong segment length: the lossless pass gives up, the decoder
    // (which tolerates it) rewrites the picture.
    final damaged = Uint8List.fromList(original);
    damaged[4] = 0xFF;
    damaged[5] = 0xFF;
    final clean = stripPhotoMetadata(damaged);
    if (clean.reencoded) {
      expect(clean.mimeType, 'image/jpeg');
      expect(img.decodeJpg(clean.bytes)!.exif.isEmpty, isTrue);
    } else {
      // The decoder refused too: the bytes are at least not lost.
      expect(identical(clean.bytes, damaged), isTrue);
    }
  });

  test('jpegName swaps the extension', () {
    expect(jpegName('IMG_0042.HEIC'), 'IMG_0042.jpg');
    expect(jpegName('photo'), 'photo.jpg');
    expect(jpegName('.webp'), 'photo.jpg');
    expect(jpegName('a.b.png'), 'a.b.jpg');
  });

  test('the stored pet picture carries no EXIF', () {
    final square = squarePetPhoto(_jpegWithExif());
    final decoded = img.decodeJpg(square)!;
    expect(decoded.exif.isEmpty, isTrue);
    expect(decoded.width, kPetPhotoSide);
  });
}
