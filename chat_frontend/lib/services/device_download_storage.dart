// Chỉ dùng trên mobile (Android / iOS) — được import từ `file_downloader_io.dart`,
// không bao giờ lọt vào bản web.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// Tên thư mục Tải xuống dùng chung của Android (`Environment.DIRECTORY_DOWNLOADS`).
const String _androidDownloadFolderName = 'Download';

/// Gốc bộ nhớ dùng chung khi không suy ra được từ path_provider.
const String _androidDefaultStorageRoot = '/storage/emulated/0';

/// Số bản đánh số tối đa ("tên (1)", "tên (2)"…) trước khi bỏ cuộc.
const int _maxNumberedCopies = 100;

/// Lưu [bytes] vào chỗ người dùng tự tìm lại được trên điện thoại:
/// - Android: thư mục **Tải xuống** dùng chung (trình quản lý tệp nào cũng thấy).
/// - iOS: thư mục Documents của app, hiện trong app **Tệp** › Trên iPhone
///   (nhờ `UIFileSharingEnabled` trong Info.plist) — iOS không có thư mục
///   Tải xuống chung cho mọi app.
///
/// Trùng tên thì lưu thành "tên (1).đuôi", không ghi đè tệp sẵn có.
Future<File> saveToDeviceDownloads(Uint8List bytes, String fileName) async {
  final directory = await _deviceDownloadsDirectory();
  Future<File> save() async {
    await directory.create(recursive: true);
    return saveBytesWithFreeName(directory, fileName, bytes);
  }

  try {
    return await save();
  } on FileSystemException {
    // Android 10 trở xuống cần quyền bộ nhớ mới ghi được vào Tải xuống. Chỉ
    // hỏi sau khi ghi thử thất bại, để Android 11+ (không cần quyền) không bị
    // bật hộp thoại xin quyền thừa.
    if (!Platform.isAndroid) rethrow;
    final status = await Permission.storage.request();
    if (!status.isGranted) rethrow;
    return save();
  }
}

/// Ghi [bytes] vào [directory] dưới tên [fileName], hoặc tên đánh số kế tiếp
/// còn trống.
@visibleForTesting
Future<File> saveBytesWithFreeName(
  Directory directory,
  String fileName,
  Uint8List bytes,
) async {
  FileSystemException? lastError;
  for (var copyNumber = 0; copyNumber < _maxNumberedCopies; copyNumber++) {
    final candidate = File(
      p.join(directory.path, numberedFileName(fileName, copyNumber)),
    );
    if (candidate.existsSync()) continue;
    try {
      // `exclusive`: Android 11+ giấu tệp của app khác (hoặc của chính app
      // trước khi cài lại) nên `existsSync` báo trống mà tên vẫn bị chiếm —
      // tạo hỏng thì thử tên kế tiếp thay vì ghi đè.
      await candidate.create(exclusive: true);
    } on FileSystemException catch (error) {
      lastError = error;
      continue;
    }
    await _writeOrDiscard(candidate, bytes);
    return candidate;
  }
  throw lastError ??
      FileSystemException('Không còn tên trống để lưu tệp', directory.path);
}

/// "báo cáo.pdf" → "báo cáo (2).pdf" với [copyNumber] = 2; 0 giữ nguyên tên.
@visibleForTesting
String numberedFileName(String fileName, int copyNumber) {
  if (copyNumber == 0) return fileName;
  final extension = p.extension(fileName);
  final baseName = p.basenameWithoutExtension(fileName);
  return '$baseName ($copyNumber)$extension';
}

/// Ghi hỏng giữa chừng (đầy bộ nhớ…) thì xoá tệp dở dang — để lại tệp rỗng
/// mang đúng tên khiến người dùng tưởng đã tải xong.
Future<void> _writeOrDiscard(File file, Uint8List bytes) async {
  try {
    await file.writeAsBytes(bytes, flush: true);
  } catch (_) {
    try {
      await file.delete();
    } catch (_) {
      // Không xoá được thì thôi — lỗi ghi gốc mới là lỗi cần báo.
    }
    rethrow;
  }
}

Future<Directory> _deviceDownloadsDirectory() async {
  if (Platform.isIOS) return getApplicationDocumentsDirectory();
  return Directory(
    p.join(await _androidSharedStorageRoot(), _androidDownloadFolderName),
  );
}

/// `/storage/emulated/<user>` — suy từ thư mục riêng của app
/// (`…/Android/data/<package>/files`) thay vì cố định user 0, để hồ sơ công
/// việc / người dùng phụ vẫn lưu đúng chỗ của họ.
Future<String> _androidSharedStorageRoot() async {
  final appExternalDirectory = await getExternalStorageDirectory();
  if (appExternalDirectory == null) return _androidDefaultStorageRoot;
  final path = appExternalDirectory.path;
  final androidFolderIndex = path.indexOf('/Android/');
  if (androidFolderIndex <= 0) return _androidDefaultStorageRoot;
  return path.substring(0, androidFolderIndex);
}
