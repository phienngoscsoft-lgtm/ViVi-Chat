import 'package:flutter/painting.dart';

/// Bản web: chưa hỗ trợ wallpaper từ ảnh thiết bị (không có filesystem bền
/// vững để giữ ảnh giữa các phiên). UI dựa vào cờ này để ẩn tùy chọn.
const bool chatWallpaperSupported = false;

Future<void> ensureChatWallpaperDirCached() async {}

Future<String?> pickAndSaveChatWallpaper(String chatId) async => null;

DecorationImage? chatWallpaperDecorationImage(String fileName) => null;
