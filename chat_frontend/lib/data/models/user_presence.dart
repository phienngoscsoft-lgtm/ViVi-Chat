/// Feature 036 — Trạng thái hoạt động của một người dùng, do máy chủ quyết định.
///
/// Máy khách KHÔNG tự suy trạng thái này từ tín hiệu realtime của riêng nó nữa:
/// mỗi máy nhận một tập tín hiệu khác nhau nên hai máy cùng nhìn một người có
/// thể cho hai kết quả trái ngược. Đây chính là lỗi mà feature 036 sửa.
class UserPresence {
  const UserPresence({required this.online, this.lastActiveAt});

  /// Chưa hỏi được máy chủ, hoặc máy chủ nói không có dữ liệu.
  static const unknown = UserPresence(online: false);

  final bool online;

  /// Mốc theo giờ MÁY CHỦ. null = chưa từng ghi nhận, hoặc người hỏi không có
  /// quan hệ hội thoại — backend cố ý không phân biệt hai trường hợp này.
  final DateTime? lastActiveAt;

  factory UserPresence.fromJson(Map<String, dynamic> json) {
    final rawLastActive = json['lastActiveAt'] as String?;
    return UserPresence(
      online: json['online'] as bool? ?? false,
      lastActiveAt: rawLastActive == null
          ? null
          : DateTime.tryParse(rawLastActive)?.toUtc(),
    );
  }

  // Riverpod select() so sánh bằng giá trị để quyết định có rebuild hay không.
  // Thiếu == ở đây thì mỗi lần hỏi lại sẽ rebuild cả danh sách hội thoại dù
  // trạng thái không đổi.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserPresence &&
          other.online == online &&
          other.lastActiveAt == lastActiveAt;

  @override
  int get hashCode => Object.hash(online, lastActiveAt);

  @override
  String toString() =>
      'UserPresence(online: $online, lastActiveAt: $lastActiveAt)';
}

/// Kết quả một lần hỏi trạng thái theo lô.
class PresenceSnapshot {
  const PresenceSnapshot({
    required this.presenceByUserId,
    required this.serverTime,
  });

  final Map<String, UserPresence> presenceByUserId;

  /// Giờ máy chủ lúc trả lời — dùng để bù lệch đồng hồ thiết bị khi tính
  /// "Truy cập N phút trước". Đồng hồ máy sai vài phút là chuyện thường.
  final DateTime serverTime;
}
