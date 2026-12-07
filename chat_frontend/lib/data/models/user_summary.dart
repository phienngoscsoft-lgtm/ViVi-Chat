import 'avatar.dart';

class UserSummary {
  final String id;
  final String username;
  final String displayName;
  final Avatar? avatar;

  /// `false` khi tài khoản đã bị quản trị viên khoá: họ không nhận được tin nhắn
  /// mới nữa nên khung soạn tin phải khoá lại. Mặc định `true` cho những nguồn
  /// dữ liệu chưa mang field này (cache cũ, payload realtime).
  final bool active;

  const UserSummary({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatar,
    this.active = true,
  });

  factory UserSummary.fromJson(Map<String, dynamic> json) => UserSummary(
    id: json['id'] as String? ?? '',
    username: json['username'] as String? ?? '',
    displayName: json['displayName'] as String? ?? '',
    avatar: Avatar.fromJsonOrNull(json['avatar']),
    active: json['active'] as bool? ?? true,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UserSummary &&
          other.id == id &&
          other.username == username &&
          other.displayName == displayName &&
          other.avatar == avatar &&
          other.active == active);

  @override
  int get hashCode => Object.hash(id, username, displayName, avatar, active);

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'displayName': displayName,
    if (avatar != null) 'avatar': avatar!.toJson(),
    'active': active,
  };
}
