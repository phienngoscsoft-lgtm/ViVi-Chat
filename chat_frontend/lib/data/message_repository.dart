import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import '../services/local_cache_service.dart';
import 'models/forward_request.dart';
import 'models/message.dart';
import 'models/pin.dart';
import 'models/search_hit.dart';

export 'models/pin.dart'
    show PinState, PinnedMessage, PinEventEntry, PinEventAction;
export 'models/search_hit.dart' show SearchHit, SearchPage;

final messageRepositoryProvider = Provider<MessageRepository>((ref) {
  return MessageRepository(
    ref.watch(apiClientProvider),
    ref.watch(localCacheServiceProvider),
  );
});

/// Tin nhắn DM + các thao tác mức message (reaction, pin, recall, ẩn, forward,
/// search) và cache tin nhắn cục bộ (offline-first).
class MessageRepository {
  final ApiClient _api;
  final LocalCacheService _localDb;
  MessageRepository(this._api, this._localDb);

  Future<List<ChatMessage>> getCachedMessages(String chatId) =>
      _localDb.getMessages(chatId);

  List<ChatMessage> getCachedMessagesSync(String chatId) =>
      _localDb.getMessagesSync(chatId);

  /// Tin nhắn [messageId] đã có trong cache cục bộ của [chatId] chưa. Dùng để
  /// nhận biết tin bị Centrifugo replay khi recovery (tin cũ đã nhận trước đó)
  /// và không xử lý lại như tin mới.
  bool isMessageCached(String chatId, String messageId) =>
      _localDb.containsMessageSync(chatId, messageId);

  Future<void> cacheMessage(String chatId, ChatMessage message) =>
      _localDb.addMessage(chatId, message);

  Future<void> cacheMessageRecall(
    String chatId,
    String messageId,
    int recalledAt,
  ) async {
    final current = await _localDb.getMessages(chatId);
    final updated = current.map((m) {
      if (m.id == messageId) {
        return m.copyWith(text: '', isRecalled: true, reactions: const []);
      }
      if (m.replyTo != null && m.replyTo!.messageId == messageId) {
        return m.copyWith(
          replyTo: m.replyTo!.copyWith(isRecalled: true, snippet: null),
        );
      }
      return m;
    }).toList();
    await _localDb.saveMessages(chatId, updated);
  }

  Future<void> cacheMessageReaction(
    String chatId,
    String messageId,
    String userId,
    String? emoji,
  ) async {
    final current = await _localDb.getMessages(chatId);
    final updated = current.map((m) {
      if (m.id == messageId) {
        final nextReactions = List<MessageReaction>.from(m.reactions);
        nextReactions.removeWhere((r) => r.userId == userId);
        if (emoji != null && emoji.isNotEmpty) {
          nextReactions.add(
            MessageReaction(
              userId: userId,
              emoji: emoji,
              ts: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        }
        return m.copyWith(reactions: nextReactions);
      }
      return m;
    }).toList();
    await _localDb.saveMessages(chatId, updated);
  }

  Future<void> replaceTempMessage(
    String chatId,
    String tempId,
    ChatMessage realMsg,
  ) => _localDb.replaceTempMessageInCache(chatId, tempId, realMsg);

  Future<void> updateMessageStatus(
    String chatId,
    String messageId,
    MessageStatus status,
  ) => _localDb.updateMessageStatus(chatId, messageId, status);

  Future<ChatMessage> sendDm(
    String peerId,
    String text, {
    String? clientId,
    String? replyToMessageId,
    Attachment? attachment,
    String? stickerId,
    ContactRef? contact,
    LocationRef? location,
    MessageTextFormat? format,
  }) async {
    final res =
        await _api.post(
              '/api/chat/dm/$peerId/messages',
              body: {
                'text': text,
                'clientMessageId': clientId,
                'replyToMessageId': replyToMessageId,
                // Feature 016 — server chỉ nhận attachmentId (metadata lấy từ DB).
                'attachment': ?attachment?.toSendRef(),
                'stickerId': ?stickerId,
                'contact': ?contact?.toJson(),
                'location': ?location?.toJson(),
                // Feature 040 — định dạng chữ (kể cả chú thích tệp).
                'format': ?format?.toJson(),
              },
            )
            as Map<String, dynamic>;
    final msg = ChatMessage.fromJson(res);
    await _localDb.addMessage(peerId, msg);
    return msg;
  }

  /// Lấy lịch sử DM với peer, sắp xếp cũ → mới để render trực tiếp lên UI.
  ///
  /// [until] — "nhảy tới tin": server trả liền mạch từ tin mốc tới tin mới nhất
  /// trong MỘT request (thay cho việc lặp phân trang lùi hàng chục lượt khi mở
  /// một tin đã đánh dấu hoặc kết quả tìm kiếm). Tin mốc không còn → 404.
  Future<DmHistoryPage> historyDm(
    String peerId, {
    int? limit,
    String? before,
    String? until,
  }) async {
    try {
      final qs = <String, String>{};
      if (limit != null) qs['limit'] = '$limit';
      if (before != null) qs['before'] = before;
      if (until != null) qs['until'] = until;
      final path = qs.isEmpty
          ? '/api/chat/dm/$peerId/messages'
          : '/api/chat/dm/$peerId/messages?${encodeQuery(qs)}';
      final res = await _api.get(path) as Map<String, dynamic>;
      final items = (res['items'] as List)
          .cast<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList()
          .reversed
          .toList();
      final pinEvents = (res['pinEvents'] as List? ?? const [])
          .cast<Map<String, dynamic>>()
          .map(PinEventEntry.fromJson)
          .toList(growable: false);

      // Cache offline chỉ giữ trang đầu (tin mới nhất). Cửa sổ `until` có thể
      // dài hàng trăm tin nên không dùng nó ghi đè cache.
      if (before == null && until == null) {
        await _localDb.saveMessages(peerId, items);
      }

      return DmHistoryPage(
        items: items,
        pinEvents: pinEvents,
        nextBefore: res['nextBefore'] as String?,
        hasMore: res['hasMore'] as bool? ?? false,
      );
    } catch (e) {
      if (before == null && until == null) {
        final cached = await getCachedMessages(peerId);
        if (cached.isNotEmpty) {
          return DmHistoryPage(
            items: cached,
            pinEvents: const [],
            nextBefore: null,
            hasMore: false,
          );
        }
      }
      rethrow;
    }
  }

  /// Đặt hoặc gỡ reaction của user hiện tại trên một message DM.
  ///
  /// `emoji = null` hoặc chuỗi rỗng → bỏ reaction. Backend trả snapshot
  /// reactions hiện tại của message (mọi user), để caller có thể đồng bộ
  /// state ngay lập tức không cần đợi event realtime quay vòng.
  Future<List<MessageReaction>> setReaction(
    String messageId,
    String? emoji,
  ) async {
    final res =
        await _api.put(
              '/api/chat/messages/$messageId/reactions/me',
              body: {'emoji': emoji},
            )
            as Map<String, dynamic>;
    final raw = res['reactions'] as List? ?? const [];
    return raw
        .cast<Map<String, dynamic>>()
        .map(MessageReaction.fromJson)
        .toList(growable: false);
  }

  /// Đặt / bỏ ghim một message. Pin là shared cho cả conversation: cả 2 phía
  /// DM cùng thấy banner ghim sau khi event realtime tới.
  Future<PinState> setPin(String messageId, bool pinned) async {
    final res =
        await _api.put(
              '/api/chat/messages/$messageId/pin',
              body: {'pinned': pinned},
            )
            as Map<String, dynamic>;
    return PinState.fromJson(res);
  }

  /// Danh sách tin ghim hiện tại của một DM, sort mới-ghim-trước.
  /// Mỗi entry kèm full message data + reactions để FE dùng trực tiếp.
  Future<List<PinnedMessage>> listPinsDm(String peerId) async {
    final res =
        await _api.get('/api/chat/dm/$peerId/pins') as Map<String, dynamic>;
    final raw = res['items'] as List? ?? const [];
    return raw
        .cast<Map<String, dynamic>>()
        .map(PinnedMessage.fromJson)
        .toList(growable: false);
  }

  /// Feature 003 — Thu hồi tin nhắn của chính mình. Idempotent: gọi nhiều lần
  /// trên cùng tin trả về cùng `recalledAt`. Server cascade xoá reactions +
  /// auto-unpin (publish event riêng) — client chỉ cần áp dụng `message.recalled`
  /// khi nhận realtime.
  Future<RecallResult> recallMessage(String messageId) async {
    final res =
        await _api.post('/api/chat/messages/$messageId/recall')
            as Map<String, dynamic>;
    return RecallResult(
      messageId: res['messageId'] as String,
      recalledAt: (res['recalledAt'] as num).toInt(),
    );
  }

  /// Feature 003 — Thu hồi nhiều tin của chính mình cùng lúc (multi-select).
  /// Atomic + idempotent server-side: sai 1 tin (không phải của mình / không tồn
  /// tại) thì cả batch fail, không tin nào bị thu hồi. Trả số tin đã thu hồi.
  /// UI cập nhật từng bubble qua realtime `message.recalled` như recall đơn.
  Future<int> recallBatch(List<String> messageIds) async {
    final res =
        await _api.post(
              '/api/chat/messages/recall/batch',
              body: {'messageIds': messageIds},
            )
            as Map<String, dynamic>;
    final recalled = res['recalled'] as List<dynamic>;
    return recalled.length;
  }

  /// Feature 003 — Ẩn 1 tin ở phía caller (delete-for-me persist, US3).
  /// Không ảnh hưởng peer. Idempotent: gọi 2 lần cùng tin OK.
  ///
  /// [chatId] là khoá cache của hội thoại đang mở (peerId với DM, id nhóm với
  /// nhóm): tin phải rời cache offline ngay, nếu không lần mở màn chat kế tiếp
  /// sẽ dựng lại nó từ cache. Truyền null khi không xác định được hội thoại —
  /// khi đó tin chỉ biến mất sau lần đồng bộ lịch sử kế tiếp.
  Future<void> hideForMe(String messageId, {required String? chatId}) async {
    await _api.post('/api/chat/messages/$messageId/hide-for-me');
    await dropCachedMessages(chatId, {messageId});
  }

  /// Feature 003 — Ẩn nhiều tin atomic (multi-select batch). Trả `hiddenCount`
  /// (chỉ đếm row mới insert; tin đã hide trước đó không tính lại).
  /// [chatId] xem [hideForMe].
  Future<int> hideForMeBatch(
    List<String> messageIds, {
    required String? chatId,
  }) async {
    final res =
        await _api.post(
              '/api/chat/messages/hide-for-me/batch',
              body: {'messageIds': messageIds},
            )
            as Map<String, dynamic>;
    await dropCachedMessages(chatId, messageIds.toSet());
    return (res['hiddenCount'] as num).toInt();
  }

  /// Gỡ hẳn tin khỏi cache offline của một hội thoại. No-op khi [chatId] null.
  Future<void> dropCachedMessages(
    String? chatId,
    Set<String> messageIds,
  ) async {
    if (chatId == null || chatId.isEmpty) return;
    await _localDb.removeMessages(chatId, messageIds);
  }

  /// Hoàn tác "xoá ở phía tôi" cho một hoặc nhiều tin. Idempotent: tin chưa
  /// từng ẩn thì server bỏ qua. Trả số tin thực sự hiện lại.
  ///
  /// Cache offline không được dựng lại ở đây — tin sẽ quay về cache ở lần đồng
  /// bộ lịch sử kế tiếp; UI hiện lại ngay nhờ bản in-memory của màn chat.
  Future<int> unhideForMe(List<String> messageIds) async {
    final res =
        await _api.post(
              '/api/chat/messages/hide-for-me/undo',
              body: {'messageIds': messageIds},
            )
            as Map<String, dynamic>;
    return (res['restoredCount'] as num?)?.toInt() ?? 0;
  }

  /// Feature 003 — Chuyển tiếp N tin tới M recipient (US4). Atomic + idempotent
  /// theo `clientBatchId`. Server tự tạo DM mới nếu recipient chưa có hội thoại.
  /// Mỗi tin mới có flag `isForwarded=true` → UI render nhãn "Đã chuyển tiếp".
  Future<ForwardResponse> forward(ForwardRequest request) async {
    final res =
        await _api.post('/api/chat/messages/forward', body: request.toJson())
            as Map<String, dynamic>;
    return ForwardResponse.fromJson(res);
  }

  // ─── Feature 018 — Search in conversation ─────────────────────────────

  /// Search tin nhắn / file trong DM với peer.
  /// [scope]: "text" hoặc "file"; [from]/[to]: ISO date (YYYY-MM-DD).
  Future<SearchPage<SearchHit>> searchInDm(
    String peerId, {
    required String q,
    String? senderId,
    DateTime? from,
    DateTime? to,
    String scope = 'text',
    int limit = 20,
    DateTime? before,
  }) async {
    String dateOnly(DateTime d) {
      final mm = d.month.toString().padLeft(2, '0');
      final dd = d.day.toString().padLeft(2, '0');
      return '${d.year}-$mm-$dd';
    }

    final qs = <String, String>{
      'q': q,
      'scope': scope,
      'limit': '$limit',
      if (senderId != null && senderId.isNotEmpty) 'senderId': senderId,
      if (from != null) 'from': dateOnly(from),
      if (to != null) 'to': dateOnly(to),
      if (before != null) 'before': before.toUtc().toIso8601String(),
    };
    final path = '/api/chat/dm/$peerId/search?${encodeQuery(qs)}';
    final res = await _api.get(path) as Map<String, dynamic>;
    return SearchPage<SearchHit>.fromJson(res, SearchHit.fromJson);
  }
}

/// Kết quả thu hồi tin (US2). Idempotent: server trả cùng `recalledAt` cho mọi
/// retry trên cùng `messageId`.
class RecallResult {
  final String messageId;
  final int recalledAt;
  const RecallResult({required this.messageId, required this.recalledAt});
}

class DmHistoryPage {
  final List<ChatMessage> items;
  final List<PinEventEntry> pinEvents;
  final String? nextBefore;
  final bool hasMore;

  const DmHistoryPage({
    required this.items,
    this.pinEvents = const [],
    required this.nextBefore,
    required this.hasMore,
  });
}
