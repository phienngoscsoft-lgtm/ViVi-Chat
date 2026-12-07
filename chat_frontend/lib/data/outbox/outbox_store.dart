import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../core/utils/diag_log.dart';
import '../../services/local_cache_service.dart';
import 'outbox_blob_store.dart';
import 'outbox_entry.dart';

/// Feature 033 — Nơi lưu bền các mục hàng đợi gửi của MỘT tài khoản.
///
/// Có hai bản: Hive (chạy thật) và RAM (test) — test không mở được Hive.
abstract interface class OutboxStore {
  Future<List<OutboxEntry>> loadAll();
  Future<void> put(OutboxEntry entry);
  Future<void> delete(String clientMessageId);

  /// Số thứ tự kế tiếp, tăng đơn điệu và không lặp lại kể cả sau khi mở lại app.
  Future<int> nextSequence();
  Future<void> close();
}

class InMemoryOutboxStore implements OutboxStore {
  final Map<String, OutboxEntry> _entries = {};
  int _lastSequence = 0;

  @override
  Future<List<OutboxEntry>> loadAll() async => _entries.values.toList();

  @override
  Future<void> put(OutboxEntry entry) async =>
      _entries[entry.clientMessageId] = entry;

  @override
  Future<void> delete(String clientMessageId) async =>
      _entries.remove(clientMessageId);

  @override
  Future<int> nextSequence() async => ++_lastSequence;

  @override
  Future<void> close() async {}
}

class HiveOutboxStore implements OutboxStore {
  /// Khoá đặc biệt giữ bộ đếm sequence — mọi khoá khác là clientMessageId.
  static const _sequenceKey = '__last_sequence__';

  final Box<String> _box;

  HiveOutboxStore._(this._box);

  static String boxNameFor(String accountId) => 'message_outbox_$accountId';

  static Future<HiveOutboxStore> open(
    String accountId, {
    List<int>? encryptionKey,
  }) async {
    final box = await Hive.openBox<String>(
      boxNameFor(accountId),
      encryptionCipher: encryptionKey == null
          ? null
          : HiveAesCipher(encryptionKey),
    );
    return HiveOutboxStore._(box);
  }

  /// Xoá hàng đợi của tài khoản khỏi đĩa — đóng box trước nếu đang mở.
  ///
  /// Box mở suốt phiên đăng nhập. Trên web, Hive xoá database IndexedDB mà KHÔNG
  /// đóng kết nối đang mở tới chính nó; trình duyệt chặn lệnh xoá cho tới khi kết
  /// nối đó đóng — tức là không bao giờ — nên đăng xuất treo và phiên không bị xoá.
  static Future<void> deleteFromDisk(String accountId) async {
    final name = boxNameFor(accountId);
    if (Hive.isBoxOpen(name)) await Hive.box<String>(name).close();
    await Hive.deleteBoxFromDisk(name);
  }

  @override
  Future<List<OutboxEntry>> loadAll() async {
    final entries = <OutboxEntry>[];
    for (final key in _box.keys) {
      if (key == _sequenceKey) continue;
      final raw = _box.get(key);
      if (raw == null) continue;
      try {
        entries.add(
          OutboxEntry.fromJson(jsonDecode(raw) as Map<String, dynamic>),
        );
      } catch (e) {
        // Một mục hỏng không được chặn cả hàng đợi.
        DiagLog.log('[OUTBOX] bỏ mục không đọc được: ${e.runtimeType}');
        await _box.delete(key);
      }
    }
    return entries;
  }

  @override
  Future<void> put(OutboxEntry entry) =>
      _box.put(entry.clientMessageId, jsonEncode(entry.toJson()));

  @override
  Future<void> delete(String clientMessageId) => _box.delete(clientMessageId);

  @override
  Future<int> nextSequence() async {
    final next = (int.tryParse(_box.get(_sequenceKey) ?? '') ?? 0) + 1;
    await _box.put(_sequenceKey, '$next');
    return next;
  }

  @override
  Future<void> close() => _box.close();
}

/// Cặp kho (mục + tệp) của một tài khoản.
class OutboxAccountStores {
  final String accountId;
  final OutboxStore entries;
  final OutboxBlobStore blobs;

  const OutboxAccountStores({
    required this.accountId,
    required this.entries,
    required this.blobs,
  });

  Future<void> close() async {
    await entries.close();
    await blobs.close();
  }
}

/// Mở / xoá kho hàng đợi theo tài khoản.
///
/// Tách box khỏi `local_cache_box` vì cache đó bị xoá sạch khi phát hiện đổi
/// người dùng và dựng lại được từ server; tin chờ gửi thì chỉ tồn tại ở máy này.
class OutboxStorage {
  final LocalCacheService _cache;

  OutboxStorage(this._cache);

  Future<OutboxAccountStores> openForAccount(String accountId) async {
    if (_cache.usesMemoryFallback) {
      return OutboxAccountStores(
        accountId: accountId,
        entries: InMemoryOutboxStore(),
        blobs: OutboxBlobStore.inMemory(),
      );
    }
    final key = await _cache.hiveEncryptionKey();
    OutboxStore entries;
    try {
      entries = await HiveOutboxStore.open(accountId, encryptionKey: key);
    } catch (e) {
      // Box hỏng / khoá đổi: vẫn cho gửi trong phiên này thay vì chặn gửi tin.
      DiagLog.log('[OUTBOX] mở hàng đợi lỗi, dùng RAM: ${e.runtimeType}');
      entries = InMemoryOutboxStore();
    }
    final blobs = await OutboxBlobStore.open(accountId, encryptionKey: key);
    return OutboxAccountStores(
      accountId: accountId,
      entries: entries,
      blobs: blobs,
    );
  }

  /// FR-005 — đăng xuất bỏ hàng đợi của tài khoản đó.
  Future<void> deleteAccount(String accountId) async {
    if (_cache.usesMemoryFallback) return;
    for (final deleteStore in [
      () => HiveOutboxStore.deleteFromDisk(accountId),
      () => OutboxBlobStore.deleteAccount(accountId),
    ]) {
      try {
        await deleteStore();
      } catch (e) {
        DiagLog.log(
          '[OUTBOX] xoá hàng đợi khi đăng xuất lỗi: ${e.runtimeType}',
        );
      }
    }
  }
}

final outboxStorageProvider = Provider<OutboxStorage>(
  (ref) => OutboxStorage(ref.watch(localCacheServiceProvider)),
);
