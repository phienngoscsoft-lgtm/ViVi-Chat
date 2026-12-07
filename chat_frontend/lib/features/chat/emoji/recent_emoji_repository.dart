import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Emoji dùng gần đây, theo từng user trên từng thiết bị. Lưu qua
/// `shared_preferences` với key `emoji_recent_<userId>` để không rò rỉ giữa các
/// tài khoản đăng nhập cùng máy — cùng cơ chế với recent sticker.
class RecentEmojiRepository {
  static const String _prefix = 'emoji_recent_';

  /// Đủ 3 hàng trên lưới 7 cột của điện thoại — nhiều hơn thì phần "Gần đây"
  /// lấn hết chỗ của các nhóm bên dưới.
  static const int _maxEntries = 21;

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
      debugPrint('RecentEmojiRepository.load failed: $e');
      return const [];
    }
  }

  /// Đưa emoji vừa chọn lên đầu, bỏ bản trùng cũ, cắt bớt phần vượt hạn mức.
  Future<List<String>> recordUse(String userId, String emoji) async {
    if (emoji.isEmpty) return load(userId);
    final current = await load(userId);
    final next = <String>[emoji];
    for (final previous in current) {
      if (previous == emoji) continue;
      if (next.length >= _maxEntries) break;
      next.add(previous);
    }
    await _save(userId, next);
    return next;
  }

  Future<void> _save(String userId, List<String> emojis) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(userId), jsonEncode(emojis));
    } catch (e) {
      debugPrint('RecentEmojiRepository.save failed: $e');
    }
  }
}

final recentEmojiRepositoryProvider = Provider<RecentEmojiRepository>(
  (ref) => RecentEmojiRepository(),
);
