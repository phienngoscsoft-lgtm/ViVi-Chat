import 'avatar.dart';

/// Feature 014 — Model nhóm chat (group room).
///
/// Khớp `RoomDtos.RoomDto` của backend (varchar id format "c_..." cho room,
/// "u_..." cho user). `myRole` = "admin" | "member" theo enum DB chữ thường.
///
/// Feature 015 — field [avatar] thay cho `avatarUrl` cũ: 4 size URL render-ready
/// hoặc `null` nếu nhóm chưa có avatar.
class Room {
  final String id;
  final String? name;
  final Avatar? avatar;
  final int memberCount;
  final String? createdBy;
  final DateTime createdAt;
  final String myRole;

  const Room({
    required this.id,
    required this.name,
    required this.avatar,
    required this.memberCount,
    required this.createdBy,
    required this.createdAt,
    required this.myRole,
  });

  bool get isAdmin => myRole == 'admin';

  factory Room.fromJson(Map<String, dynamic> json) {
    return Room(
      id: json['id'] as String,
      name: json['name'] as String?,
      avatar: Avatar.fromJsonOrNull(json['avatar']),
      memberCount: (json['memberCount'] as num).toInt(),
      createdBy: json['createdBy'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      myRole: (json['myRole'] as String?) ?? 'member',
    );
  }

  Room copyWith({Avatar? avatar, bool clearAvatar = false, String? name}) =>
      Room(
        id: id,
        name: name ?? this.name,
        avatar: clearAvatar ? null : (avatar ?? this.avatar),
        memberCount: memberCount,
        createdBy: createdBy,
        createdAt: createdAt,
        myRole: myRole,
      );
}

/// Item trong danh sách `GET /api/rooms/{id}/members`.
class RoomMember {
  final String userId;
  final String username;
  final String displayName;
  final Avatar? avatar;
  final String role;
  final DateTime joinedAt;
  final String? lastReadMessageId;
  final int? lastReadMessageTs;

  /// `false` khi tài khoản đã bị quản trị viên khoá. Mặc định `true` để dữ liệu
  /// cũ trong cache (lưu trước khi server trả field này) không bỗng dưng hiện
  /// nhãn "Đã khoá" cho cả nhóm.
  final bool active;

  const RoomMember({
    required this.userId,
    required this.username,
    required this.displayName,
    required this.avatar,
    required this.role,
    required this.joinedAt,
    this.lastReadMessageId,
    this.lastReadMessageTs,
    this.active = true,
  });

  bool get isAdmin => role == 'admin';

  factory RoomMember.fromJson(Map<String, dynamic> json) {
    return RoomMember(
      userId: json['userId'] as String,
      username: json['username'] as String,
      displayName: json['displayName'] as String,
      avatar: Avatar.fromJsonOrNull(json['avatar']),
      role: (json['role'] as String?) ?? 'member',
      joinedAt: DateTime.parse(json['joinedAt'] as String),
      lastReadMessageId: json['lastReadMessageId'] as String?,
      lastReadMessageTs: (json['lastReadMessageTs'] as num?)?.toInt(),
      active: json['active'] as bool? ?? true,
    );
  }
}
