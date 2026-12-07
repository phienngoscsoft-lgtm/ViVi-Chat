/// Feature 017 — Trạng thái cuộc gọi phía client. Backend là nguồn sự thật về
/// outcome; state này chỉ điều phối UI (overlay đổ chuông, màn hình gọi).
library;

import '../../data/models/call_interaction.dart';

/// Feature 021 — Chế độ hiển thị lưới video. Cục bộ mỗi máy, không chia sẻ.
enum CallViewMode {
  /// Mọi người là ô vuông ngang hàng (mặc định — như hành vi cũ).
  grid,

  /// Một ô lớn (người đang nói nổi trội) + dải thumbnail.
  speaker,
}

/// Feature 021 — Một người đang giơ tay, giữ mốc thời gian để xếp danh sách
/// theo thứ tự giơ (FR-011). Ephemeral — mất khi cuộc gọi kết thúc.
class RaisedHand {
  final String identity;
  final DateTime raisedAt;

  const RaisedHand({required this.identity, required this.raisedAt});
}

/// Feature 021 — Một emoji reaction đang bay trên một ô. Sống ~2s rồi bị controller
/// gỡ theo [kReactionTtl]. [id] là khoá cục bộ tăng dần để widget phân biệt.
class FlyingReaction {
  final int id;
  final String targetIdentity;
  final String emoji;

  const FlyingReaction({
    required this.id,
    required this.targetIdentity,
    required this.emoji,
  });
}

enum CallPhase {
  /// Không có cuộc gọi nào.
  idle,

  /// Mình là người gọi, đang chờ bên kia nghe máy.
  outgoingRinging,

  /// Có lời mời đến, overlay đổ chuông đang hiển thị.
  incomingRinging,

  /// Đã nhận/được nhận — đang kết nối media.
  connecting,

  /// Đang trong cuộc gọi.
  inCall,

  /// Vừa kết thúc — giữ ngắn để UI hiển thị lý do rồi tự về idle.
  ended,
}

class CallState {
  final CallPhase phase;
  final String? callId;
  final String? conversationId;

  /// Feature 022 — Người khởi tạo cuộc gọi = host (được tạo/đóng poll, đánh dấu
  /// câu hỏi đã trả lời). So sánh với userId hiện tại để gate quyền (FR-014).
  final String? initiatorId;
  final bool isRoom;

  /// `audio` | `video`.
  final String mediaType;

  /// Tên/avatar hiển thị: người gọi (incoming) hoặc đối phương (outgoing DM).
  final String? peerName;
  final String? peerAvatarUrl;

  /// Tên nhóm mà cuộc gọi thuộc về; null với DM hoặc khi chưa tra được (chưa
  /// tải xong danh sách hội thoại). Cuộc gọi nhóm ĐẾN hiển thị tên người gọi ở
  /// tiêu đề, nên đây là thứ duy nhất cho biết cuộc gọi đang ở nhóm nào.
  final String? roomName;

  final int participantCount;
  final bool micEnabled;
  final bool cameraEnabled;
  final bool speakerOn;

  /// Mất kết nối media tạm thời, SDK đang tự nối lại (FR-012).
  final bool reconnecting;

  /// Mốc bắt đầu đàm thoại — UI tính thời lượng hiển thị.
  final DateTime? connectedAt;

  /// Lý do kết thúc để UI hiển thị ("Không trả lời", "Máy bận"…).
  final String? endReason;

  /// Feature 021 — Chế độ hiển thị lưới; mặc định [CallViewMode.grid].
  final CallViewMode viewMode;

  /// Người được chạm để phóng to (spotlight thủ công). Null → ô lớn là người
  /// đang nói nổi trội. Bị bỏ qua khi có luồng chia sẻ màn hình (ô chia sẻ luôn
  /// ưu tiên làm ô lớn).
  final String? spotlightIdentity;

  /// Feature 023 — true khi CHÍNH MÌNH đang chia sẻ màn hình (đổi nhãn nút thành
  /// "Dừng chia sẻ" + hiện chỉ báo). Đồng bộ với track thật của LiveKit.
  final bool isSharingScreen;

  /// Feature 021 — Trang lưới hiện tại khi phân trang (0-based).
  final int currentPage;

  /// Feature 021 — Người đang giơ tay, theo thứ tự thời gian giơ.
  final List<RaisedHand> raisedHands;

  /// Feature 021 — Các reaction đang bay (gắn theo ô người gửi).
  final List<FlyingReaction> flyingReactions;

  /// Feature 022 — Bình chọn đang hiển thị (đang mở, hoặc vừa đóng để xem kết
  /// quả cuối) — null khi chưa có. Lịch sử các bình chọn đã đóng và danh sách
  /// câu hỏi Q&A đã xếp ưu tiên theo upvote.
  final PollView? activePoll;
  final List<PollView> pollHistory;
  final List<QuestionView> questions;

  const CallState({
    this.phase = CallPhase.idle,
    this.callId,
    this.conversationId,
    this.initiatorId,
    this.isRoom = false,
    this.mediaType = 'audio',
    this.peerName,
    this.peerAvatarUrl,
    this.roomName,
    this.participantCount = 0,
    this.micEnabled = true,
    this.cameraEnabled = false,
    this.speakerOn = false,
    this.reconnecting = false,
    this.connectedAt,
    this.endReason,
    this.viewMode = CallViewMode.grid,
    this.spotlightIdentity,
    this.isSharingScreen = false,
    this.currentPage = 0,
    this.raisedHands = const [],
    this.flyingReactions = const [],
    this.activePoll,
    this.pollHistory = const [],
    this.questions = const [],
  });

  bool get isVideo => mediaType == 'video';
  bool get isActive => phase != CallPhase.idle && phase != CallPhase.ended;

  /// Tên nhóm để hiện kèm tiêu đề màn hình gọi, hoặc null khi không cần: DM,
  /// chưa tra được tên, hoặc tiêu đề đã CHÍNH LÀ tên nhóm (mình gọi đi từ nhóm)
  /// — hiện lại sẽ thành hai dòng chữ giống hệt nhau.
  String? get roomLabel {
    if (!isRoom) return null;
    final name = roomName?.trim();
    if (name == null || name.isEmpty) return null;
    return name == peerName?.trim() ? null : name;
  }

  CallState copyWith({
    CallPhase? phase,
    String? callId,
    String? conversationId,
    String? initiatorId,
    bool? isRoom,
    String? mediaType,
    String? peerName,
    String? peerAvatarUrl,
    String? roomName,
    int? participantCount,
    bool? micEnabled,
    bool? cameraEnabled,
    bool? speakerOn,
    bool? reconnecting,
    DateTime? connectedAt,
    String? endReason,
    CallViewMode? viewMode,
    String? spotlightIdentity,

    /// Xoá spotlight thủ công (về "ô lớn = người đang nói"). Cần cờ riêng vì
    /// [spotlightIdentity] null nghĩa là "không đổi" trong copyWith.
    bool clearSpotlight = false,
    bool? isSharingScreen,
    int? currentPage,
    List<RaisedHand>? raisedHands,
    List<FlyingReaction>? flyingReactions,
    PollView? activePoll,
    List<PollView>? pollHistory,
    List<QuestionView>? questions,
  }) {
    return CallState(
      phase: phase ?? this.phase,
      callId: callId ?? this.callId,
      conversationId: conversationId ?? this.conversationId,
      initiatorId: initiatorId ?? this.initiatorId,
      isRoom: isRoom ?? this.isRoom,
      mediaType: mediaType ?? this.mediaType,
      peerName: peerName ?? this.peerName,
      peerAvatarUrl: peerAvatarUrl ?? this.peerAvatarUrl,
      roomName: roomName ?? this.roomName,
      participantCount: participantCount ?? this.participantCount,
      micEnabled: micEnabled ?? this.micEnabled,
      cameraEnabled: cameraEnabled ?? this.cameraEnabled,
      speakerOn: speakerOn ?? this.speakerOn,
      reconnecting: reconnecting ?? this.reconnecting,
      connectedAt: connectedAt ?? this.connectedAt,
      endReason: endReason,
      viewMode: viewMode ?? this.viewMode,
      spotlightIdentity: clearSpotlight
          ? null
          : (spotlightIdentity ?? this.spotlightIdentity),
      isSharingScreen: isSharingScreen ?? this.isSharingScreen,
      currentPage: currentPage ?? this.currentPage,
      raisedHands: raisedHands ?? this.raisedHands,
      flyingReactions: flyingReactions ?? this.flyingReactions,
      activePoll: activePoll ?? this.activePoll,
      pollHistory: pollHistory ?? this.pollHistory,
      questions: questions ?? this.questions,
    );
  }

  /// Chính mình có phải host (người khởi tạo) không — dùng gate quyền tạo/đóng
  /// poll và đánh dấu câu hỏi đã trả lời (FR-014). [myUserId] null → không phải.
  bool isHost(String? myUserId) =>
      myUserId != null && initiatorId != null && myUserId == initiatorId;

  /// Chính mình có đang giơ tay không (cần identity của mình từ media service).
  bool isHandRaisedBy(String identity) =>
      raisedHands.any((h) => h.identity == identity);

  static const CallState initial = CallState();
}
