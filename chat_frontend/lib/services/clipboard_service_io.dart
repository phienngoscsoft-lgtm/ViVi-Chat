import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:path/path.dart' as p;

import '../core/utils/diag_log.dart';
import 'clipboard_service.dart';

typedef PasteHandler = Future<void> Function(List<ClipboardFile> files);

/// Dán ảnh/tệp đã copy ở hệ điều hành vào khung soạn tin — nhánh desktop
/// native (Windows / macOS / Linux).
///
/// Trên web trình duyệt bắn sự kiện `paste` toàn cục nên khung soạn tin đăng ký
/// để được gọi (xem `clipboard_service_web.dart`). Native không có sự kiện
/// tương đương: khung soạn tin nhận Ctrl/Cmd+V thì tự gọi [readClipboardFiles]
/// và tự nhận kết quả.
///
/// Cố ý KHÔNG giữ "khung soạn tin đang đăng ký" ở nhánh này. Bấm thông báo mở
/// một hội thoại chồng lên hội thoại đang xem tạo ra hai khung soạn cùng sống;
/// một ô đăng ký dùng chung sẽ còn trỏ vào khung đã đóng và nuốt mất ảnh dán
/// cho tới khi tắt app.
class ClipboardService {
  ClipboardService._();

  /// Ảnh chụp màn hình hoặc ảnh copy từ trình duyệt không kèm tên tệp — sinh
  /// tên theo mốc thời gian để upload vẫn có filename hợp lệ.
  static const String _pastedImageNamePrefix = 'pasted_image_';

  /// Preview khung soạn tin chỉ cần biết "ảnh hay tệp thường"; mime đầy đủ do
  /// `AttachmentRepository` suy lại từ tên tệp lúc upload.
  ///
  /// Chỉ liệt kê định dạng `Image.memory` dựng được — HEIC của iPhone không
  /// nằm trong đó, gắn mime ảnh cho nó sẽ cho ra ô preview lỗi thay vì icon
  /// tệp.
  static const Map<String, String> _imageMimeTypeByExtension = {
    '.jpg': 'image/jpeg',
    '.jpeg': 'image/jpeg',
    '.png': 'image/png',
    '.gif': 'image/gif',
    '.webp': 'image/webp',
    '.bmp': 'image/bmp',
  };

  static const String _fallbackMimeType = 'application/octet-stream';

  /// Chỉ có tác dụng trên web, nơi trình duyệt đẩy sự kiện `paste`. Giữ cùng
  /// chữ ký để khung soạn tin gọi chung cho mọi nền tảng.
  static void registerPasteHandler(PasteHandler handler) {}

  static void unregisterPasteHandler(PasteHandler handler) {}

  /// Ưu tiên tệp thật (copy từ Explorer/Finder) rồi mới tới ảnh bitmap (chụp
  /// màn hình, copy ảnh trong trình duyệt) — copy một tệp ảnh đặt cả hai dạng
  /// lên clipboard, lấy tệp gốc thì giữ được tên và không phải tái mã hoá.
  ///
  /// Rỗng khi clipboard không có ảnh/tệp nào đọc được — phía gọi dán text như
  /// thường. Không ném lỗi: mọi trục trặc đọc clipboard được ghi vào log chẩn
  /// đoán vì bản release không có console.
  static Future<List<ClipboardFile>> readClipboardFiles() async {
    final copiedFiles = await _readCopiedFiles();
    if (copiedFiles.isNotEmpty) return copiedFiles;

    final copiedImage = await _readCopiedImage();
    return copiedImage == null ? const [] : [copiedImage];
  }

  static Future<List<ClipboardFile>> _readCopiedFiles() async {
    final List<String> paths;
    try {
      paths = await Pasteboard.files();
    } catch (error) {
      DiagLog.log('[PASTE] không đọc được danh sách tệp từ clipboard: $error');
      return const [];
    }

    final files = <ClipboardFile>[];
    for (final path in paths) {
      final file = await _readCopiedFile(path);
      if (file != null) files.add(file);
    }
    return files;
  }

  /// `null` khi [path] không phải tệp đọc được: thư mục, tệp đã xoá, tệp đang
  /// bị ứng dụng khác khoá hoặc tệp chỉ-trên-mây chưa tải về.
  static Future<ClipboardFile?> _readCopiedFile(String path) async {
    final file = File(path);
    try {
      // Copy thư mục cũng để lại đường dẫn trong clipboard — app chỉ gửi tệp.
      if (!await file.exists()) return null;
      return ClipboardFile(
        bytes: await file.readAsBytes(),
        name: p.basename(path),
        mimeType: _mimeTypeOf(path),
      );
    } on FileSystemException catch (error) {
      // Không ghi đường dẫn: nó thường chứa tên tài khoản máy của người dùng.
      DiagLog.log(
        '[PASTE] bỏ qua tệp không đọc được trong clipboard: ${error.message} '
        '(${error.osError?.message})',
      );
      return null;
    }
  }

  static Future<ClipboardFile?> _readCopiedImage() async {
    final Uint8List? bytes;
    try {
      bytes = await Pasteboard.image;
    } catch (error) {
      DiagLog.log('[PASTE] không đọc được ảnh từ clipboard: $error');
      return null;
    }
    if (bytes == null || bytes.isEmpty) return null;

    // Windows trả ảnh clipboard ở dạng BMP (CF_DIB); backend chỉ nhận
    // jpeg/png/webp/gif nên phải mã hoá lại. macOS/Linux đã trả sẵn PNG.
    final pngBytes = Platform.isWindows ? await _encodeAsPng(bytes) : bytes;
    if (pngBytes == null) return null;

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    return ClipboardFile(
      bytes: pngBytes,
      name: '$_pastedImageNamePrefix$timestamp.png',
      mimeType: 'image/png',
    );
  }

  static Future<Uint8List?> _encodeAsPng(Uint8List bytes) async {
    ui.Image? decoded;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      decoded = (await codec.getNextFrame()).image;
      codec.dispose();
      final png = await decoded.toByteData(format: ui.ImageByteFormat.png);
      return png?.buffer.asUint8List();
    } catch (error) {
      DiagLog.log('[PASTE] không mã hoá được ảnh clipboard sang PNG: $error');
      return null;
    } finally {
      decoded?.dispose();
    }
  }

  static String _mimeTypeOf(String path) {
    final extension = p.extension(path).toLowerCase();
    return _imageMimeTypeByExtension[extension] ?? _fallbackMimeType;
  }
}
