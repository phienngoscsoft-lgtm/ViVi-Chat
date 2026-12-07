import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import '../services/local_cache_service.dart';
import 'models/add_members_result.dart';
import 'models/blocked_member.dart';
import 'models/message.dart';
import 'models/pin.dart';
import 'models/room.dart';
import 'models/room_join_request.dart';
import 'models/room_settings.dart';

final roomRepositoryProvider = Provider<RoomRepository>((ref) {
  return RoomRepository(
    ref.watch(apiClientProvider),
    ref.watch(localCacheServiceProvider),
  );
});

/// Nhóm chat (Feature 014): tạo/sửa/xoá nhóm, quản lý thành viên & vai trò,
/// gửi và tải lịch sử tin nhắn nhóm (offline-first cho trang đầu).
class RoomRepository {
  final ApiClient _api;
  final LocalCacheService _localDb;
  RoomRepository(this._api, this._localDb);

  /// Tạo nhóm chat mới với danh sách thành viên (≥2, không tính creator).
  /// [clientRoomId] để idempotent retry — caller sinh UUID.
  Future<Room> createRoom({
    String? name,
    required List<String> memberIds,
    String? clientRoomId,
  }) async {
    final res =
        await _api.post(
              '/api/rooms',
              body: {
                if (name != null && name.isNotEmpty) 'name': name,
                'memberIds': memberIds,
                'clientRoomId': ?clientRoomId,
              },
            )
            as Map<String, dynamic>;
    return Room.fromJson(res);
  }

  /// Lấy thông tin nhóm (caller phải là member, 403 nếu không).
  Future<Room> getRoom(String roomId) async {
    final res = await _api.get('/api/rooms/$roomId') as Map<String, dynamic>;
    return Room.fromJson(res);
  }

  /// Danh sách thành viên nhóm — admin sort trước, joined_at ASC.
  Future<List<RoomMember>> listRoomMembers(String roomId) async {
    final res = await _api.get('/api/rooms/$roomId/members') as List<dynamic>;
    return res.cast<Map<String, dynamic>>().map(RoomMember.fromJson).toList();
  }

  /// Gửi tin nhắn vào nhóm. Reuse pipeline với DM (text/attachment/sticker/contact/reply).
  Future<ChatMessage> sendRoomMessage(
    String roomId,
    String text, {
    String? clientId,
    String? replyToMessageId,
    Attachment? attachment,
    String? stickerId,
    ContactRef? contact,
    LocationRef? location,
    List<String> mentionedUserIds = const [],
    bool mentionsAll = false,
    MessageTextFormat? format,
  }) async {
    final res =
        await _api.post(
              '/api/rooms/$roomId/messages',
              body: {
                'text': text,
                'clientMessageId': clientId,
                'replyToMessageId': replyToMessageId,
                // Feature 016 — server chỉ nhận attachmentId (metadata lấy từ DB).
                if (attachment != null) 'attachment': attachment.toSendRef(),
                'stickerId': ?stickerId,
                if (contact != null) 'contact': contact.toJson(),
                if (location != null) 'location': location.toJson(),
                if (mentionedUserIds.isNotEmpty)
                  'mentionedUserIds': mentionedUserIds,
                if (mentionsAll) 'mentionsAll': mentionsAll,
                // Feature 040 — định dạng chữ (kể cả chú thích tệp).
                'format': ?format?.toJson(),
              },
            )
            as Map<String, dynamic>;
    final msg = ChatMessage.fromJson(res);
    await _localDb.addMessage(roomId, msg);
    return msg;
  }

  /// History tin nhắn nhóm với cursor pagination theo `before` (message ID).
  ///
  /// [until] — "nhảy tới tin": server trả liền mạch từ tin mốc tới tin mới nhất
  /// trong MỘT request, dùng khi mở một tin đã đánh dấu / kết quả tìm kiếm nằm
  /// sâu trong lịch sử. Tin mốc không còn → 404.
  Future<List<ChatMessage>> listRoomMessages(
    String roomId, {
    String? before,
    String? until,
    int limit = 50,
  }) async {
    try {
      final qs = <String, String>{'limit': '$limit'};
      if (before != null) qs['before'] = before;
      if (until != null) qs['until'] = until;
      final res =
          await _api.get('/api/rooms/$roomId/messages?${encodeQuery(qs)}')
              as List<dynamic>;
      final items = res
          .cast<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList();

      // Cache offline chỉ giữ trang đầu (tin mới nhất) — xem historyDm.
      if (before == null && until == null) {
        await _localDb.saveMessages(roomId, items);
      }

      return items;
    } catch (e) {
      if (before == null && until == null) {
        final cached = await _localDb.getMessages(roomId);
        if (cached.isNotEmpty) {
          return cached;
        }
      }
      rethrow;
    }
  }

  /// Feature 025 — Tin đang ghim của nhóm + dấu vết ghim/bỏ ghim.
  ///
  /// Tách khỏi [listRoomMessages] thay vì trả kèm như DM: history nhóm trả mảng
  /// thuần, bọc lại thành object sẽ phá vỡ các bản app đã cài. Gọi song song với
  /// history — đúng bằng số request DM đang dùng.
  ///
  /// [from] / [before] (epoch millis) khoanh cửa sổ lấy dấu vết theo trang lịch
  /// sử đang tải; bỏ trống cả hai ⇒ lấy toàn bộ. `items` luôn là 50 tin ghim mới
  /// nhất của nhóm bất kể cửa sổ nào.
  Future<({List<PinnedMessage> items, List<PinEventEntry> events})>
  listPinsRoom(String roomId, {int? from, int? before}) async {
    final qs = <String, String>{};
    if (from != null) qs['from'] = '$from';
    if (before != null) qs['before'] = '$before';
    final path = qs.isEmpty
        ? '/api/rooms/$roomId/pins'
        : '/api/rooms/$roomId/pins?${encodeQuery(qs)}';

    final res = await _api.get(path) as Map<String, dynamic>;
    final items = (res['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(PinnedMessage.fromJson)
        .toList(growable: false);
    final events = (res['events'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(PinEventEntry.fromJson)
        .toList(growable: false);
    return (items: items, events: events);
  }

  // ─── Feature 014 US2 — Quản lý thành viên + admin actions ──────────

  /// Đổi tên / avatar nhóm (admin only).
  Future<Room> updateRoom(
    String roomId, {
    String? name,
    String? avatarUrl,
  }) async {
    final res =
        await _api.put(
              '/api/rooms/$roomId',
              body: {'name': ?name, 'avatarUrl': ?avatarUrl},
            )
            as Map<String, dynamic>;
    return Room.fromJson(res);
  }

  /// Giải tán nhóm — chỉ trưởng nhóm. Server gỡ nhóm khỏi danh sách của mọi
  /// thành viên và xoá nội dung bên trong; không có đường hoàn tác từ app.
  Future<void> dissolveRoom(String roomId) async {
    await _api.delete('/api/rooms/$roomId');
  }

  /// Tự rời nhóm. Nếu là admin cuối, backend tự promote member cũ nhất.
  Future<void> leaveRoom(String roomId) async {
    await _api.post('/api/rooms/$roomId/leave', body: const {});
  }

  /// Feature 037 — Thêm người vào nhóm (mọi thành viên). Server quyết người
  /// nào vào thẳng, người nào phải chờ trưởng/phó nhóm duyệt.
  Future<AddMembersResult> addRoomMembers(
    String roomId,
    List<String> memberIds,
  ) async {
    final res =
        await _api.post(
              '/api/rooms/$roomId/member-additions',
              body: {'memberIds': memberIds},
            )
            as Map<String, dynamic>;
    return AddMembersResult.fromJson(res);
  }

  /// Feature 037 — Yêu cầu tham gia đang chờ duyệt, cũ nhất trước. Mọi thành
  /// viên đọc được; chỉ trưởng/phó nhóm duyệt/từ chối được.
  Future<List<RoomJoinRequest>> listJoinRequests(String roomId) async {
    final res =
        await _api.get('/api/rooms/$roomId/join-requests') as List<dynamic>;
    return res
        .cast<Map<String, dynamic>>()
        .map(RoomJoinRequest.fromJson)
        .toList();
  }

  /// Feature 037 — Duyệt: người được đề xuất thành thành viên thường. Server
  /// trả 409 `JOIN_REQUEST_ALREADY_HANDLED` khi quản trị viên khác đã xử lý.
  Future<void> approveJoinRequest(String roomId, String userId) async {
    await _api.post(
      '/api/rooms/$roomId/join-requests/$userId/approve',
      body: const {},
    );
  }

  /// Feature 037 — Từ chối yêu cầu. Không ai nhận thông báo.
  Future<void> rejectJoinRequest(String roomId, String userId) async {
    await _api.delete('/api/rooms/$roomId/join-requests/$userId');
  }

  /// Kick thành viên (admin only).
  Future<void> kickRoomMember(String roomId, String userId) async {
    await _api.delete('/api/rooms/$roomId/members/$userId');
  }

  /// Đổi vai trò admin/member (admin only).
  Future<RoomMember> changeMemberRole(
    String roomId,
    String userId,
    String role,
  ) async {
    final res =
        await _api.put(
              '/api/rooms/$roomId/members/$userId/role',
              body: {'role': role},
            )
            as Map<String, dynamic>;
    return RoomMember.fromJson(res);
  }

  /// Feature 014 Option A — Trưởng nhóm chuyển quyền cho thành viên khác.
  /// Bắt buộc phải gọi trước khi owner rời nhóm (`leaveRoom` sẽ 400
  /// OWNER_MUST_TRANSFER_FIRST nếu caller là owner).
  Future<Room> transferRoomOwnership(String roomId, String newOwnerId) async {
    final res =
        await _api.put(
              '/api/rooms/$roomId/transfer-ownership',
              body: {'newOwnerId': newOwnerId},
            )
            as Map<String, dynamic>;
    return Room.fromJson(res);
  }

  /// Feature 029 — Cấu hình quyền & hiển thị của nhóm. Mọi thành viên đọc được;
  /// chỉ trưởng/phó nhóm ghi được (server từ chối 403 nếu không phải).
  Future<RoomSettings> getRoomSettings(String roomId) async {
    final res =
        await _api.get('/api/rooms/$roomId/settings') as Map<String, dynamic>;
    return RoomSettings.fromJson(res);
  }

  /// Ghi trọn bộ các cờ — không cập nhật từng phần, nên hai quản trị viên sửa
  /// cùng lúc thì người ghi sau thắng.
  Future<RoomSettings> updateRoomSettings(
    String roomId,
    RoomSettings settings,
  ) async {
    final res =
        await _api.put('/api/rooms/$roomId/settings', body: settings.toJson())
            as Map<String, dynamic>;
    return RoomSettings.fromJson(res);
  }

  /// Feature Chặn khỏi nhóm — lấy danh sách thành viên bị chặn (admin only).
  Future<List<BlockedMember>> listBlockedMembers(String roomId) async {
    final res =
        await _api.get('/api/rooms/$roomId/blocked-members') as List<dynamic>;
    return res
        .cast<Map<String, dynamic>>()
        .map(BlockedMember.fromJson)
        .toList();
  }

  /// Feature Chặn khỏi nhóm — chặn người dùng khỏi nhóm (admin only).
  Future<void> blockMember(String roomId, String userId) async {
    await _api.post(
      '/api/rooms/$roomId/blocked-members',
      body: {'userId': userId},
    );
  }

  /// Feature Chặn khỏi nhóm — bỏ chặn người dùng khỏi nhóm (admin only).
  Future<void> unblockMember(String roomId, String userId) async {
    await _api.delete('/api/rooms/$roomId/blocked-members/$userId');
  }
}
