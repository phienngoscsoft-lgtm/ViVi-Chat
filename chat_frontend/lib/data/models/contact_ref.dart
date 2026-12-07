/// Feature 012 — Snapshot info user trong card danh thiếp. Mirror shape của
/// `DmDtos.ContactRef` backend. Lưu chỉ public info (KHÔNG email/phone).
class ContactRef {
  final String userId;
  final String username;
  final String displayName;
  final String? avatarUrl;

  const ContactRef({
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatarUrl,
  });

  factory ContactRef.fromJson(Map<String, dynamic> json) => ContactRef(
    userId: json['userId'] as String,
    username: json['username'] as String,
    displayName: json['displayName'] as String,
    avatarUrl: json['avatarUrl'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'username': username,
    'displayName': displayName,
    if (avatarUrl != null) 'avatarUrl': avatarUrl,
  };
}
