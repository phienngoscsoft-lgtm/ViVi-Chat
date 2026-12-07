// Mọi lần chạm `context` sau `await` đều đi qua [_toast] / [_text] /
// [_toastWithAction], và cả ba đều tự kiểm `context.mounted` trước khi dùng.
// Lint không nhìn xuyên được qua lời gọi hàm nên báo nhầm ở từng chỗ gọi.
// ignore_for_file: use_build_context_synchronously

import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:chat_frontend/l10n/app_localizations.dart';
import '../core/widgets/app_toast.dart';
import '../core/widgets/download_progress_overlay.dart';
import 'active_downloads.dart';
import 'device_download_storage.dart';
import 'file_download_progress.dart';
import 'safe_file_name.dart';
import '../core/errors/user_facing_error.dart';
import '../core/l10n/current_l10n.dart';

/// Tải attachment về máy trên nền tảng native (không phải web).
///
/// Trả về đường dẫn tệp trên đĩa khi lưu ở desktop, `null` khi người dùng
/// huỷ, khi tải hỏng, hoặc trên mobile — ở đó không có lệnh "mở thư mục chứa
/// tệp" nên không cần nhớ đường dẫn.
///
/// [progressKey] (id attachment, hoặc URL với tin cũ không có id) nói rằng
/// **đã có widget vẽ tiến trình ngay trên tệp** — vòng tròn quanh biểu tượng
/// tệp. Lúc đó không bật dải tiến trình nổi nữa, vì nó che mất khung chat.
Future<String?> downloadFile(
  String url, {
  String? filename,
  BuildContext? context,
  String? progressKey,
}) async {
  final uri = Uri.tryParse(url);
  if (uri == null) {
    _toast(context, (l10n) => (l10n ?? currentL10n()).invalidFilePath);
    return null;
  }

  if (Platform.isAndroid || Platform.isIOS) {
    await _downloadToDeviceStorage(
      uri,
      filename: filename,
      context: context,
      progressKey: progressKey,
    );
    return null;
  }
  return _downloadToChosenFile(
    uri,
    filename: filename,
    context: context,
    progressKey: progressKey,
  );
}

/// Tệp vẫn còn nằm đúng chỗ đã lưu hay không (người dùng có thể đã xoá hoặc
/// chuyển đi). Trên web luôn `false` — xem bản `file_downloader_web.dart`.
bool localFileExists(String path) {
  try {
    return File(path).existsSync();
  } catch (_) {
    return false;
  }
}

/// Mobile — tải xong lưu thẳng vào máy rồi báo một câu "đã tải xong".
///
/// Không bật share sheet: người bấm "Lưu về máy" muốn có tệp trong máy, bắt
/// họ chọn tiếp một app để chia sẻ là thừa một bước và dễ hiểu nhầm.
Future<void> _downloadToDeviceStorage(
  Uri uri, {
  String? filename,
  BuildContext? context,
  String? progressKey,
}) async {
  final name = _resolveFilename(filename, uri);
  try {
    final bytes = await _fetchBytesShowingProgress(
      uri,
      name,
      context,
      progressKey,
    );
    if (bytes == null) return; // Người dùng bấm Huỷ.

    final savedFile = await saveToDeviceDownloads(bytes, name);
    final savedName = p.basename(savedFile.path);
    _toast(context, (l10n) {
      final strings = l10n ?? currentL10n();
      return Platform.isIOS
          ? strings.fileDownloadedToFilesApp(savedName)
          : strings.fileDownloadedToDownloads(savedName);
    });
  } catch (e) {
    _toast(
      context,
      (l10n) =>
          (l10n ?? currentL10n()).downloadFileFailed(friendlyErrorMessage(e)),
    );
  }
}

/// Desktop — hộp thoại "Lưu thành…" của hệ điều hành: người dùng chọn thư mục
/// **và sửa được tên tệp**, sau đó bytes mới được ghi xuống đúng chỗ đó.
///
/// Lưu xong toast kèm nút mở thư mục chứa tệp — không có nó, người dùng phải
/// tự nhớ mình vừa lưu vào đâu.
Future<String?> _downloadToChosenFile(
  Uri uri, {
  String? filename,
  BuildContext? context,
  String? progressKey,
}) async {
  try {
    String? initialDir;
    try {
      initialDir = (await getDownloadsDirectory())?.path;
    } catch (_) {
      // Nền tảng không có thư mục Tải xuống chuẩn → để hộp thoại tự chọn chỗ
      // mở mặc định.
    }

    final suggestedName = _resolveFilename(filename, uri);
    final extension = fileExtensionOf(suggestedName);

    final chosenPath = await FilePicker.platform.saveFile(
      dialogTitle: _text(
        context,
        (l10n) => (l10n ?? currentL10n()).saveFileDialogTitle,
      ),
      fileName: suggestedName,
      initialDirectory: initialDir,
      // Bộ lọc theo đúng loại tệp đang tải, để hộp thoại không bày ra mọi thứ.
      type: extension.isEmpty ? FileType.any : FileType.custom,
      allowedExtensions: extension.isEmpty ? null : [extension],
    );
    if (chosenPath == null) return null; // Người dùng bấm Huỷ.

    // Hộp thoại Windows không tự gắn lại đuôi khi người dùng gõ đè tên — tự
    // gắn ở đây, nếu không tệp lưu ra sẽ không mở được bằng ứng dụng nào.
    final savePath = withExtension(chosenPath, extension);

    final bytes = await _fetchBytesShowingProgress(
      uri,
      p.basename(savePath),
      context,
      progressKey,
    );
    if (bytes == null) return null; // Người dùng bấm Huỷ giữa chừng.
    await File(savePath).writeAsBytes(bytes);

    _toastWithAction(
      context,
      (l10n) => (l10n ?? currentL10n()).fileSavedTo(p.basename(savePath)),
      actionLabel: (l10n) => (l10n ?? currentL10n()).openContainingFolder,
      onAction: () => revealDownloadedFile(savePath, context: context),
    );
    return savePath;
  } catch (e) {
    _toast(
      context,
      (l10n) =>
          (l10n ?? currentL10n()).downloadFileFailed(friendlyErrorMessage(e)),
    );
    return null;
  }
}

/// Mở trình quản lý tệp của hệ điều hành tại tệp đã lưu.
///
/// Windows / macOS chọn sẵn (highlight) đúng tệp; Linux chỉ mở được thư mục
/// chứa vì `xdg-open` không có tham số chọn tệp.
Future<void> revealDownloadedFile(
  String filePath, {
  BuildContext? context,
}) async {
  final directory = p.dirname(filePath);
  try {
    if (Platform.isWindows) {
      await Process.run('explorer.exe', explorerSelectArguments(filePath));
    } else if (Platform.isMacOS) {
      await Process.run('open', ['-R', filePath]);
    } else {
      await Process.run('xdg-open', [directory]);
    }
  } catch (_) {
    _toast(context, (l10n) => (l10n ?? currentL10n()).openFolderFailed);
  }
}

/// Tham số cho `explorer.exe` để mở thư mục và chọn sẵn [filePath].
///
/// `/select,` và đường dẫn **phải là hai tham số riêng**: trên Windows,
/// `Process.run` bọc ngoặc kép cả tham số nào có dấu cách. Gộp chung thành
/// `"/select,C:\…\tệp (8).zip"` thì Explorer không nhận ra lệnh chọn tệp và
/// mở Documents. Tách ra thì chỉ đường dẫn bị bọc —
/// `/select, "C:\…\tệp (8).zip"` — dạng Explorer hiểu đúng.
@visibleForTesting
List<String> explorerSelectArguments(String filePath) => ['/select,', filePath];

/// Tải bytes và báo tiến trình ra giao diện.
///
/// Có [progressKey] → tiến trình chảy vào [ActiveDownloads] để widget của tệp
/// tự vẽ vòng tròn; không có → dựng dải tiến trình nổi ở đáy màn hình.
///
/// Trả `null` khi người dùng bấm "Huỷ" — huỷ là ý định của chính họ nên chỉ
/// báo nhẹ một câu, không phải lỗi. Mọi lỗi khác ném tiếp cho phía gọi xử lý.
Future<Uint8List?> _fetchBytesShowingProgress(
  Uri uri,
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
      uri,
      onProgress: task != null ? task.update : card?.update,
      cancelToken: cancelToken,
    );
  } on DownloadCancelledException {
    _toast(context, (l10n) => (l10n ?? currentL10n()).downloadCancelled);
    return null;
  } finally {
    card?.close();
    if (task != null) ActiveDownloads.instance.finish(task);
  }
}

/// Đọc theo từng khối để biết đã tải được bao nhiêu — `http.get` chỉ trả về
/// khi tệp đã về hết, nên không dựng được thanh tiến trình từ nó.
Future<Uint8List> _fetchBytes(
  Uri uri, {
  void Function(FileDownloadProgress)? onProgress,
  DownloadCancelToken? cancelToken,
}) async {
  final client = http.Client();
  // Đóng client giữa chừng là cách duy nhất cắt được stream đang đọc dở.
  cancelToken?.onCancel(client.close);
  try {
    final response = await client.send(http.Request('GET', uri));
    if (response.statusCode != 200) {
      throw Exception('Mã lỗi HTTP: ${response.statusCode}');
    }

    final totalBytes = response.contentLength;
    final buffer = BytesBuilder(copy: false);
    onProgress?.call(
      FileDownloadProgress(receivedBytes: 0, totalBytes: totalBytes),
    );
    await for (final chunk in response.stream) {
      buffer.add(chunk);
      onProgress?.call(
        FileDownloadProgress(
          receivedBytes: buffer.length,
          totalBytes: totalBytes,
        ),
      );
    }
    if (cancelToken?.isCancelled ?? false) {
      throw const DownloadCancelledException();
    }
    return buffer.takeBytes();
  } on http.ClientException {
    // Client bị đóng do người dùng huỷ cũng rơi vào đây — phân biệt bằng token.
    if (cancelToken?.isCancelled ?? false) {
      throw const DownloadCancelledException();
    }
    rethrow;
  } finally {
    client.close();
  }
}

/// Tên tệp gợi ý, **đã làm sạch**: tên do người gửi đặt có thể chứa ký tự mà
/// Windows cấm (`file_picker` ném lỗi) hoặc dấu `/` (làm hỏng `p.join` ở nhánh
/// mobile). Xem [toSafeFileName].
String _resolveFilename(String? filename, Uri uri) {
  if (filename != null && filename.isNotEmpty) return toSafeFileName(filename);
  if (uri.pathSegments.isNotEmpty && uri.pathSegments.last.isNotEmpty) {
    return toSafeFileName(uri.pathSegments.last);
  }
  return 'downloaded_file';
}

/// Chuỗi đã dịch, có bản dự phòng khi không có context (vd gọi từ nền) hoặc
/// context đã rời khỏi cây widget.
String _text(
  BuildContext? context,
  String Function(AppLocalizations?) message,
) {
  if (context == null || !context.mounted) return message(null);
  return message(AppLocalizations.of(context));
}

void _toast(BuildContext? context, String Function(AppLocalizations?) message) {
  if (context == null || !context.mounted) return;
  AppToast.show(context, message(AppLocalizations.of(context)));
}

void _toastWithAction(
  BuildContext? context,
  String Function(AppLocalizations?) message, {
  required String Function(AppLocalizations?) actionLabel,
  required VoidCallback onAction,
}) {
  if (context == null || !context.mounted) return;
  final l10n = AppLocalizations.of(context);
  AppToast.show(
    context,
    message(l10n),
    actionLabel: actionLabel(l10n),
    onAction: onAction,
  );
}
