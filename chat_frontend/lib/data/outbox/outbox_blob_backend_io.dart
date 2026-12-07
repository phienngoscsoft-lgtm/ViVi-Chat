import 'dart:io';
import 'dart:typed_data';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'outbox_blob_backend.dart';

const _rootDirName = 'message_outbox_blobs';

/// Tên box Hive mà bản trước dùng để giữ bytes trên mọi nền tảng.
String _legacyBoxNameFor(String accountId) => 'message_outbox_blobs_$accountId';

/// Mỗi tệp chờ gửi là một tệp thường trong thư mục hỗ trợ của app.
///
/// Vì sao không dùng Hive mã hoá như web: `HiveAesCipher` là AES viết bằng Dart
/// chạy trên luồng UI — đo trên máy thật, tệp 35MB mất ~4,4s để ghi và ~4,7s để
/// đọc lại, cộng thêm ~9s mỗi lần gửi và làm giật giao diện. Thư mục hỗ trợ đã
/// nằm trong sandbox của app, được mã hoá thiết bị của hệ điều hành bảo vệ, và
/// chính tệp gốc người dùng chọn cũng nằm trên máy không mã hoá.
Future<OutboxBlobBackend> openOutboxBlobBackend(
  String accountId, {
  List<int>? encryptionKey,
}) async {
  final support = await getApplicationSupportDirectory();
  final directory = Directory(_accountPath(support.path, accountId));
  await directory.create(recursive: true);
  await _dropLegacyHiveBox(accountId);
  return FileOutboxBlobBackend(directory);
}

Future<void> deleteOutboxBlobBackend(String accountId) async {
  final support = await getApplicationSupportDirectory();
  final directory = Directory(_accountPath(support.path, accountId));
  if (await directory.exists()) await directory.delete(recursive: true);
  await _dropLegacyHiveBox(accountId);
}

String _accountPath(String supportPath, String accountId) =>
    '$supportPath${Platform.pathSeparator}$_rootDirName'
    '${Platform.pathSeparator}$accountId';

/// Box cũ chỉ còn bytes của tin chờ gửi từ bản trước — mục đó sẽ báo "cần chọn
/// lại tệp" thay vì chiếm đĩa mãi.
Future<void> _dropLegacyHiveBox(String accountId) async {
  final name = _legacyBoxNameFor(accountId);
  if (await Hive.boxExists(name)) await Hive.deleteBoxFromDisk(name);
}

class FileOutboxBlobBackend implements OutboxBlobBackend {
  FileOutboxBlobBackend(this._directory);

  final Directory _directory;

  File _fileFor(String key) =>
      File('${_directory.path}${Platform.pathSeparator}$key');

  @override
  Future<void> put(String key, Uint8List bytes) async {
    // Ghi ra tệp tạm rồi đổi tên: app bị tắt giữa chừng không để lại tệp dở
    // mà lần gửi lại tưởng là tệp đầy đủ.
    final target = _fileFor(key);
    final partial = File('${target.path}.partial');
    await partial.writeAsBytes(bytes, flush: true);
    await partial.rename(target.path);
  }

  @override
  Future<Uint8List?> get(String key) async {
    final file = _fileFor(key);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> delete(String key) async {
    final file = _fileFor(key);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> close() async {}
}
