import 'avatar.dart';

/// Feature 037 — Một yêu cầu tham gia nhóm đang chờ trưởng/phó nhóm duyệt.
/// Item trong danh sách `GET /api/rooms/{id}/join-requests`.
class RoomJoinRequest {
  final String userId;
  final String username;
  final String displayName;
  final Avatar? avatar;

  /// `false` khi tài khoản đã bị khoá — chỉ còn từ chối được, không duyệt được.
  final bool accountActive;

  /// Null khi tài khoản người đề xuất đã bị xoá hẳn.
  final String? requestedById;
  final String? requestedByName;
  final DateTime requestedAt;

  const RoomJoinRequest({
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatar,
    required this.accountActive,
    this.requestedById,
    this.requestedByName,
    required this.requestedAt,
  });

  factory RoomJoinRequest.fromJson(Map<String, dynamic> json) {
    return RoomJoinRequest(
      userId: json['userId'] as String,
      username: (json['username'] as String?) ?? '',
      displayName: (json['displayName'] as String?) ?? '',
      avatar: Avatar.fromJsonOrNull(json['avatar']),
      accountActive: json['accountActive'] as bool? ?? true,
      requestedById: json['requestedById'] as String?,
      requestedByName: json['requestedByName'] as String?,
      requestedAt: DateTime.parse(json['requestedAt'] as String),
    );
  }
}
