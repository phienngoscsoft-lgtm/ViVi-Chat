import 'package:flutter/foundation.dart';

/// Bộ lọc người dùng có thể áp dụng trên tab "Tin nhắn" của global search.
///
/// Mọi field đều optional → bộ lọc "rỗng" nghĩa là không lọc gì. Khi gửi lên
/// backend, field null bị omit khỏi query string → server áp dụng default.
@immutable
class MessageSearchFilter {
  /// Lọc theo người gửi. `null` nghĩa là "tất cả mọi người".
  final String? senderId;

  /// Hiển thị label trên chip "Người gửi" khi đã có filter. Lưu kèm trong
  /// state để không phải lookup ngược từ id → tên mỗi lần render.
  final String? senderDisplayName;

  /// Khoảng thời gian [from, to). Cả 2 phải set cùng hoặc cùng null.
  final DateTime? from;
  final DateTime? to;

  const MessageSearchFilter({
    this.senderId,
    this.senderDisplayName,
    this.from,
    this.to,
  });

  static const empty = MessageSearchFilter();

  bool get hasSender => senderId != null;
  bool get hasDateRange => from != null && to != null;
  bool get isEmpty => !hasSender && !hasDateRange;

  MessageSearchFilter copyWithSender(String? id, String? name) =>
      MessageSearchFilter(
        senderId: id,
        senderDisplayName: name,
        from: from,
        to: to,
      );

  MessageSearchFilter copyWithDateRange(DateTime? from, DateTime? to) =>
      MessageSearchFilter(
        senderId: senderId,
        senderDisplayName: senderDisplayName,
        from: from,
        to: to,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MessageSearchFilter &&
          other.senderId == senderId &&
          other.from == from &&
          other.to == to);

  @override
  int get hashCode => Object.hash(senderId, from, to);
}
