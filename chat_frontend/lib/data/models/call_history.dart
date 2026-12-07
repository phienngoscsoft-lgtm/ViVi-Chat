/// Một dòng lịch sử cuộc gọi (feature 046, `GET /api/calls/history`), đã quy về
/// góc nhìn người đang đăng nhập.
class CallHistoryEntry {
  const CallHistoryEntry({
    required this.callId,
    required this.conversationId,
    required this.isGroup,
    required this.title,
    required this.peerUserId,
    required this.isVideo,
    required this.isOutgoing,
    required this.result,
    required this.startedAt,
    required this.duration,
  });

  final String callId;
  final String conversationId;
  final bool isGroup;

  /// Tên người kia (DM) hoặc tên nhóm; null khi nhóm chưa đặt tên.
  final String? title;

  /// Người kia trong DM — để lấy avatar và gọi lại; null với nhóm.
  final String? peerUserId;
  final bool isVideo;
  final bool isOutgoing;
  final CallHistoryResult result;
  final DateTime startedAt;

  /// Chỉ có khi cuộc gọi đã được nghe.
  final Duration? duration;

  /// Cuộc gọi đến mà mình không nghe — tab Cuộc gọi tô đỏ.
  bool get isMissed => result == CallHistoryResult.missed;

  factory CallHistoryEntry.fromJson(Map<String, dynamic> json) {
    final seconds = (json['durationSeconds'] as num?)?.toInt();
    return CallHistoryEntry(
      callId: json['callId'] as String,
      conversationId: json['conversationId'] as String,
      isGroup: json['conversationType'] != _conversationTypeDm,
      title: json['title'] as String?,
      peerUserId: json['peerUserId'] as String?,
      isVideo: json['mediaType'] == _mediaTypeVideo,
      isOutgoing: json['direction'] == _directionOutgoing,
      result: CallHistoryResult.fromWire(json['result'] as String?),
      startedAt: DateTime.parse(json['startedAt'] as String).toLocal(),
      duration: seconds == null ? null : Duration(seconds: seconds),
    );
  }

  static const _conversationTypeDm = 'dm';
  static const _mediaTypeVideo = 'video';
  static const _directionOutgoing = 'OUTGOING';
}

enum CallHistoryResult {
  answered('ANSWERED'),
  missed('MISSED'),
  declined('DECLINED'),
  notAnswered('NOT_ANSWERED'),
  cancelled('CANCELLED');

  const CallHistoryResult(this.wire);

  final String wire;

  /// Giá trị lạ (máy chủ mới hơn app) coi như chưa nghe máy thay vì làm vỡ danh sách.
  static CallHistoryResult fromWire(String? value) => values.firstWhere(
    (result) => result.wire == value,
    orElse: () => CallHistoryResult.notAnswered,
  );
}

/// Một trang lịch sử; [nextCursor] null khi đã hết.
class CallHistoryPage {
  const CallHistoryPage({required this.items, required this.nextCursor});

  final List<CallHistoryEntry> items;
  final String? nextCursor;

  factory CallHistoryPage.fromJson(Map<String, dynamic> json) =>
      CallHistoryPage(
        items: (json['items'] as List<dynamic>? ?? const [])
            .map(
              (item) => CallHistoryEntry.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        nextCursor: json['nextCursor'] as String?,
      );
}
