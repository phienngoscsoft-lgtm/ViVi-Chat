import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import '../../../data/attachment_repository.dart';

/// Số tệp tối đa mỗi lần chọn từ thư viện máy.
const int maxGalleryPickCount = 10;

/// Nút "Ảnh/Video" có chọn được video hay chỉ ảnh.
///
/// Web chỉ chọn ảnh: `image_picker_for_web` (3.1.x) trong `pickMultipleMedia`
/// chỉ nén ảnh khi đoán được mime từ `path`, mà path trên web là blob URL →
/// mọi ảnh bị gửi nguyên bản nặng. Trên web video vẫn gửi được bằng nút đính
/// kèm tệp hoặc kéo thả.
const bool galleryPickerIncludesVideo = !kIsWeb;

/// Cho image_picker trên Android dùng trình chọn ảnh của hệ thống. Gọi một lần
/// lúc khởi động để mọi lối chọn ảnh trong app cùng một kiểu.
///
/// Mặc định plugin (0.8.13) không dùng nó: `pickMultipleMedia` rơi về
/// ACTION_GET_CONTENT kiểu `*/*` kèm extra sai tên (`CONTENT_TYPE` thay vì
/// `EXTRA_MIME_TYPES`) → nút "Ảnh/Video" mở trình chọn tệp chung, hiện cả APK.
/// Máy không có trình chọn ảnh, androidx tự lùi về ACTION_OPEN_DOCUMENT lọc
/// đúng ảnh/video.
void useSystemPhotoPickerOnAndroid() {
  final platform = ImagePickerPlatform.instance;
  if (platform is ImagePickerAndroid) platform.useAndroidPhotoPicker = true;
}

/// Mở trình chọn ảnh/video của hệ thống. Trả rỗng khi người dùng huỷ.
Future<List<XFile>> pickGalleryMedia() {
  final picker = ImagePicker();
  if (!galleryPickerIncludesVideo) {
    // Web: để plugin nén vì `flutter_image_compress` không chạy trên web, và
    // plugin đã tự chừa GIF ra (maxWidth/imageQuality không áp cho gif).
    return picker.pickMultiImage(
      limit: maxGalleryPickCount,
      imageQuality: 80,
      maxWidth: 1600,
      maxHeight: 1600,
    );
  }
  // Native: không truyền tham số nén — plugin re-encode MỌI ảnh kể cả GIF
  // (ImageResizer của image_picker_android không xét định dạng). Ảnh được
  // `prepareImageForSend` nén lại, video do hàng đợi gửi nén trước khi tải lên.
  return picker.pickMultipleMedia(limit: maxGalleryPickCount);
}

/// Tệp chọn được là video. Android/iOS thường không báo mime cho tệp
/// image_picker trả về nên phải suy từ đuôi tệp.
bool isPickedVideo(XFile file) {
  final mime = file.mimeType ?? AttachmentRepository.mimeTypeFor(file.name);
  return mime.startsWith('video/');
}
