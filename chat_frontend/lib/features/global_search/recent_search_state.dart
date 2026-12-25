import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/avatar.dart';
import '../../services/account_scoped_prefs.dart';
import '../../services/auth_storage.dart';

/// Số người/nhóm tối đa giữ lại; mục cũ nhất bị đẩy ra trước.
const int kRecentSearchMaxEntries = 10;

/// Một người hoặc nhóm đã mở từ ô tìm kiếm.
@immutable
class RecentSearch {
  const RecentSearch({required this.chatKey, required this.name, this.avatar});

  factory RecentSearch.fromJson(Map<String, dynamic> json) => RecentSearch(
    chatKey: json['chatKey'] as String,
    name: json['name'] as String,
    avatar: Avatar.fromJsonOrNull(json['avatar']),
  );

  /// Khoá mở đoạn chat (`/chat/:chatKey`): id người với chat 1-1, id nhóm với
  /// chat nhóm.
  final String chatKey;

  /// Tên và ảnh lúc mở — chỉ dùng khi danh sách hội thoại không có mục này.
  final String name;
  final Avatar? avatar;

  Map<String, dynamic> toJson() => {
    'chatKey': chatKey,
    'name': name,
    if (avatar != null) 'avatar': avatar!.toJson(),
  };
}

/// "Tìm gần đây" của tài khoản đang đăng nhập, mới nhất đứng đầu. Chỉ lưu trên
/// máy này, tách theo tài khoản để người dùng chung máy không thấy của nhau.
class RecentSearchesNotifier extends AsyncNotifier<List<RecentSearch>> {
  static const String _storageKey = 'global_search_recent_v1';

  @override
  Future<List<RecentSearch>> build() async {
    final accountId = ref.watch(currentAccountIdProvider);
    if (accountId == null) return const [];
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(
        AccountScopedPrefs.keyFor(_storageKey, accountId),
      );
      return [
        for (final entry in stored ?? const <String>[])
          RecentSearch.fromJson(jsonDecode(entry) as Map<String, dynamic>),
      ];
    } catch (e) {
      debugPrint('RecentSearchesNotifier.read failed: $e');
      return const [];
    }
  }

  /// Đưa [opened] lên đầu; mục đã có thì dời lên thay vì lặp lại.
  Future<void> remember(RecentSearch opened) => _update(
    (recents) => [
      opened,
      ..._without(recents, opened.chatKey),
    ].take(kRecentSearchMaxEntries).toList(),
  );

  Future<void> forget(String chatKey) =>
      _update((recents) => _without(recents, chatKey).toList());

  Iterable<RecentSearch> _without(List<RecentSearch> recents, String chatKey) =>
      recents.where((entry) => entry.chatKey != chatKey);

  Future<void> _update(
    List<RecentSearch> Function(List<RecentSearch> recents) change,
  ) async {
    final accountId = ref.read(currentAccountIdProvider);
    if (accountId == null) return;
    final recents = await future;
    // Đổi tài khoản trong lúc chờ: danh sách vừa đọc không còn thuộc về
    // [accountId], ghi tiếp là trộn dữ liệu của hai người.
    if (accountId != ref.read(currentAccountIdProvider)) return;

    final next = change(recents);
    state = AsyncData(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        AccountScopedPrefs.keyFor(_storageKey, accountId),
        [for (final entry in next) jsonEncode(entry.toJson())],
      );
    } catch (e) {
      debugPrint('RecentSearchesNotifier.write failed: $e');
    }
  }
}

final recentSearchesProvider =
    AsyncNotifierProvider<RecentSearchesNotifier, List<RecentSearch>>(
      RecentSearchesNotifier.new,
    );
