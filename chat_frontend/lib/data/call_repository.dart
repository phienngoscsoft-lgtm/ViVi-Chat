import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/call.dart';

final callRepositoryProvider = Provider<CallRepository>((ref) {
  return CallRepository(ref.watch(apiClientProvider));
});

/// Feature 017 — Control-plane cuộc gọi qua REST; media do LiveKit lo.
/// Contract: specs/017-livekit-call/contracts/call-api.yaml.
class CallRepository {
  final ApiClient _api;
  CallRepository(this._api);

  /// Bắt đầu cuộc gọi (FR-001). Truyền `conversationId` (nhóm) hoặc `peerId`
  /// (DM) — khuôn poll. Hội thoại đã có cuộc gọi sống → backend trả JoinInfo
  /// của cuộc gọi hiện có (join thay vì tạo mới).
  Future<CallJoinInfo> createCall({
    String? conversationId,
    String? peerId,
    required String mediaType,
  }) async {
    final res =
        await _api.post(
              '/api/calls',
              body: {
                if (conversationId != null && conversationId.isNotEmpty)
                  'conversationId': conversationId,
                if (peerId != null && peerId.isNotEmpty) 'peerId': peerId,
                'mediaType': mediaType,
              },
            )
            as Map<String, dynamic>;
    return CallJoinInfo.fromJson(res);
  }

  /// Chấp nhận lời mời / tham gia cuộc gọi đang diễn ra (FR-003, FR-014).
  Future<CallJoinInfo> accept(String callId) async {
    final res =
        await _api.post('/api/calls/$callId/accept') as Map<String, dynamic>;
    return CallJoinInfo.fromJson(res);
  }

  /// Mời thêm người vào cuộc gọi đang diễn ra (mô hình Zalo). Người được mời
  /// chỉ tham gia phiên gọi, không trở thành thành viên hội thoại.
  Future<void> invite(String callId, List<String> userIds) async {
    await _api.post('/api/calls/$callId/invite', body: {'userIds': userIds});
  }

  /// Từ chối lời mời (FR-003).
  Future<void> decline(String callId) async {
    await _api.post('/api/calls/$callId/decline');
  }

  /// Người gọi hủy khi đang đổ chuông (FR-004).
  Future<void> cancel(String callId) async {
    await _api.post('/api/calls/$callId/cancel');
  }

  /// Chủ động rời cuộc gọi (FR-006) — fallback khi webhook chậm.
  Future<void> leave(String callId) async {
    await _api.post('/api/calls/$callId/leave');
  }

  /// Trạng thái cuộc gọi theo id — trả cả khi đã kết thúc (`status: ended`).
  /// Dùng để xác minh banner "cuộc gọi đang diễn ra" không kẹt khi client lỡ
  /// mất sự kiện `call.status` ended (mất kết nối, app ngủ ở nền).
  /// Trả null khi cuộc gọi không còn tồn tại (404).
  Future<Call?> getById(String callId) async {
    try {
      final res = await _api.get('/api/calls/$callId');
      if (res == null) return null;
      return Call.fromJson(res as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  /// Cuộc gọi đang sống của một hội thoại (banner FR-013); null nếu không có.
  Future<Call?> getActive(String conversationId) async {
    final res = await _api.get(
      '/api/calls/active?conversationId=$conversationId',
    );
    if (res == null) return null;
    return Call.fromJson(res as Map<String, dynamic>);
  }
}
