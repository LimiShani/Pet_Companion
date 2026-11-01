import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A photo with the metadata removed. [mimeType] is set when the bytes
/// had to be re-encoded and are now of another type than they came in.
typedef CleanPhoto = ({Uint8List bytes, String? mimeType, bool reencoded});

/// [bytes] without the metadata a camera or a gallery adds: EXIF (which
/// carries the GPS position, the time and the device), XMP and IPTC.
///
/// A photo picked from the gallery was often taken at home; posted to the
/// feed, a chat or a lost-pet alert it would tell every member where that
/// is, so every picker strips it before the bytes leave the device.
///
/// JPEG and PNG are stripped losslessly: the segments or chunks that hold
/// metadata are left out and the picture itself is untouched. Anything
/// else (or a damaged file) is decoded and written again as a JPEG without
/// metadata, or as a PNG when it was one; when even that fails the bytes
/// are returned as they are, so a photo is never lost over its metadata.
/// With [reencode] false that last step is skipped and other formats are
/// returned unchanged.
CleanPhoto stripPhotoMetadata(Uint8List bytes, {bool reencode = true}) {
  final stripped = _isJpeg(bytes)
      ? _stripJpeg(bytes)
      : _isPng(bytes)
      ? _stripPng(bytes)
      : null;
  if (stripped != null) {
    return (bytes: stripped, mimeType: null, reencoded: false);
  }
  if (!reencode) return (bytes: bytes, mimeType: null, reencoded: false);
  return _reencode(bytes);
}

/// [name] for a photo that [stripPhotoMetadata] re-encoded as a JPEG.
String jpegName(String name) {
  final dot = name.lastIndexOf('.');
  final stem = dot < 0 ? name : name.substring(0, dot);
  return '${stem.isEmpty ? 'photo' : stem}.jpg';
}

bool _isJpeg(Uint8List b) =>
    b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;

const _pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

bool _isPng(Uint8List b) {
  if (b.length < 8) return false;
  for (var i = 0; i < 8; i++) {
    if (b[i] != _pngSignature[i]) return false;
  }
  return true;
}

/// JPEG: every segment is `FF`, a marker, and (except for the markers
/// without a body) a big-endian length that includes its own two bytes.
/// APP1 holds EXIF and XMP, APP13 holds IPTC; both are dropped. From the
/// start of scan (SOS) on, the rest is picture data and is copied as is.
Uint8List? _stripJpeg(Uint8List b) {
  final out = BytesBuilder(copy: false);
  out.add(b.sublist(0, 2));
  var pos = 2;
  var changed = false;
  while (pos + 1 < b.length) {
    if (b[pos] != 0xFF) return null;
    final marker = b[pos + 1];
    if (marker == 0xFF) {
      // Fill byte before a marker.
      pos += 1;
      continue;
    }
    if (marker == 0xD8 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      out.add(b.sublist(pos, pos + 2));
      pos += 2;
      continue;
    }
    if (marker == 0xDA || marker == 0xD9) {
      out.add(b.sublist(pos));
      return changed ? out.toBytes() : b;
    }
    if (pos + 3 >= b.length) return null;
    final length = (b[pos + 2] << 8) | b[pos + 3];
    if (length < 2 || pos + 2 + length > b.length) return null;
    if (marker == 0xE1 || marker == 0xED) {
      changed = true;
    } else {
      out.add(b.sublist(pos, pos + 2 + length));
    }
    pos += 2 + length;
  }
  return null;
}

/// PNG: after the signature, chunks of length, type, data and CRC. The
/// `eXIf` chunk holds EXIF; the three text chunks can hold XMP or
/// anything a program wrote. All four are dropped.
Uint8List? _stripPng(Uint8List b) {
  const dropped = {'eXIf', 'tEXt', 'zTXt', 'iTXt'};
  final data = ByteData.sublistView(b);
  final out = BytesBuilder(copy: false);
  out.add(b.sublist(0, 8));
  var pos = 8;
  var changed = false;
  while (pos + 8 <= b.length) {
    final length = data.getUint32(pos);
    final end = pos + 12 + length;
    if (end > b.length) return null;
    final type = String.fromCharCodes(b.sublist(pos + 4, pos + 8));
    if (dropped.contains(type)) {
      changed = true;
    } else {
      out.add(b.sublist(pos, end));
    }
    pos = end;
    if (type == 'IEND') break;
  }
  if (pos < 8 + 12) return null;
  return changed ? out.toBytes() : b;
}

CleanPhoto _reencode(Uint8List bytes) {
  img.Image? image;
  try {
    image = img.decodeImage(bytes);
  } catch (_) {
    image = null;
  }
  if (image == null) return (bytes: bytes, mimeType: null, reencoded: false);
  image.exif = img.ExifData();
  image.textData = null;
  final png = _isPng(bytes);
  final clean = png
      ? img.encodePng(image)
      : img.encodeJpg(image, quality: 90);
  return (
    bytes: clean,
    mimeType: png ? 'image/png' : 'image/jpeg',
    reencoded: true,
  );
}
