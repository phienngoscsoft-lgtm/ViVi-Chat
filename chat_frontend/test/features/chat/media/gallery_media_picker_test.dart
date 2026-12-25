import 'package:chat_frontend/features/chat/media/gallery_media_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

/// Trình chọn ảnh của macOS/Windows: không giới hạn số ảnh, trả hết những gì
/// người dùng chọn.
class _UnlimitedImagePicker extends ImagePickerPlatform {
  _UnlimitedImagePicker(this.pickedImages);

  final List<XFile> pickedImages;

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async => pickedImages;
}

void main() {
  test(
    'Trình chọn trả nhiều hơn giới hạn → giữ đủ để nơi gọi còn báo thừa',
    () async {
      final previousPicker = ImagePickerPlatform.instance;
      addTearDown(() => ImagePickerPlatform.instance = previousPicker);
      ImagePickerPlatform.instance = _UnlimitedImagePicker([
        for (int i = 1; i <= 6; i++) XFile('/anh_$i.jpg'),
      ]);

      final picked = await pickGalleryImages(limit: 4);

      expect(picked, hasLength(6));
    },
  );
}
