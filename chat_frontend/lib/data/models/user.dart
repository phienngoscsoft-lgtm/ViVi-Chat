import 'avatar.dart';
import 'profile_cover.dart';

/// Vai trò hệ thống của tài khoản. Backend là nguồn chân lý (cột `users.role`);
/// giá trị lạ được coi như [user] để client cũ không vô tình mở khoá chức năng.
enum UserRole {
  user,
  admin;

  static UserRole fromJson(Object? raw) =>
      raw == 'ADMIN' ? UserRole.admin : UserRole.user;

  String toJson() => this == UserRole.admin ? 'ADMIN' : 'USER';
}

/// User entity public-facing. Feature 015: bổ sung field [avatar].
/// V62: bổ sung [role] và [active] (tài khoản bị admin khoá thì `active = false`).
/// V82: bổ sung [cover] — ảnh bìa hồ sơ.
class AppUser {
  final String id;
  final String username;
  final String displayName;
  final Avatar? avatar;
  final ProfileCover? cover;
  final String? department;
  final String? jobTitle;
  final String? workEmail;
  final UserRole role;
  final bool active;

  /// `true` khi mật khẩu hiện tại do admin đặt hộ — app chặn ở màn đổi mật khẩu
  /// cho tới khi người dùng tự đặt lại. Backend cũng chặn API nên đây chỉ là lớp
  /// hiển thị.
  final bool mustChangePassword;

  const AppUser({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatar,
    this.cover,
    this.department,
    this.jobTitle,
    this.workEmail,
    this.role = UserRole.user,
    this.active = true,
    this.mustChangePassword = false,
  });

  bool get isAdmin => role == UserRole.admin;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: json['id'] as String,
    username: json['username'] as String,
    displayName: (json['displayName'] ?? json['username']) as String,
    avatar: Avatar.fromJsonOrNull(json['avatar']),
    cover: ProfileCover.fromJsonOrNull(json['cover']),
    department: json['department'] as String?,
    jobTitle: json['jobTitle'] as String?,
    workEmail: json['workEmail'] as String?,
    role: UserRole.fromJson(json['role']),
    active: json['active'] as bool? ?? true,
    mustChangePassword: json['mustChangePassword'] as bool? ?? false,
  );

  AppUser copyWith({
    Avatar? avatar,
    bool clearAvatar = false,
    ProfileCover? cover,
    bool clearCover = false,
    String? displayName,
    String? department,
    String? jobTitle,
    String? workEmail,
    UserRole? role,
    bool? active,
    bool? mustChangePassword,
  }) => AppUser(
    id: id,
    username: username,
    displayName: displayName ?? this.displayName,
    avatar: clearAvatar ? null : (avatar ?? this.avatar),
    cover: clearCover ? null : (cover ?? this.cover),
    department: department ?? this.department,
    jobTitle: jobTitle ?? this.jobTitle,
    workEmail: workEmail ?? this.workEmail,
    role: role ?? this.role,
    active: active ?? this.active,
    mustChangePassword: mustChangePassword ?? this.mustChangePassword,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'displayName': displayName,
    'avatar': avatar?.toJson(),
    'cover': cover?.toJson(),
    'department': department,
    'jobTitle': jobTitle,
    'workEmail': workEmail,
    'role': role.toJson(),
    'active': active,
    'mustChangePassword': mustChangePassword,
  };
}
