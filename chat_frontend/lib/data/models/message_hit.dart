import 'user_summary.dart';

/// Một kết quả khớp khi global search tin nhắn. Backend cắt sẵn snippet ≤ 200 ký
/// tự, nên UI chỉ cần highlight + ellipsis 1-2 dòng.
class MessageHit {
  final String messageId;
  final String conversationId;
  final UserSummary peer;
  final String senderId;
  final String senderDisplayName;
  final bool senderIsMe;
  final String snippet;
  final int ts;

  const MessageHit({
    required this.messageId,
    required this.conversationId,
    required this.peer,
    required this.senderId,
    required this.senderDisplayName,
    required this.senderIsMe,
    required this.snippet,
    required this.ts,
  });

  factory MessageHit.fromJson(Map<String, dynamic> json) => MessageHit(
    messageId: json['messageId'] as String? ?? '',
    conversationId: json['conversationId'] as String? ?? '',
    peer: UserSummary.fromJson(json['peer'] as Map<String, dynamic>? ?? {}),
    senderId: json['senderId'] as String? ?? '',
    senderDisplayName: json['senderDisplayName'] as String? ?? '',
    senderIsMe: json['senderIsMe'] as bool? ?? false,
    snippet: json['snippet'] as String? ?? '',
    ts: (json['ts'] as num?)?.toInt() ?? 0,
  );

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(ts);
}
