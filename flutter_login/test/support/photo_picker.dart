import 'dart:convert';

// Testing the platform boundary keeps the real form/upload flow in the tests.
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

class TestPhotoPicker extends ImagePickerPlatform {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => XFile.fromData(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aD1sAAAAASUVORK5CYII=',
    ),
    name: 'test-photo.png',
    mimeType: 'image/png',
  );
}

void installTestPhotoPicker() =>
    ImagePickerPlatform.instance = TestPhotoPicker();
