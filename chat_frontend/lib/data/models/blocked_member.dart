import 'avatar.dart';

/// Item trong danh sách `GET /api/rooms/{id}/blocked-members`.
class BlockedMember {
  final String userId;
  final String username;
  final String displayName;
  final Avatar? avatar;
  final String blockedBy;
  final String blockedByName;
  final DateTime blockedAt;

  const BlockedMember({
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatar,
    required this.blockedBy,
    required this.blockedByName,
    required this.blockedAt,
  });

  factory BlockedMember.fromJson(Map<String, dynamic> json) {
    return BlockedMember(
      userId: json['userId'] as String,
      username: json['username'] as String,
      displayName: json['displayName'] as String,
      avatar: Avatar.fromJsonOrNull(json['avatar']),
      blockedBy: json['blockedBy'] as String,
      blockedByName: json['blockedByName'] as String,
      blockedAt: DateTime.parse(json['blockedAt'] as String),
    );
  }
}
