// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';
import 'clipboard_service.dart';

typedef PasteHandler = Future<void> Function(List<ClipboardFile> files);

/// Dán ảnh/tệp vào khung soạn tin — nhánh web: trình duyệt bắn sự kiện `paste`
/// toàn cục, và đó cũng là nơi duy nhất nó cho phép đọc tệp trong clipboard.
class ClipboardService {
  /// Các khung soạn tin đang sống, theo thứ tự dựng; khung dựng sau cùng nhận
  /// tệp dán.
  ///
  /// Phải là ngăn xếp chứ không phải một ô: bấm thông báo mở một hội thoại
  /// chồng lên hội thoại đang xem tạo ra hai khung soạn cùng sống. Khi khung
  /// trên đóng, khung dưới phải nhận lại — nó không tự đăng ký lại vì chưa hề
  /// bị huỷ, nên với một ô duy nhất thì dán ảnh chết tới khi tải lại trang.
  static final List<PasteHandler> _handlers = [];
  static void Function(html.Event)? _listener;

  static void registerPasteHandler(PasteHandler handler) {
    _handlers.add(handler);
    html.window.console.log('[ClipboardService] registerPasteHandler called');
    if (_listener == null) {
      _listener = (html.Event event) {
        html.window.console.log(
          '[ClipboardService] Global paste event captured!',
        );
        final dynamic dynEvent = event;
        final dynamic clipboardData = dynEvent.clipboardData;
        if (clipboardData != null) {
          _handlePasteEvent(event);
        } else {
          html.window.console.log('[ClipboardService] clipboardData is null');
        }
      };
      html.window.addEventListener('paste', _listener!, true);
      html.window.console.log(
        '[ClipboardService] addEventListener paste true registered on window',
      );
    }
  }

  /// Có cùng chữ ký với nhánh native để khung soạn tin gọi chung, nhưng web
  /// không tự đọc được: trình duyệt chỉ lộ tệp trong clipboard bên trong sự
  /// kiện `paste`, và sự kiện đó đã đẩy tệp sang khung soạn đang đăng ký.
  static Future<List<ClipboardFile>> readClipboardFiles() async => const [];

  static void unregisterPasteHandler(PasteHandler handler) {
    html.window.console.log('[ClipboardService] unregisterPasteHandler called');
    _handlers.remove(handler);
    if (_handlers.isNotEmpty || _listener == null) return;

    html.window.removeEventListener('paste', _listener!, true);
    _listener = null;
    html.window.console.log('[ClipboardService] Event listener removed');
  }

  static Future<void> _handlePasteEvent(html.Event event) async {
    if (_handlers.isEmpty) {
      html.window.console.log('[ClipboardService] no handler, returning');
      return;
    }

    final dynamic dynEvent = event;
    final dynamic clipboardData = dynEvent.clipboardData;
    if (clipboardData == null) return;

    final dynamic files = clipboardData.files;
    if (files == null) {
      html.window.console.log('[ClipboardService] files object is null');
      return;
    }

    final dynamic types = clipboardData.types;
    html.window.console.log('[ClipboardService] clipboardData.types = $types');

    final int? length = files.length as int?;
    html.window.console.log('[ClipboardService] files.length = $length');
    if (length == null || length == 0) {
      html.window.console.log(
        '[ClipboardService] files.length is 0 or null, skipping custom handling',
      );
      return;
    }

    // Prevent default browser paste behavior and stop propagation SYNCHRONOUSLY
    // to prevent Flutter text field from pasting the text filename/path.
    event.preventDefault();
    event.stopPropagation();
    html.window.console.log(
      '[ClipboardService] preventDefault and stopPropagation executed synchronously',
    );

    final List<ClipboardFile> clipboardFiles = [];
    for (int i = 0; i < length; i++) {
      final dynamic file = files.item(i);
      if (file == null) continue;

      final String name =
          file.name as String? ??
          'pasted_image_${DateTime.now().millisecondsSinceEpoch}.png';
      final String mimeType = file.type as String? ?? 'image/png';
      html.window.console.log(
        '[ClipboardService] Processing file index $i: name=$name, type=$mimeType',
      );

      final reader = html.FileReader();
      final blob = file as html.Blob;
      reader.readAsDataUrl(blob);
      await reader.onLoadEnd.first;

      final dynamic result = reader.result;
      if (result is String) {
        try {
          final String base64Str = result.substring(result.indexOf(',') + 1);
          final Uint8List bytes = base64Decode(base64Str);
          clipboardFiles.add(
            ClipboardFile(bytes: bytes, name: name, mimeType: mimeType),
          );
          html.window.console.log(
            '[ClipboardService] File index $i read & decoded successfully: ${bytes.length} bytes',
          );
        } catch (e) {
          html.window.console.log(
            '[ClipboardService] File index $i failed to decode base64: $e',
          );
        }
      } else {
        html.window.console.log(
          '[ClipboardService] File index $i failed: result is not String',
        );
      }
    }

    // Đọc tệp là bất đồng bộ: khung soạn trên cùng lúc bắt sự kiện có thể đã
    // đóng trong lúc chờ, nên chọn nơi nhận ở thời điểm giao.
    final handler = _handlers.lastOrNull;
    if (clipboardFiles.isNotEmpty && handler != null) {
      html.window.console.log(
        '[ClipboardService] Dispatched ${clipboardFiles.length} files to handler',
      );
      await handler(clipboardFiles);
    }
  }
}
