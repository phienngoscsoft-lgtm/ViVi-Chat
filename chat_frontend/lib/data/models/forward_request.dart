/// Yêu cầu forward N tin × M người nhận (user DM và/hoặc nhóm) trong một batch
/// atomic. Ít nhất một trong hai danh sách người nhận phải không rỗng.
class ForwardRequest {
  final List<String> messageIds;
  final List<String> recipientUserIds;
  final List<String> recipientRoomIds;
  final String clientBatchId;

  /// `false` → tin có tệp đính kèm chỉ gửi tệp, bỏ lời nhắn đi kèm. Tin chỉ có
  /// chữ không bị ảnh hưởng.
  final bool includeCaption;

  const ForwardRequest({
    required this.messageIds,
    this.recipientUserIds = const [],
    this.recipientRoomIds = const [],
    required this.clientBatchId,
    this.includeCaption = true,
  });

  Map<String, dynamic> toJson() => {
    'messageIds': messageIds,
    'recipientUserIds': recipientUserIds,
    'recipientRoomIds': recipientRoomIds,
    'clientBatchId': clientBatchId,
    'includeCaption': includeCaption,
  };
}

class ForwardResponse {
  final String batchId;
  final List<ForwardedMessageEntry> created;

  const ForwardResponse({required this.batchId, required this.created});

  factory ForwardResponse.fromJson(Map<String, dynamic> json) =>
      ForwardResponse(
        batchId: json['batchId'] as String,
        created: (json['created'] as List)
            .cast<Map<String, dynamic>>()
            .map(ForwardedMessageEntry.fromJson)
            .toList(growable: false),
      );
}

class ForwardedMessageEntry {
  final String messageId;

  /// Null khi tin được forward tới một nhóm (không có single recipient user).
  final String? recipientUserId;
  final String conversationId;
  final String? forwardedFromMessageId;

  const ForwardedMessageEntry({
    required this.messageId,
    this.recipientUserId,
    required this.conversationId,
    this.forwardedFromMessageId,
  });

  factory ForwardedMessageEntry.fromJson(Map<String, dynamic> json) =>
      ForwardedMessageEntry(
        messageId: json['messageId'] as String,
        recipientUserId: json['recipientUserId'] as String?,
        conversationId: json['conversationId'] as String,
        forwardedFromMessageId: json['forwardedFromMessageId'] as String?,
      );
}
