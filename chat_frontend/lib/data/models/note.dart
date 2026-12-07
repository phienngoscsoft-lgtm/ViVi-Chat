import 'avatar.dart';

/// Feature 027 — ghi chú của hội thoại, mirror `NoteDtos.NoteView` backend.
///
/// Ghi chú là thực thể riêng, không phải tin nhắn — nên không có reaction,
/// reply hay thu hồi.
class Note {
  const Note({
    required this.id,
    required this.conversationId,
    required this.creatorId,
    required this.creatorDisplayName,
    this.creatorAvatar,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    required this.edited,
    this.pinned = false,
  });

  final String id;
  final String conversationId;
  final String creatorId;
  final String creatorDisplayName;

  /// Avatar tác giả — null khi chưa đặt avatar hoặc tài khoản đã bị xoá.
  final Avatar? creatorAvatar;

  final String content;
  final int createdAt;
  final int updatedAt;

  /// Đã sửa sau khi tạo — hiển thị nhãn "đã chỉnh sửa" cạnh thời điểm.
  final bool edited;

  /// Ghim lên đầu bảng tin hội thoại. Độc lập với ghim tin nhắn: ghi chú đã
  /// ghim không xuất hiện ở băng ghim đầu khung chat.
  final bool pinned;

  factory Note.fromJson(Map<String, dynamic> json) => Note(
    id: json['id'] as String,
    conversationId: (json['conversationId'] as String?) ?? '',
    creatorId: (json['creatorId'] as String?) ?? '',
    creatorDisplayName: (json['creatorDisplayName'] as String?) ?? '',
    creatorAvatar: Avatar.fromJsonOrNull(json['creatorAvatar']),
    content: (json['content'] as String?) ?? '',
    createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    edited: json['edited'] as bool? ?? false,
    pinned: json['pinned'] as bool? ?? false,
  );
}
