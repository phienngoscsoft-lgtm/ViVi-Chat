import 'message.dart';

/// Trạng thái pin của 1 message — trả về sau khi gọi setPin.
class PinState {
  final String messageId;
  final bool pinned;
  final String? pinnedBy;
  final int? pinnedAt;

  const PinState({
    required this.messageId,
    required this.pinned,
    this.pinnedBy,
    this.pinnedAt,
  });

  factory PinState.fromJson(Map<String, dynamic> json) => PinState(
    messageId: json['messageId'] as String,
    pinned: json['pinned'] as bool,
    pinnedBy: json['pinnedBy'] as String?,
    pinnedAt: (json['pinnedAt'] as num?)?.toInt(),
  );
}

/// Một tin nhắn đang được ghim trong conversation — kèm full message + metadata pin.
class PinnedMessage {
  final String pinnedBy;
  final int pinnedAt;
  final ChatMessage message;

  const PinnedMessage({
    required this.pinnedBy,
    required this.pinnedAt,
    required this.message,
  });

  factory PinnedMessage.fromJson(Map<String, dynamic> json) => PinnedMessage(
    pinnedBy: json['pinnedBy'] as String,
    pinnedAt: (json['pinnedAt'] as num).toInt(),
    message: ChatMessage.fromJson(json['message'] as Map<String, dynamic>),
  );
}

/// Một entry trong log lịch sử ghim/bỏ ghim — render thành "system message"
/// (chip ở giữa timeline). Snapshot `messagePreview` đảm bảo event vẫn đọc
/// được khi tin gốc đã bị xoá hoặc edit sau khi log.
enum PinEventAction { pin, unpin }

class PinEventEntry {
  final String id;
  final PinEventAction action;
  final String actorId;
  final String messageId;
  final String messagePreview;
  final int ts;

  const PinEventEntry({
    required this.id,
    required this.action,
    required this.actorId,
    required this.messageId,
    required this.messagePreview,
    required this.ts,
  });

  factory PinEventEntry.fromJson(Map<String, dynamic> json) {
    final raw = json['action'] as String;
    return PinEventEntry(
      id: json['id'] as String,
      action: raw == 'unpin' ? PinEventAction.unpin : PinEventAction.pin,
      actorId: json['actorId'] as String,
      messageId: json['messageId'] as String,
      messagePreview: json['messagePreview'] as String? ?? '',
      ts: (json['ts'] as num).toInt(),
    );
  }

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(ts);

  /// Bản sao không còn trích đoạn — dùng khi tin gốc bị thu hồi: server đã xoá
  /// trích đoạn trong DB, chip đang hiển thị cũng không được giữ nội dung đó.
  /// Chip hiện nhãn dự phòng khi trích đoạn rỗng.
  PinEventEntry withoutPreview() => PinEventEntry(
    id: id,
    action: action,
    actorId: actorId,
    messageId: messageId,
    messagePreview: '',
    ts: ts,
  );
}
