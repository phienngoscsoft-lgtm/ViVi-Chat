import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import '../services/local_cache_service.dart';
import 'models/conversation_info.dart';
import 'models/conversation_summary.dart';

final conversationRepositoryProvider = Provider<ConversationRepository>((ref) {
  return ConversationRepository(
    ref.watch(apiClientProvider),
    ref.watch(localCacheServiceProvider),
  );
});

/// Danh sách hội thoại + preference per-user (pin/mute/tag), trạng thái đọc,
/// panel info, và đồng bộ với server (offline-first qua cache Hive).
class ConversationRepository {
  final ApiClient _api;
  final LocalCacheService _localDb;
  ConversationRepository(this._api, this._localDb);

  DateTime? _lastConversationsSync;
  bool _isSyncingConversations = false;

  Future<List<ConversationSummary>> getCachedConversations() =>
      _localDb.getConversations();

  List<ConversationSummary> getCachedConversationsSync() =>
      _localDb.getConversationsSync();

  Future<void> saveConversations(List<ConversationSummary> items) =>
      _localDb.saveConversations(items);

  Future<Map<String, int>> getUnreadSync() async {
    final t = DateTime.now().millisecondsSinceEpoch;
    final res =
        await _api.get('/api/conversations/unread-sync?_t=$t')
            as Map<String, dynamic>;
    return res.map((key, value) => MapEntry(key, (value as num).toInt()));
  }

  Future<List<ConversationSummary>> listConversations() async {
    final cached = await getCachedConversations();
    return cached;
  }

  Future<List<ConversationSummary>> syncConversationsDirect() async {
    final t = DateTime.now().millisecondsSinceEpoch;
    final res =
        await _api.get('/api/conversations?_t=$t') as Map<String, dynamic>;
    final items = (res['items'] as List)
        .cast<Map<String, dynamic>>()
        .map(ConversationSummary.fromJson)
        .toList();
    await _localDb.saveConversations(items);
    _lastConversationsSync = DateTime.now();
    return items;
  }

  Future<void> syncConversations({void Function()? onSyncDone}) async {
    final now = DateTime.now();
    if (_lastConversationsSync != null &&
        now.difference(_lastConversationsSync!) < const Duration(seconds: 10)) {
      return;
    }
    if (_isSyncingConversations) return;
    _isSyncingConversations = true;
    try {
      final cachedBefore = await getCachedConversations();
      final fresh = await syncConversationsDirect();

      bool hasChanged = cachedBefore.length != fresh.length;
      if (!hasChanged) {
        for (int i = 0; i < fresh.length; i++) {
          if (fresh[i].conversationId != cachedBefore[i].conversationId ||
              fresh[i].lastMessage.id != cachedBefore[i].lastMessage.id ||
              // Thu hồi giữ nguyên id tin cuối, chỉ đổi nội dung → thiếu phép so
              // sánh này thì tile vẫn hiện text cũ khi app bỏ lỡ event realtime
              // (offline / chạy nền) và tin đó đã được đọc từ trước.
              fresh[i].lastMessage.recalled !=
                  cachedBefore[i].lastMessage.recalled ||
              fresh[i].unreadCount != cachedBefore[i].unreadCount ||
              fresh[i].isPinned != cachedBefore[i].isPinned ||
              fresh[i].assignedTagId != cachedBefore[i].assignedTagId ||
              fresh[i].isMovedToKhac != cachedBefore[i].isMovedToKhac) {
            hasChanged = true;
            break;
          }
        }
      }

      if (hasChanged && onSyncDone != null) {
        onSyncDone();
      }
    } catch (_) {
      // Bỏ qua lỗi kết nối ngầm khi offline
    } finally {
      _isSyncingConversations = false;
    }
  }

  // ─── Feature 013 — Conversation Info Panel ─────────────────────────────

  /// Header + counters cho panel info.
  Future<ConversationInfo> getConversationInfo(String conversationId) async {
    final t = DateTime.now().millisecondsSinceEpoch;
    final res =
        await _api.get('/api/conversations/$conversationId/info?_t=$t')
            as Map<String, dynamic>;
    final info = ConversationInfo.fromJson(res);
    await _localDb.saveConversationInfo(conversationId, info);
    return info;
  }

  /// Tương tự `getConversationInfo` nhưng nhận peerId — dùng cho mobile route
  /// `/chat/:peerId/info` khi chưa có conversationId. Backend tự resolve DM 1-1
  /// (tạo hội thoại nếu chưa có — cùng pattern getOrCreateDmConversation).
  Future<ConversationInfo> getConversationInfoByPeer(String peerId) async {
    final t = DateTime.now().millisecondsSinceEpoch;
    final res =
        await _api.get('/api/chat/dm/$peerId/info?_t=$t')
            as Map<String, dynamic>;
    final info = ConversationInfo.fromJson(res);
    await _localDb.saveConversationInfo(info.conversationId, info);
    return info;
  }

  // --- Cache Getters (Offline-First) ---
  Future<ConversationInfo?> getCachedConversationInfo(String conversationId) =>
      _localDb.getConversationInfo(conversationId);

  Future<ConversationInfo?> getCachedConversationInfoByPeer(String peerId) =>
      _localDb.getConversationInfoByPeer(peerId);

  /// Ghim / bỏ ghim conversation (per-user). Pin = true → server set
  /// pinned_at=now(); false → set NULL. Caller nên invalidate conversationsProvider
  /// để list re-sort.
  Future<void> pinConversation(String conversationId, bool pinned) async {
    await _api.put(
      '/api/conversations/$conversationId/pin',
      body: {'pinned': pinned},
    );
  }

  /// Feature 028 — gán thẻ phân loại cho conversation (per-user).
  /// tagId = null → bỏ phân loại. Thẻ phải thuộc về chính người gọi.
  Future<void> tagConversation(String conversationId, String? tagId) async {
    await _api.put(
      '/api/conversations/$conversationId/tag',
      body: {'tagId': tagId},
    );
  }

  /// Chuyển hội thoại sang mục "Khác" / "Ưu tiên" (per-user).
  Future<void> moveConversationToKhac(
    String conversationId,
    bool movedToKhac,
  ) async {
    await _api.put(
      '/api/conversations/$conversationId/move-to-khac',
      body: {'movedToKhac': movedToKhac},
    );
  }

  Future<void> markConversationAsRead(
    String conversationId, {
    String? messageId,
  }) async {
    if (conversationId.isEmpty) return;
    final path = messageId == null
        ? '/api/conversations/$conversationId/read'
        : '/api/conversations/$conversationId/read?messageId=$messageId';
    await _api.post(path);
  }

  Future<void> markAllConversationsAsRead() async {
    await _api.post('/api/conversations/read-all');
  }

  /// Đánh dấu hội thoại là CHƯA đọc (server lùi mốc đọc về trước tin đến mới
  /// nhất → hội thoại hiện lại đúng 1 tin chưa đọc, giữ được sau reload).
  Future<void> markConversationAsUnread(String conversationId) async {
    if (conversationId.isEmpty) return;
    await _api.post('/api/conversations/$conversationId/unread');
  }

  /// Xóa lịch sử trò chuyện CHỈ Ở PHÍA user hiện tại (tham chiếu Zalo). Server
  /// đặt mốc history_cleared_at; đối phương không bị ảnh hưởng. Xóa luôn cache
  /// tin nhắn cục bộ để offline-first không serve lại tin cũ.
  ///
  /// [conversationId]: id hội thoại phía server. [chatCacheId]: khóa cache tin
  /// nhắn (peerId cho DM, conversationId cho room).
  Future<void> clearConversationHistory({
    required String conversationId,
    required String chatCacheId,
  }) async {
    await _api.post('/api/conversations/$conversationId/clear-history');
    await _localDb.saveMessages(chatCacheId, const []);
  }

  /// Xóa hội thoại khỏi danh sách CHỈ Ở PHÍA user hiện tại (tham chiếu Zalo).
  /// Server dùng chung mốc history_cleared_at nên hội thoại biến mất khỏi danh
  /// sách trên mọi thiết bị và tự quay lại khi có tin nhắn mới. Người dùng vẫn
  /// là thành viên — không rời nhóm, đối phương không bị ảnh hưởng.
  ///
  /// [conversationId]: id hội thoại phía server. [chatCacheId]: khóa cache tin
  /// nhắn (peerId cho DM, conversationId cho room).
  Future<void> deleteConversation({
    required String conversationId,
    required String chatCacheId,
  }) async {
    await _api.delete('/api/conversations/$conversationId');
    await _localDb.saveMessages(chatCacheId, const []);
  }

  /// Xóa cache tin nhắn cục bộ cho 1 hội thoại (dùng khi nhận event
  /// history_cleared từ thiết bị khác). Không gọi API.
  Future<void> clearCachedMessages(String chatCacheId) =>
      _localDb.saveMessages(chatCacheId, const []);

  /// Tắt thông báo conversation (per-user).
  /// [durationMinutes]: null = unmute; -1 = vĩnh viễn; >0 = số phút.
  Future<void> muteConversation(
    String conversationId,
    int? durationMinutes,
  ) async {
    await _api.put(
      '/api/conversations/$conversationId/mute',
      body: {'durationMinutes': durationMinutes},
    );
    // Cập nhật luôn cache ConversationInfo. Panel info đọc offline-first: nếu
    // không sync cache, khi invalidate provider nó serve lại giá trị mute cũ →
    // icon chuông gạch chéo không biến mất dù backend đã unmute đúng.
    final cachedInfo = await _localDb.getConversationInfo(conversationId);
    if (cachedInfo != null) {
      await _localDb.saveConversationInfo(
        conversationId,
        cachedInfo.copyWith(
          mutedUntil: mutedUntilFromDuration(durationMinutes),
          clearMutedUntil: durationMinutes == null,
        ),
      );
    }
  }

  /// Đổi tên gợi nhớ của một user trong cuộc trò chuyện (per-user).
  Future<void> updateNickname(
    String conversationId,
    String targetUserId,
    String? nickname,
  ) async {
    await _api.put(
      '/api/conversations/$conversationId/nickname',
      body: {'targetUserId': targetUserId, 'nickname': nickname},
    );
  }
}

/// Quy đổi `durationMinutes` (null = unmute, -1 = vĩnh viễn, >0 = số phút)
/// thành mốc `mutedUntil`. Trả null khi unmute — nơi gọi phải kèm cờ
/// `clearMutedUntil` khi copyWith để phân biệt với "giữ nguyên".
DateTime? mutedUntilFromDuration(int? durationMinutes) {
  if (durationMinutes == null) return null;
  if (durationMinutes == -1) {
    return DateTime.now().add(const Duration(days: 365 * 100));
  }
  return DateTime.now().add(Duration(minutes: durationMinutes));
}
