/// Nhãn hiện cạnh tên người gửi trong bong bóng tin nhắn nhóm.
///
/// Hai loại nhãn dùng chung một chỗ đứng: vai trò quản trị (Feature 029) và dấu
/// hiệu người gửi đã rời nhóm. Tách khỏi `chat_screen.dart` vì luật này phụ
/// thuộc ba nguồn dữ liệu về đích ở ba thời điểm khác nhau — dễ sai lặng lẽ.
library;

import '../../../core/l10n/current_l10n.dart';

String get roomOwnerLabel => currentL10n().groupOwner;
String get roomDeputyLabel => currentL10n().groupAdmin;
String get roomFormerMemberLabel => currentL10n().leftRoomToast;

/// Nhãn cần vẽ cạnh tên người gửi.
///
/// [isFormerMember] để bong bóng vẽ nhãn ở tông trung tính thay vì tông quản
/// trị — đây là thông tin trạng thái, không phải chức danh.
class RoomSenderBadge {
  const RoomSenderBadge(this.label, {this.isFormerMember = false});

  final String label;
  final bool isFormerMember;

  @override
  bool operator ==(Object other) =>
      other is RoomSenderBadge &&
      other.label == label &&
      other.isFormerMember == isFormerMember;

  @override
  int get hashCode => Object.hash(label, isFormerMember);
}

/// Nhãn cho người gửi một tin nhắn nhóm, hoặc `null` khi không vẽ nhãn nào.
///
/// [ownerId] là `createdBy` của nhóm. Khi nó chưa về (`null`) thì KHÔNG đoán
/// chức danh: gọi nhầm trưởng nhóm là "Phó nhóm" tệ hơn là tạm chưa hiện nhãn.
///
/// [currentRole] là vai trò người gửi ĐANG giữ, lấy từ danh sách thành viên —
/// nguồn này được làm mới realtime khi ai đó được phong hay bị hạ. [roleWhenSent]
/// là vai trò đính trong chính tin nhắn, đóng băng từ lúc tải lịch sử; nó chỉ
/// dùng trong lúc danh sách thành viên chưa về ([membersLoaded] = false).
///
/// Người đã rời nhóm nhận nhãn "Đã rời nhóm", không phải chức danh cũ: chức
/// danh là thuộc tính của thành viên hiện tại. Nhãn này không chịu ảnh hưởng
/// của [highlightAdminMessages] — cờ đó nói về việc đánh dấu tin quản trị viên,
/// còn đây là lý do người đọc không tìm thấy người gửi trong danh sách nhóm.
RoomSenderBadge? roomSenderBadgeFor({
  required String senderId,
  required String? currentRole,
  required String? roleWhenSent,
  required bool membersLoaded,
  required String? ownerId,
  required bool highlightAdminMessages,
}) {
  if (membersLoaded && currentRole == null) {
    return RoomSenderBadge(roomFormerMemberLabel, isFormerMember: true);
  }
  if (!highlightAdminMessages) return null;
  if (ownerId == null) return null;
  final role = membersLoaded ? currentRole : (currentRole ?? roleWhenSent);
  if (role != 'admin') return null;
  return RoomSenderBadge(
    senderId == ownerId ? roomOwnerLabel : roomDeputyLabel,
  );
}
