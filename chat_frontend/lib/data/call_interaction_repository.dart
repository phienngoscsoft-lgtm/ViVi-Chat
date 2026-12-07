import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/call_interaction.dart';

final callInteractionRepositoryProvider = Provider<CallInteractionRepository>((
  ref,
) {
  return CallInteractionRepository(ref.watch(apiClientProvider));
});

/// Feature 022 — REST client cho bình chọn & Hỏi–Đáp trong cuộc gọi.
/// Contract: specs/022-call-polls-qa/contracts/rest-api.md. Mọi ghi qua đây
/// (widget không gọi `http` trực tiếp — Nguyên tắc II). Kết quả trả về là nguồn
/// sự thật tức thời cho người vừa thao tác (số phiếu, myVote, upvotedByMe).
class CallInteractionRepository {
  final ApiClient _api;
  CallInteractionRepository(this._api);

  String _polls(String callId) => '/api/calls/$callId/polls';
  String _questions(String callId) => '/api/calls/$callId/questions';

  // ===== Poll =====

  /// Tạo bình chọn [host] (FR-001). Ném [ApiException] 409 nếu đã có poll mở.
  Future<PollView> createPoll(
    String callId, {
    required String question,
    required String type,
    required List<String> options,
  }) async {
    final res =
        await _api.post(
              _polls(callId),
              body: {'question': question, 'type': type, 'options': options},
            )
            as Map<String, dynamic>;
    return PollView.fromJson(res);
  }

  /// Bỏ phiếu [participant] (FR-003). Ném [ApiException] 409 nếu đã bỏ phiếu
  /// (khoá sau submit — R3) hoặc poll đã đóng.
  Future<PollView> vote(
    String callId,
    String pollId,
    List<String> optionIds,
  ) async {
    final res =
        await _api.post(
              '${_polls(callId)}/$pollId/vote',
              body: {'optionIds': optionIds},
            )
            as Map<String, dynamic>;
    return PollView.fromJson(res);
  }

  /// Đóng bình chọn [host] (FR-006). Idempotent.
  Future<PollView> closePoll(String callId, String pollId) async {
    final res =
        await _api.post('${_polls(callId)}/$pollId/close')
            as Map<String, dynamic>;
    return PollView.fromJson(res);
  }

  /// Trạng thái bình chọn hiện tại (FR-015/016) — poll đang mở + lịch sử.
  Future<PollSnapshot> getPolls(String callId) async {
    final res = await _api.get(_polls(callId)) as Map<String, dynamic>;
    return PollSnapshot.fromJson(res);
  }

  // ===== Q&A =====

  /// Đặt câu hỏi [participant] (FR-009).
  Future<QuestionView> askQuestion(String callId, String text) async {
    final res =
        await _api.post(_questions(callId), body: {'text': text})
            as Map<String, dynamic>;
    return QuestionView.fromJson(res);
  }

  /// Upvote / rút lại [participant] (FR-013a). [up] = true để upvote, false để
  /// rút lại. Idempotent.
  Future<QuestionView> upvoteQuestion(
    String callId,
    String questionId, {
    required bool up,
  }) async {
    final res =
        await _api.post(
              '${_questions(callId)}/$questionId/upvote',
              body: {'up': up},
            )
            as Map<String, dynamic>;
    return QuestionView.fromJson(res);
  }

  /// Đánh dấu đã/chưa trả lời [host] (FR-012). Idempotent.
  Future<QuestionView> answerQuestion(
    String callId,
    String questionId, {
    required bool answered,
  }) async {
    final res =
        await _api.post(
              '${_questions(callId)}/$questionId/answer',
              body: {'answered': answered},
            )
            as Map<String, dynamic>;
    return QuestionView.fromJson(res);
  }

  /// Danh sách câu hỏi đã xếp ưu tiên theo upvote (FR-013b). Dùng khi join giữa
  /// chừng để lấy snapshot.
  Future<List<QuestionView>> getQuestions(String callId) async {
    final res = await _api.get(_questions(callId)) as Map<String, dynamic>;
    final raw = res['questions'] as List<dynamic>? ?? const [];
    return raw
        .map((q) => QuestionView.fromJson(q as Map<String, dynamic>))
        .toList(growable: false);
  }
}
