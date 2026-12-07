import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_scoped_prefs.dart';
import 'auth_storage.dart';
import 'file_downloader.dart';

/// Nhớ tệp đính kèm nào đã được lưu về máy này và lưu ở đâu — nguồn dữ liệu
/// cho nút "Hiển thị trong thư mục" trên bubble tệp.
///
/// Chỉ có ý nghĩa trên desktop: mobile lưu thẳng vào Tải xuống nhưng không có
/// lệnh mở thư mục chứa tệp, còn web thì trình duyệt không cho trang biết
/// đường dẫn tuyệt đối. Trên hai nền tảng đó [DownloadedFilesRegistry] luôn rỗng.
///
/// Khoá là `Attachment.id` chứ không phải id tin nhắn: cùng một tệp được
/// chuyển tiếp qua nhiều hội thoại vẫn là một tệp trên đĩa.
class DownloadedFilesRegistry extends StateNotifier<Map<String, String>> {
  DownloadedFilesRegistry(this._accountId) : super(const {}) {
    unawaited(_restoreExistingFiles());
  }

  /// `null` khi chưa đăng nhập — không đọc, không ghi.
  final String? _accountId;

  /// Khoá dùng chung của bản cũ — nay là điểm xuất phát để
  /// [AccountScopedPrefs] di trú sang khoá có id người dùng.
  static const String _storageKey = 'downloaded_attachment_paths_v1';

  Future<String?> _scopedKey() async {
    final accountId = _accountId;
    if (accountId == null) return null;
    final prefs = await SharedPreferences.getInstance();
    return AccountScopedPrefs.resolveKey(prefs, _storageKey, accountId);
  }

  String? pathOf(String? attachmentId) =>
      attachmentId == null ? null : state[attachmentId];

  /// Nạp lại bản ghi cũ, **bỏ qua tệp người dùng đã xoá hoặc chuyển đi nơi
  /// khác** — nút mở thư mục dẫn tới một tệp không còn tồn tại thì tệ hơn là
  /// không có nút.
  Future<void> _restoreExistingFiles() async {
    final saved = await _read();
    final stillOnDisk = <String, String>{
      for (final entry in saved.entries)
        if (localFileExists(entry.value)) entry.key: entry.value,
    };
    state = stillOnDisk;
    if (stillOnDisk.length != saved.length) await _write(stillOnDisk);
  }

  Future<void> remember({
    required String attachmentId,
    required String path,
  }) async {
    final next = {...state, attachmentId: path};
    state = next;
    await _write(next);
  }

  Future<void> forget(String attachmentId) async {
    if (!state.containsKey(attachmentId)) return;
    final next = {...state}..remove(attachmentId);
    state = next;
    await _write(next);
  }

  Future<Map<String, String>> _read() async {
    try {
      final key = await _scopedKey();
      if (key == null) return const {};
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } catch (e) {
      debugPrint('DownloadedFilesRegistry.read failed: $e');
      return const {};
    }
  }

  Future<void> _write(Map<String, String> paths) async {
    try {
      final key = await _scopedKey();
      if (key == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(paths));
    } catch (e) {
      debugPrint('DownloadedFilesRegistry.write failed: $e');
    }
  }
}

final downloadedFilesRegistryProvider =
    StateNotifierProvider<DownloadedFilesRegistry, Map<String, String>>(
      (ref) => DownloadedFilesRegistry(ref.watch(currentAccountIdProvider)),
    );
