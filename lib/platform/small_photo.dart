import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// The longest side of a small photo. A card fills a phone's width, where
/// this still looks sharp at about a third of the full photo's bytes.
const smallPhotoSide = 720;

/// [bytes] as a JPEG of at most [smallPhotoSide] pixels, for lists. `null`
/// when that saves nothing (the photo is about that size already) or the
/// picture cannot be read.
///
/// Takes a moment on a large photo: run it with `compute`.
Uint8List? smallPhoto(Uint8List bytes) {
  final img.Image? photo;
  try {
    photo = img.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (photo == null) return null;
  final wide = photo.width >= photo.height;
  if ((wide ? photo.width : photo.height) <= smallPhotoSide * 1.2) return null;
  var small = img.copyResize(
    photo,
    width: wide ? smallPhotoSide : null,
    height: wide ? null : smallPhotoSide,
    interpolation: img.Interpolation.average,
  );
  // JPEG has no see-through pixels: they would come out black.
  if (small.hasAlpha) {
    small = img.compositeImage(
      img.Image(width: small.width, height: small.height)
        ..clear(img.ColorRgb8(255, 255, 255)),
      small,
    );
  }
  final out = img.encodeJpg(small, quality: 72);
  return out.length < bytes.length * 0.8 ? out : null;
}
