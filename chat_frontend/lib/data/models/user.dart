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

/// Nơi giữ mật khẩu của tài khoản (V83, feature 041). Giá trị lạ hoặc thiếu
/// (backend cũ) được coi như [local] — chỉ dùng để ẩn/hiện thao tác mật khẩu.
enum AuthSource {
  local,
  ldap;

  static AuthSource fromJson(Object? raw) =>
      raw == 'LDAP' ? AuthSource.ldap : AuthSource.local;

  String toJson() => this == AuthSource.ldap ? 'LDAP' : 'LOCAL';
}

/// User entity public-facing. Feature 015: bổ sung field [avatar].
/// V62: bổ sung [role] và [active] (tài khoản bị admin khoá thì `active = false`).
/// V82: bổ sung [cover] — ảnh bìa hồ sơ.
/// V83: bổ sung [authSource] — tài khoản LDAP không đổi/đặt lại mật khẩu trong app.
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

  final AuthSource authSource;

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
    this.authSource = AuthSource.local,
  });

  bool get isAdmin => role == UserRole.admin;

  /// Mật khẩu do danh bạ công ty quản lý — ẩn mọi thao tác đổi/đặt lại mật khẩu.
  bool get isLdapAccount => authSource == AuthSource.ldap;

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
    authSource: AuthSource.fromJson(json['authSource']),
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
    authSource: authSource,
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
    'authSource': authSource.toJson(),
  };
}
