/// Feature 017 — Model cuộc gọi thoại/video.
/// Contract: specs/017-livekit-call/contracts/call-api.yaml.
library;

/// Trạng thái cuộc gọi trả về từ REST (schema `Call`).
class Call {
  final String id;
  final String conversationId;
  final String initiatorId;

  /// `audio` | `video` — loại lúc khởi tạo.
  final String mediaType;

  /// `ringing` | `active` | `ended`.
  final String status;

  /// completed | missed | declined | cancelled | busy | disconnected —
  /// null khi cuộc gọi chưa kết thúc.
  final String? outcome;
  final int participantCount;

  const Call({
    required this.id,
    required this.conversationId,
    required this.initiatorId,
    required this.mediaType,
    required this.status,
    this.outcome,
    this.participantCount = 0,
  });

  bool get isLive => status == 'ringing' || status == 'active';
  bool get isVideo => mediaType == 'video';

  factory Call.fromJson(Map<String, dynamic> json) {
    return Call(
      id: json['id'] as String,
      conversationId: json['conversationId'] as String? ?? '',
      initiatorId: json['initiatorId'] as String? ?? '',
      mediaType: json['mediaType'] as String? ?? 'audio',
      status: json['status'] as String? ?? 'ended',
      outcome: json['outcome'] as String?,
      participantCount: (json['participantCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Thông tin để kết nối LiveKit (schema `JoinInfo`) — token TTL ngắn (~120s),
/// chỉ lấy được qua POST /api/calls hoặc /accept (FR-017).
class CallJoinInfo {
  final Call call;
  final String livekitUrl;
  final String livekitToken;

  const CallJoinInfo({
    required this.call,
    required this.livekitUrl,
    required this.livekitToken,
  });

  factory CallJoinInfo.fromJson(Map<String, dynamic> json) {
    return CallJoinInfo(
      call: Call.fromJson(json['call'] as Map<String, dynamic>),
      livekitUrl: json['livekitUrl'] as String,
      livekitToken: json['livekitToken'] as String,
    );
  }
}

/// Tham chiếu cuộc gọi gắn vào tin nhắn `contentType=call` (field `call`
/// trong payload — tiền lệ `poll`). Render bubble lịch sử cuộc gọi.
class CallRef {
  final String callId;
  final String mediaType;

  /// Kết cục cuối cùng — tin nhắn call chỉ sinh khi cuộc gọi ĐÃ kết thúc.
  final String outcome;
  final int? durationSeconds;
  final String initiatorId;

  const CallRef({
    required this.callId,
    required this.mediaType,
    required this.outcome,
    this.durationSeconds,
    required this.initiatorId,
  });

  bool get isVideo => mediaType == 'video';
  bool get isMissed => outcome == 'missed';

  factory CallRef.fromJson(Map<String, dynamic> json) {
    return CallRef(
      callId: json['callId'] as String? ?? '',
      mediaType: json['mediaType'] as String? ?? 'audio',
      outcome: json['outcome'] as String? ?? 'completed',
      durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
      initiatorId: json['initiatorId'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'callId': callId,
    'mediaType': mediaType,
    'outcome': outcome,
    if (durationSeconds != null) 'durationSeconds': durationSeconds,
    'initiatorId': initiatorId,
  };
}
