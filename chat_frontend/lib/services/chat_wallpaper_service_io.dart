import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Hình nền chat từ ảnh thiết bị (bản native).
///
/// Ảnh được copy vào `<documents>/chat_wallpapers/` và chỉ lưu TÊN FILE trong
/// key nền (không lưu đường dẫn tuyệt đối) — trên iOS đường dẫn container đổi
/// sau mỗi lần cập nhật app, lưu tuyệt đối sẽ gãy nền sau khi update.
const bool chatWallpaperSupported = true;

const String _wallpaperFolderName = 'chat_wallpapers';

/// Cache đường dẫn thư mục wallpaper để build [DecorationImage] đồng bộ trong
/// `build()`. Được gán trong [ensureChatWallpaperDirCached].
String? _cachedWallpaperDirPath;

Future<Directory> _wallpaperDir() async {
  final documents = await getApplicationDocumentsDirectory();
  final dir = Directory('${documents.path}/$_wallpaperFolderName');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  _cachedWallpaperDirPath = dir.path;
  return dir;
}

/// Bảo đảm đường dẫn thư mục wallpaper đã được cache trước khi UI cần dựng
/// decoration đồng bộ. Gọi trước khi emit state key dạng `image:...`.
Future<void> ensureChatWallpaperDirCached() => _wallpaperDir();

/// Mở thư viện ảnh cho người dùng chọn wallpaper, copy vào thư mục app và trả
/// về tên file đã lưu. Trả `null` nếu người dùng hủy chọn.
Future<String?> pickAndSaveChatWallpaper(String chatId) async {
  final picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    // Giới hạn kích thước: wallpaper chỉ cần đủ nét cho màn hình, tránh giữ
    // ảnh gốc hàng chục MB trong documents.
    maxWidth: 2048,
    maxHeight: 2048,
    imageQuality: 85,
  );
  if (picked == null) return null;

  final dir = await _wallpaperDir();
  final fileName =
      'wallpaper_${chatId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
  await File(picked.path).copy('${dir.path}/$fileName');
  return fileName;
}

/// Dựng [DecorationImage] cho wallpaper đã lưu. Trả `null` khi thư mục chưa
/// được cache (chưa init) hoặc file đã mất — caller fallback về nền mặc định.
DecorationImage? chatWallpaperDecorationImage(String fileName) {
  final dirPath = _cachedWallpaperDirPath;
  if (dirPath == null) return null;
  final file = File('$dirPath/$fileName');
  if (!file.existsSync()) return null;
  return DecorationImage(image: FileImage(file), fit: BoxFit.cover);
}
