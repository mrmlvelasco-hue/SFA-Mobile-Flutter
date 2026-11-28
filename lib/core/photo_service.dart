import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// A photo taken with the camera.
class CapturedPhoto {
  const CapturedPhoto({required this.bytes, required this.takenAt, this.path});

  final Uint8List bytes;
  final DateTime takenAt;

  /// Where the camera saved it on the phone (may be cleared by the system later).
  final String? path;

  String get dataUrl => 'data:image/jpeg;base64,${base64Encode(bytes)}';
}

/// The camera. [instance] is replaced in tests.
abstract class PhotoService {
  static PhotoService instance = ImagePickerPhotoService();

  /// Opens the camera (no gallery: the photo must be taken now). Null when cancelled.
  Future<CapturedPhoto?> takePhoto({required int maxSizePx, required int quality});
}

class ImagePickerPhotoService implements PhotoService {
  final _picker = ImagePicker();

  @override
  Future<CapturedPhoto?> takePhoto({required int maxSizePx, required int quality}) async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      maxWidth: maxSizePx.toDouble(),
      maxHeight: maxSizePx.toDouble(),
      imageQuality: quality,
    );
    if (file == null) return null;
    return CapturedPhoto(bytes: await file.readAsBytes(), takenAt: DateTime.now(), path: file.path);
  }
}
