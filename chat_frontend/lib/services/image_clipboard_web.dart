import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// Async Clipboard API — có ở Chrome/Edge/Safari và Firefox từ bản 127; trang
/// chạy trên HTTP thường (không phải secure context) thì `navigator.clipboard`
/// cũng vắng mặt. Khai báo `external` không làm trình duyệt thiếu API nổ: mọi
/// lời gọi đều đi sau [supportsImageClipboard].
@JS('navigator.clipboard')
external _Clipboard? get _clipboard;

extension type _Clipboard._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> write(JSArray<JSObject> items);
}

@JS('ClipboardItem')
extension type _ClipboardItem._(JSObject _) implements JSObject {
  /// [data] là object `{ '<mime>': Blob }`.
  external factory _ClipboardItem(JSObject data);
}

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray parts, _BlobOptions options);
}

extension type _BlobOptions._(JSObject _) implements JSObject {
  external factory _BlobOptions({String type});
}

/// MIME duy nhất trình duyệt cho phép ghi ảnh lên clipboard — ảnh định dạng
/// khác phải mã hoá lại trước khi ghi.
const String _clipboardImageMime = 'image/png';

bool get supportsImageClipboard =>
    globalContext.has('ClipboardItem') && _clipboard != null;

/// Đặt ảnh lên clipboard của trình duyệt.
///
/// Trình duyệt chỉ nhận PNG nên ảnh JPEG/WebP/GIF phải giải mã rồi mã hoá lại
/// — gắn nhãn `image/png` cho bytes JPEG thì app nhận dán sẽ được một tệp hỏng.
Future<bool> copyImageToClipboard(
  Uint8List bytes, {
  required String mime,
}) async {
  if (!supportsImageClipboard || bytes.isEmpty) return false;

  final pngBytes = mime == _clipboardImageMime
      ? bytes
      : await _encodeAsPng(bytes);
  if (pngBytes == null) return false;

  try {
    final blob = _Blob(
      [pngBytes.toJS].toJS,
      _BlobOptions(type: _clipboardImageMime),
    );
    final data = JSObject()..setProperty(_clipboardImageMime.toJS, blob);
    await _clipboard!.write([_ClipboardItem(data)].toJS).toDart;
    return true;
  } catch (error) {
    // Thường gặp nhất: trang đã hết "user activation" (thao tác chạm/click đã
    // quá xa) hoặc người dùng từ chối quyền ghi clipboard.
    debugPrint('[ImageClipboard] Trình duyệt từ chối ghi ảnh: $error');
    return false;
  }
}

Future<Uint8List?> _encodeAsPng(Uint8List bytes) async {
  ui.Image? decoded;
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    decoded = (await codec.getNextFrame()).image;
    codec.dispose();
    final png = await decoded.toByteData(format: ui.ImageByteFormat.png);
    return png?.buffer.asUint8List();
  } catch (error) {
    debugPrint('[ImageClipboard] Không mã hoá được ảnh sang PNG: $error');
    return null;
  } finally {
    decoded?.dispose();
  }
}
