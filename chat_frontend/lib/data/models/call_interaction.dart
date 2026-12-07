/// Feature 022 — Model bình chọn (Poll) & Hỏi–Đáp (Q&A) trong cuộc gọi.
/// Contract: specs/022-call-polls-qa/contracts/rest-api.md (schema DTO) +
/// realtime-events.md. Bất biến (immutable) — backend là nguồn sự thật duy nhất
/// về mọi voteCount/upvoteCount, client CHỈ hiển thị, không tự cộng trừ.
library;

import '../../core/call/call_interaction_constants.dart';

/// Chuẩn hoá mốc thời gian về epoch mili-giây bất kể server trả epoch giây
/// (realtime `createdAt: 1700000000`) hay ISO-8601 (REST). Ngưỡng 1e11 phân biệt
/// giây với mili-giây (1e11 ms ≈ năm 1973, còn 1e11 s ≈ năm 5138 → an toàn).
int _epochMillis(Object? value) {
  if (value is num) {
    final raw = value.toInt();
    return raw < 100000000000 ? raw * 1000 : raw;
  }
  if (value is String && value.isNotEmpty) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.millisecondsSinceEpoch;
  }
  return 0;
}

/// Kết quả tổng hợp của một phương án bình chọn.
class OptionResult {
  final String optionId;
  final String text;
  final int voteCount;

  const OptionResult({
    required this.optionId,
    required this.text,
    required this.voteCount,
  });

  factory OptionResult.fromJson(Map<String, dynamic> json) {
    return OptionResult(
      optionId: json['optionId'] as String? ?? '',
      text: json['text'] as String? ?? '',
      voteCount: (json['voteCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Một bình chọn gắn với cuộc gọi. `myVote` = các optionId chính mình đã chọn
/// (null khi chưa bỏ phiếu) — client dùng để KHOÁ vote sau khi submit (R3).
class PollView {
  final String id;
  final String question;

  /// [kPollTypeSingle] | [kPollTypeMultiple].
  final String type;
  final bool closed;
  final List<OptionResult> options;
  final List<String>? myVote;

  const PollView({
    required this.id,
    required this.question,
    required this.type,
    required this.closed,
    required this.options,
    this.myVote,
  });

  bool get isMultiple => type == kPollTypeMultiple;

  /// Chính mình đã bỏ phiếu chưa — khi true thì phiếu đã chốt, không đổi được.
  bool get hasVoted => myVote != null && myVote!.isNotEmpty;

  /// Tổng số phiếu (để tính tỷ lệ mỗi phương án). Với multiple-choice một người
  /// có thể chọn nhiều phương án nên tổng này ≥ số người bỏ phiếu.
  int get totalVotes => options.fold(0, (sum, o) => sum + o.voteCount);

  factory PollView.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'] as List<dynamic>? ?? const [];
    final rawMyVote = json['myVote'] as List<dynamic>?;
    return PollView(
      id: json['id'] as String? ?? '',
      question: json['question'] as String? ?? '',
      type: json['type'] as String? ?? kPollTypeSingle,
      closed: (json['closed'] as bool?) ?? false,
      options: rawOptions
          .map((o) => OptionResult.fromJson(o as Map<String, dynamic>))
          .toList(growable: false),
      myVote: rawMyVote?.cast<String>(),
    );
  }

  /// Áp kết quả tổng hợp mới (sự kiện `call.poll.results` / `call.poll.closed`
  /// chỉ mang `id`, `closed`, `options`) NHƯNG giữ nguyên câu hỏi/kiểu/myVote —
  /// những field không có trong payload cập nhật.
  PollView applyResults({
    required bool closed,
    required List<OptionResult> options,
  }) {
    return PollView(
      id: id,
      question: question,
      type: type,
      closed: closed,
      options: options,
      myVote: myVote,
    );
  }

  /// Ghi nhận lựa chọn của chính mình sau khi submit thành công — dùng response
  /// của endpoint vote (đã có `myVote`) làm nguồn khoá phiếu tại chỗ.
  PollView withMyVote(List<String> optionIds) {
    return PollView(
      id: id,
      question: question,
      type: type,
      closed: closed,
      options: options,
      myVote: optionIds,
    );
  }
}

/// Ảnh chụp trạng thái bình chọn của một cuộc gọi (GET /polls) — dùng khi join
/// giữa chừng (FR-015) và khôi phục sau mất kết nối (FR-016).
class PollSnapshot {
  final PollView? activePoll;
  final List<PollView> history;

  const PollSnapshot({this.activePoll, this.history = const []});

  factory PollSnapshot.fromJson(Map<String, dynamic> json) {
    final rawActive = json['activePoll'] as Map<String, dynamic>?;
    final rawHistory = json['history'] as List<dynamic>? ?? const [];
    return PollSnapshot(
      activePoll: rawActive == null ? null : PollView.fromJson(rawActive),
      history: rawHistory
          .map((p) => PollView.fromJson(p as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

/// Một câu hỏi Q&A trong cuộc gọi. `upvotedByMe` phản ánh hành động của chính
/// mình; `upvoteCount` là tổng hợp do backend tính (client không tự cộng trừ).
class QuestionView {
  final String id;
  final String text;
  final String askerId;
  final bool answered;
  final int upvoteCount;
  final bool upvotedByMe;

  /// Epoch mili-giây (đã chuẩn hoá) — dùng để xếp thứ tự khi bằng số upvote.
  final int createdAt;

  const QuestionView({
    required this.id,
    required this.text,
    required this.askerId,
    required this.answered,
    required this.upvoteCount,
    required this.upvotedByMe,
    required this.createdAt,
  });

  factory QuestionView.fromJson(Map<String, dynamic> json) {
    return QuestionView(
      id: json['id'] as String? ?? '',
      text: json['text'] as String? ?? '',
      askerId: json['askerId'] as String? ?? '',
      answered: (json['answered'] as bool?) ?? false,
      upvoteCount: (json['upvoteCount'] as num?)?.toInt() ?? 0,
      upvotedByMe: (json['upvotedByMe'] as bool?) ?? false,
      createdAt: _epochMillis(json['createdAt']),
    );
  }

  /// Gộp cập nhật từ sự kiện `call.qa.updated` (chỉ mang `answered`/`upvoteCount`)
  /// vào câu hỏi đang có, giữ nguyên các field còn lại. `upvotedByMe` chỉ đổi khi
  /// truyền tường minh (theo hành động của CHÍNH mình), sự kiện của người khác
  /// không được ghi đè cờ này.
  QuestionView applyUpdate({
    bool? answered,
    int? upvoteCount,
    bool? upvotedByMe,
  }) {
    return QuestionView(
      id: id,
      text: text,
      askerId: askerId,
      answered: answered ?? this.answered,
      upvoteCount: upvoteCount ?? this.upvoteCount,
      upvotedByMe: upvotedByMe ?? this.upvotedByMe,
      createdAt: createdAt,
    );
  }
}

/// Xếp câu hỏi ưu tiên theo số upvote giảm dần, rồi mới nhất trước (FR-013b).
/// Trả về danh sách mới, không đụng list gốc.
List<QuestionView> sortQuestions(List<QuestionView> questions) {
  final sorted = [...questions];
  sorted.sort((a, b) {
    final byUpvote = b.upvoteCount.compareTo(a.upvoteCount);
    if (byUpvote != 0) return byUpvote;
    return b.createdAt.compareTo(a.createdAt);
  });
  return List.unmodifiable(sorted);
}
