import 'package:flutter/foundation.dart';

import '../../core/utils/diag_log.dart';
import 'outbox_blob_backend.dart';

/// Feature 033 — Giữ bytes của tệp chờ tải lên để tự gửi lại / Gửi lại không
/// phải chọn lại tệp (FR-019).
///
/// Lưu bền qua [OutboxBlobBackend] của nền tảng; không mở được backend hoặc
/// ghi lỗi thì lùi về RAM để vẫn gửi được trong phiên này.
class OutboxBlobStore {
  final OutboxBlobBackend? _backend;

  /// Nơi giữ bytes khi ghi đĩa thất bại (hết hạn mức trình duyệt, đầy bộ nhớ)
  /// và khi chạy test. Mất khi đóng app — lúc đó mục gửi lỗi với "cần chọn lại
  /// tệp".
  final Map<String, Uint8List> _memory = {};

  OutboxBlobStore._(this._backend);

  /// Kho chỉ trong RAM — cho test.
  OutboxBlobStore.inMemory() : _backend = null;

  static Future<OutboxBlobStore> open(
    String accountId, {
    List<int>? encryptionKey,
  }) async {
    try {
      final backend = await openOutboxBlobBackend(
        accountId,
        encryptionKey: encryptionKey,
      );
      return OutboxBlobStore._(backend);
    } catch (e) {
      DiagLog.log('[OUTBOX] mở kho tệp lỗi, dùng RAM: ${e.runtimeType}');
      return OutboxBlobStore._(null);
    }
  }

  /// FR-005 — đăng xuất bỏ bytes tệp chờ gửi của tài khoản đó.
  static Future<void> deleteAccount(String accountId) =>
      deleteOutboxBlobBackend(accountId);

  Future<void> put(String key, Uint8List bytes) async {
    final backend = _backend;
    if (backend == null) {
      _memory[key] = bytes;
      return;
    }
    try {
      await backend.put(key, bytes);
    } catch (e) {
      DiagLog.log(
        '[OUTBOX] ghi tệp xuống đĩa lỗi, giữ trong RAM: ${e.runtimeType}',
      );
      _memory[key] = bytes;
    }
  }

  Future<Uint8List?> get(String key) async {
    final inMemory = _memory[key];
    if (inMemory != null) return inMemory;
    try {
      return await _backend?.get(key);
    } catch (e) {
      DiagLog.log('[OUTBOX] đọc tệp lỗi: ${e.runtimeType}');
      return null;
    }
  }

  Future<void> delete(String key) async {
    _memory.remove(key);
    try {
      await _backend?.delete(key);
    } catch (e) {
      debugPrint('[OUTBOX] xoá tệp lỗi: $e');
    }
  }

  Future<void> close() async {
    _memory.clear();
    await _backend?.close();
  }
}
