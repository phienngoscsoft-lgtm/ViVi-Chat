// Mọi chỗ chạm `context` sau `await` đều nằm sau một lần kiểm
// `context.mounted` — lint không nhìn xuyên qua lời gọi hàm nên báo nhầm.
// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'package:chat_frontend/l10n/app_localizations.dart';
import '../core/widgets/app_toast.dart';
import '../core/widgets/download_progress_overlay.dart';
import 'active_downloads.dart';
import 'file_download_progress.dart';
import 'safe_file_name.dart';
import '../core/errors/user_facing_error.dart';
import '../core/l10n/current_l10n.dart';

/// File System Access API — chỉ Chromium (Chrome/Edge/Opera) có. Khai báo
/// `external` không làm trình duyệt khác nổ: mọi lời gọi đều đi sau
/// [_supportsSaveFilePicker].
@JS('showSaveFilePicker')
external JSPromise<_FileSystemFileHandle> _showSaveFilePicker(
  _SaveFilePickerOptions options,
);

extension type _SaveFilePickerOptions._(JSObject _) implements JSObject {
  external factory _SaveFilePickerOptions({String suggestedName});
}

extension type _FileSystemFileHandle._(JSObject _) implements JSObject {
  /// Tên tệp cuối cùng — người dùng sửa được trong hộp thoại nên có thể khác
  /// `suggestedName`.
  external String get name;

  external JSPromise<_FileSystemWritableFileStream> createWritable();
}

extension type _FileSystemWritableFileStream._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> write(JSAny data);
  external JSPromise<JSAny?> close();
}

bool get _supportsSaveFilePicker => globalContext.has('showSaveFilePicker');

/// Kết quả của nhánh "chọn nơi lưu".
enum _SavePickerResult {
  /// Đã xử lý xong — lưu xong, người dùng huỷ, hoặc đã báo lỗi. Phía gọi không
  /// được tải lại lần nữa.
  finished,

  /// Trình duyệt không có API chọn nơi lưu → phải dùng đường tải mặc định.
  unsupported,
}

/// Tải tệp về máy trên web.
///
/// Ưu tiên File System Access API (`showSaveFilePicker`) để người dùng **chọn
/// nơi lưu** như trên desktop — Chrome/Edge có, Firefox/Safari thì chưa.
/// Không hỗ trợ (hoặc API bị từ chối, vd trang chạy trong iframe, hết hạn user
/// gesture) → lùi về cách cũ: fetch thành Blob rồi kích hoạt `<a download>`,
/// tệp rơi thẳng vào thư mục Tải xuống mặc định.
/// Luôn trả `null`: trình duyệt không cho trang web biết đường dẫn tuyệt đối
/// của tệp vừa lưu, nên không có gì để ghi nhớ cho nút "mở thư mục".
Future<String?> downloadFile(
  String url, {
  String? filename,
  BuildContext? context,
  String? progressKey,
}) async {
  // Tên do người gửi đặt: `showSaveFilePicker` từ chối `suggestedName` chứa
  // ký tự đường dẫn, còn `<a download>` thì lặng lẽ đổi tên tệp.
  final name = toSafeFileName(
    (filename == null || filename.isEmpty) ? _deriveFilename(url) : filename,
  );

  if (await _saveThroughFilePicker(url, name, context, progressKey) ==
      _SavePickerResult.finished) {
    return null;
  }
  await _saveThroughBrowserDownload(url, name, context, progressKey);
  return null;
}

/// Web không có khái niệm tệp cục bộ mà trang truy cập được → nút "hiển thị
/// trong thư mục" không bao giờ hiện.
bool localFileExists(String path) => false;

/// Không làm gì: trang web không mở được trình quản lý tệp của hệ điều hành.
/// Tồn tại để phía gọi dùng chung một API với bản native.
Future<void> revealDownloadedFile(
  String filePath, {
  BuildContext? context,
}) async {}

/// Hỏi nơi lưu, rồi ghi tệp thẳng xuống chỗ người dùng chọn.
Future<_SavePickerResult> _saveThroughFilePicker(
  String url,
  String filename,
  BuildContext? context,
  String? progressKey,
) async {
  if (!_supportsSaveFilePicker) return _SavePickerResult.unsupported;

  final _FileSystemFileHandle fileHandle;
  try {
    fileHandle = await _showSaveFilePicker(
      _SaveFilePickerOptions(suggestedName: filename),
    ).toDart;
  } catch (e) {
    // Bấm Huỷ trong hộp thoại → dừng hẳn; tải ngầm về Downloads lúc đó là làm
    // trái ý người dùng. Lỗi khác (API bị chặn) mới lùi về cách cũ.
    return _isUserAbort(e)
        ? _SavePickerResult.finished
        : _SavePickerResult.unsupported;
  }

  try {
    final bytes = await _fetchBytesShowingProgress(
      url,
      filename,
      context,
      progressKey,
    );
    if (bytes == null) return _SavePickerResult.finished; // Đã bấm Huỷ.
    final writable = await fileHandle.createWritable().toDart;
    await writable.write(bytes.toJS).toDart;
    await writable.close().toDart;
    if (context != null && context.mounted) {
      // Không có nút "Mở thư mục" như bản desktop: trình duyệt không cho trang
      // web biết đường dẫn tuyệt đối, cũng không mở được trình quản lý tệp.
      AppToast.show(
        context,
        (AppLocalizations.of(context) ?? currentL10n()).fileSavedTo(
          fileHandle.name,
        ),
      );
    }
  } catch (e) {
    if (context != null && context.mounted) {
      AppToast.show(
        context,
        (AppLocalizations.of(context) ?? currentL10n()).downloadFileFailed(
          friendlyErrorMessage(e),
        ),
      );
    }
  }
  return _SavePickerResult.finished;
}

/// Đường tải mặc định của trình duyệt: fetch thành Blob rồi kích hoạt
/// `<a download>`. Fetch hỏng (CORS chặn) → trỏ anchor thẳng vào URL gốc:
/// same-origin vẫn tải được, cross-origin thì trình duyệt mở tab mới.
Future<void> _saveThroughBrowserDownload(
  String url,
  String filename,
  BuildContext? context,
  String? progressKey,
) async {
  try {
    final bytes = await _fetchBytesShowingProgress(
      url,
      filename,
      context,
      progressKey,
    );
    if (bytes == null) return; // Đã bấm Huỷ.
    final blobUrl = html.Url.createObjectUrlFromBlob(html.Blob([bytes]));
    final anchor = html.AnchorElement(href: blobUrl)
      ..download = filename
      ..style.display = 'none';
    html.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    html.Url.revokeObjectUrl(blobUrl);
  } catch (_) {
    html.AnchorElement(href: url)
      ..download = filename
      ..target = '_blank'
      ..click();
  }
}

/// Tải bytes và báo tiến trình ra giao diện; `null` khi người dùng bấm Huỷ.
///
/// Có [progressKey] → vẽ vòng tròn ngay trên tệp (xem bản native để biết vì
/// sao); không có → dải tiến trình nổi ở đáy màn hình.
Future<Uint8List?> _fetchBytesShowingProgress(
  String url,
  String fileName,
  BuildContext? context,
  String? progressKey,
) async {
  final cancelToken = DownloadCancelToken();
  final task = progressKey == null
      ? null
      : ActiveDownloads.instance.start(
          key: progressKey,
          fileName: fileName,
          onCancel: cancelToken.cancel,
        );
  final card = (task != null || context == null || !context.mounted)
      ? null
      : DownloadProgressOverlay.show(
          context,
          fileName: fileName,
          onCancel: cancelToken.cancel,
        );
  try {
    return await _fetchBytes(
      url,
      onProgress: task != null ? task.update : card?.update,
      cancelToken: cancelToken,
    );
  } on DownloadCancelledException {
    if (context != null && context.mounted) {
      AppToast.show(
        context,
        (AppLocalizations.of(context) ?? currentL10n()).downloadCancelled,
      );
    }
    return null;
  } finally {
    card?.close();
    if (task != null) ActiveDownloads.instance.finish(task);
  }
}

/// Dùng `XMLHttpRequest` thay `package:http`: trên web chỉ nó phát sự kiện
/// `progress` trong lúc tải, và `abort()` là cách cắt ngang lượt tải.
Future<Uint8List> _fetchBytes(
  String url, {
  void Function(FileDownloadProgress)? onProgress,
  DownloadCancelToken? cancelToken,
}) {
  final request = html.HttpRequest()
    ..open('GET', url)
    ..responseType = 'arraybuffer';
  cancelToken?.onCancel(request.abort);

  final completer = Completer<Uint8List>();
  request.onProgress.listen((event) {
    onProgress?.call(
      FileDownloadProgress(
        receivedBytes: event.loaded ?? 0,
        // `total` chỉ có nghĩa khi máy chủ gửi Content-Length.
        totalBytes: event.lengthComputable == true ? event.total : null,
      ),
    );
  });
  request.onLoad.listen((_) {
    if (completer.isCompleted) return;
    if (request.status != 200) {
      completer.completeError(Exception('Mã lỗi HTTP: ${request.status}'));
      return;
    }
    completer.complete((request.response as ByteBuffer).asUint8List());
  });
  request.onError.listen((_) {
    if (!completer.isCompleted) {
      completer.completeError(Exception('Không tải được tệp'));
    }
  });
  request.onAbort.listen((_) {
    if (!completer.isCompleted) {
      completer.completeError(const DownloadCancelledException());
    }
  });
  request.send();
  return completer.future;
}

/// `DOMException` tên `AbortError` — người dùng đóng hộp thoại chọn nơi lưu.
bool _isUserAbort(Object error) {
  // Lỗi do promise của JS ném ra luôn là đối tượng JS ở nhánh này; vẫn phải
  // kiểm tra kiểu để một exception Dart lọt vào đây không làm nổ chỗ đọc
  // thuộc tính. Lint chỉ cảnh báo vì kiểm tra kiểu interop không nhất quán
  // giữa các nền tảng — file này chỉ chạy trên web nên không có rủi ro đó.
  // ignore: invalid_runtime_check_with_js_interop_types
  if (error is! JSObject) return false;
  final name = error.getProperty<JSAny?>('name'.toJS);
  return name.isA<JSString>() && (name! as JSString).toDart == 'AbortError';
}

String _deriveFilename(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.pathSegments.isEmpty) return 'image';
  final last = uri.pathSegments.last;
  return last.isEmpty ? 'image' : last;
}
