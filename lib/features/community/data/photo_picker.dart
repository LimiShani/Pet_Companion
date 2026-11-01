import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../platform/photo_metadata.dart';
import '../../../services/community/data/community_models.dart';

enum PhotoSource { gallery, camera }

/// Lets the user choose a picture for a post. Behind an interface so
/// widget tests can inject a fake instead of the platform picker.
abstract class PhotoPicker {
  /// The chosen picture, or `null` when the user backed out.
  Future<PickedPhoto?> pick(PhotoSource source);
}

/// [PhotoPicker] backed by the `image_picker` plugin. Pictures are scaled
/// down and re-encoded on the device so uploads stay small.
class ImagePickerPhotoPicker implements PhotoPicker {
  ImagePickerPhotoPicker([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Longest side of an uploaded picture, in pixels.
  /// Shown at most phone-screen wide; every byte is downloaded by each
  /// member who scrolls past it (egress), so 1280 px at quality 75.
  static const maxDimension = 1280.0;

  @override
  Future<PickedPhoto?> pick(PhotoSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source == PhotoSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: maxDimension,
        maxHeight: maxDimension,
        imageQuality: 75,
      );
      if (file == null) return null;
      // Without the camera's metadata (GPS position, time, device): the
      // picture goes to every member.
      final clean = stripPhotoMetadata(await file.readAsBytes());
      return PickedPhoto(
        bytes: clean.bytes,
        name: clean.reencoded ? jpegName(file.name) : file.name,
        mimeType: clean.mimeType ?? file.mimeType,
      );
    } on PlatformException {
      throw CommunityException(
        source == PhotoSource.camera
            ? CommunityFailure.cameraNotAllowed
            : CommunityFailure.photosNotAllowed,
      );
    }
  }
}

final photoPickerProvider = Provider<PhotoPicker>(
  (ref) => ImagePickerPhotoPicker(),
);
