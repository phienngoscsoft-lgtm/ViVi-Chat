import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Feature 011 — Recent sticker per-user-per-device. Lưu list id sticker đã
/// gửi gần nhất (≤20, FIFO, dedupe). Persist qua `shared_preferences` với
/// key `sticker_recent_<userId>` để chống cross-user leak.
class RecentStickerRepository {
  static const String _prefix = 'sticker_recent_';
  static const int _maxEntries = 20;

  String _key(String userId) => '$_prefix$userId';

  Future<List<String>> load(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(userId));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded.whereType<String>().toList();
    } catch (e) {
      debugPrint('RecentStickerRepository.load failed: $e');
      return const [];
    }
  }

  /// Prepend id mới, dedupe (xoá entry cũ trùng), trim cuối nếu >20, persist.
  Future<List<String>> recordSend(String userId, String stickerId) async {
    if (stickerId.isEmpty) return load(userId);
    final current = await load(userId);
    final next = <String>[stickerId];
    for (final id in current) {
      if (id == stickerId) continue;
      next.add(id);
      if (next.length >= _maxEntries) break;
    }
    await _save(userId, next);
    return next;
  }

  /// Loại entry không có trong `aliveIds` (sticker bị admin xoá). Persist nếu
  /// có thay đổi.
  Future<List<String>> filterAlive(String userId, Set<String> aliveIds) async {
    final current = await load(userId);
    final filtered = current.where(aliveIds.contains).toList();
    if (filtered.length != current.length) {
      await _save(userId, filtered);
    }
    return filtered;
  }

  Future<void> _save(String userId, List<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(userId), jsonEncode(ids));
    } catch (e) {
      debugPrint('RecentStickerRepository.save failed: $e');
    }
  }
}

final recentStickerRepositoryProvider = Provider<RecentStickerRepository>(
  (ref) => RecentStickerRepository(),
);
