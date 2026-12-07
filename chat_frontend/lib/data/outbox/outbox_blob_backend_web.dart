import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'outbox_blob_backend.dart';

String _boxNameFor(String accountId) => 'message_outbox_blobs_$accountId';

/// Web không có hệ thống tệp — giữ bytes trong IndexedDB qua Hive `LazyBox`
/// (chỉ khoá nằm trong RAM, bytes đọc khi cần).
Future<OutboxBlobBackend> openOutboxBlobBackend(
  String accountId, {
  List<int>? encryptionKey,
}) async {
  final box = await Hive.openLazyBox<Uint8List>(
    _boxNameFor(accountId),
    encryptionCipher: encryptionKey == null
        ? null
        : HiveAesCipher(encryptionKey),
  );
  return _HiveOutboxBlobBackend(box);
}

/// Đóng box trước khi xoá: Hive trên web xoá database IndexedDB mà không đóng kết
/// nối đang mở tới nó, nên trình duyệt chặn lệnh xoá mãi và đăng xuất treo theo.
Future<void> deleteOutboxBlobBackend(String accountId) async {
  final name = _boxNameFor(accountId);
  if (Hive.isBoxOpen(name)) await Hive.lazyBox<Uint8List>(name).close();
  await Hive.deleteBoxFromDisk(name);
}

class _HiveOutboxBlobBackend implements OutboxBlobBackend {
  _HiveOutboxBlobBackend(this._box);

  final LazyBox<Uint8List> _box;

  @override
  Future<void> put(String key, Uint8List bytes) => _box.put(key, bytes);

  @override
  Future<Uint8List?> get(String key) => _box.get(key);

  @override
  Future<void> delete(String key) => _box.delete(key);

  @override
  Future<void> close() => _box.close();
}
