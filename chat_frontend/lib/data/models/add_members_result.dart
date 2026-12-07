import 'room.dart';

/// Feature 037 — Kết quả `POST /api/rooms/{id}/member-additions`.
///
/// Người thêm không biết trước người được chọn sẽ vào thẳng hay phải chờ duyệt
/// — server quyết theo vai trò người thêm và cờ phê duyệt của nhóm.
class AddMembersResult {
  /// Người đã vào thẳng nhóm.
  final List<RoomMember> added;

  /// Người đang chờ trưởng/phó nhóm duyệt (gồm cả người đã chờ từ trước).
  final List<String> pendingUserIds;

  /// Người không thêm được. Server cố ý không nêu lý do (bị chặn, tài khoản
  /// khoá) để thành viên thường không dò ra được danh sách chặn.
  final List<String> skippedUserIds;

  const AddMembersResult({
    this.added = const [],
    this.pendingUserIds = const [],
    this.skippedUserIds = const [],
  });

  factory AddMembersResult.fromJson(Map<String, dynamic> json) {
    List<String> ids(String key) =>
        (json[key] as List<dynamic>? ?? const []).cast<String>();
    return AddMembersResult(
      added: (json['added'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>()
          .map(RoomMember.fromJson)
          .toList(),
      pendingUserIds: ids('pendingUserIds'),
      skippedUserIds: ids('skippedUserIds'),
    );
  }
}
