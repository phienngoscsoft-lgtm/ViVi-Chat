import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/user_tag.dart';
import '../../../data/tag_repository.dart';
import '../../../services/auth_storage.dart';
import 'conversations_notifier.dart';

/// Feature 028 — nguồn sự thật duy nhất cho danh sách thẻ phân loại.
///
/// Trước đây 5 chỗ trong app tự hard-code cùng một mảng 6 tên thẻ; giờ mọi nơi
/// đều đọc từ provider này để thêm/sửa/xoá thẻ hiện ngay ở tất cả màn.
final tagsProvider = AsyncNotifierProvider<TagsNotifier, List<UserTag>>(() {
  return TagsNotifier();
});

/// Tra nhanh thẻ theo id — dùng ở chỗ chỉ có `assignedTagId` của hội thoại.
final tagsByIdProvider = Provider<Map<String, UserTag>>((ref) {
  final tags = ref.watch(tagsProvider).valueOrNull ?? const <UserTag>[];
  return {for (final tag in tags) tag.id: tag};
});

class TagsNotifier extends AsyncNotifier<List<UserTag>> {
  @override
  FutureOr<List<UserTag>> build() {
    // Thẻ thuộc về từng người dùng (bảng `user_tags`) nên phải theo chủ phiên;
    // provider này không autoDispose, thiếu neo thì tài khoản sau thừa hưởng
    // nguyên bộ thẻ của tài khoản trước.
    if (ref.watch(currentAccountIdProvider) == null) {
      return const <UserTag>[];
    }
    return ref.watch(tagRepositoryProvider).list();
  }

  Future<UserTag> createTag({
    required String name,
    required String colorHex,
    List<String> conversationIds = const [],
  }) async {
    final created = await ref
        .read(tagRepositoryProvider)
        .create(
          name: name,
          colorHex: colorHex,
          conversationIds: conversationIds,
        );
    state = AsyncValue.data([...state.valueOrNull ?? const [], created]);
    if (conversationIds.isNotEmpty) {
      ref
          .read(conversationsProvider.notifier)
          .applyTagConversationsInMemory(created.id, conversationIds);
    }
    return created;
  }

  Future<UserTag> updateTag({
    required String tagId,
    required String name,
    required String colorHex,
  }) async {
    final updated = await ref
        .read(tagRepositoryProvider)
        .update(tagId: tagId, name: name, colorHex: colorHex);
    state = AsyncValue.data([
      for (final tag in state.valueOrNull ?? const <UserTag>[])
        if (tag.id == tagId) updated else tag,
    ]);
    return updated;
  }

  /// Xoá thẻ; trả về số hội thoại vừa bị gỡ phân loại để màn hình báo lại.
  Future<int> deleteTag(String tagId) async {
    final unassigned = await ref.read(tagRepositoryProvider).delete(tagId);
    state = AsyncValue.data([
      for (final tag in state.valueOrNull ?? const <UserTag>[])
        if (tag.id != tagId) tag,
    ]);
    ref.read(conversationsProvider.notifier).clearAssignedTagInMemory(tagId);
    return unassigned;
  }

  /// Áp thứ tự mới (kéo thả). Danh sách phải đủ toàn bộ thẻ — backend từ chối
  /// danh sách thiếu, nên UI luôn gửi trọn danh sách sau khi sắp lại.
  Future<void> reorder(List<String> tagIds) async {
    final reordered = await ref.read(tagRepositoryProvider).reorder(tagIds);
    state = AsyncValue.data(reordered);
  }

  /// Đặt lại trọn bộ hội thoại mang thẻ này (khối "Hội thoại đã gán").
  Future<void> setConversations(
    String tagId,
    List<String> conversationIds,
  ) async {
    await ref
        .read(tagRepositoryProvider)
        .setConversations(tagId, conversationIds);
    ref
        .read(conversationsProvider.notifier)
        .applyTagConversationsInMemory(tagId, conversationIds);
  }
}
