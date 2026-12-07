import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/message.dart';

final pollRepositoryProvider = Provider<PollRepository>((ref) {
  return PollRepository(ref.watch(apiClientProvider));
});

/// Feature Bình chọn — tạo poll, bỏ/đổi phiếu, đóng poll. Tạo poll trả về tin
/// nhắn card; vote/close trả về trạng thái poll mới nhất.
class PollRepository {
  final ApiClient _api;
  PollRepository(this._api);

  Future<ChatMessage> createPoll({
    String? conversationId,
    String? peerId,
    required String question,
    required List<String> options,
    required bool allowMultiple,
  }) async {
    final res =
        await _api.post(
              '/api/polls',
              body: {
                'conversationId': ?conversationId,
                'peerId': ?peerId,
                'question': question,
                'options': options,
                'allowMultiple': allowMultiple,
              },
            )
            as Map<String, dynamic>;
    return ChatMessage.fromJson(res);
  }

  /// Feature 027 — bình chọn của hội thoại cho Bảng tin hội thoại, mới nhất
  /// trước. Truyền [conversationId] cho nhóm hoặc [peerId] cho tin nhắn riêng.
  Future<List<Poll>> listForBoard({
    String? conversationId,
    String? peerId,
  }) async {
    final query = <String, String>{
      'conversationId': ?conversationId,
      'peerId': ?peerId,
    };
    final qs = query.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final res = await _api.get('/api/polls?$qs') as List<dynamic>;
    return res
        .cast<Map<String, dynamic>>()
        .map(Poll.fromJson)
        .toList(growable: false);
  }

  /// Thay toàn bộ lựa chọn của user bằng [optionIds] (rỗng = huỷ phiếu).
  Future<Poll> vote(String pollId, List<String> optionIds) async {
    final res =
        await _api.post(
              '/api/polls/$pollId/vote',
              body: {'optionIds': optionIds},
            )
            as Map<String, dynamic>;
    return Poll.fromJson(res);
  }

  Future<Poll> close(String pollId) async {
    final res =
        await _api.post('/api/polls/$pollId/close') as Map<String, dynamic>;
    return Poll.fromJson(res);
  }
}
