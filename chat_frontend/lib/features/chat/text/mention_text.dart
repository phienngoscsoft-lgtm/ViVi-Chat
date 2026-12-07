import '../../../data/models/room.dart' show RoomMember;
import '../../../core/l10n/current_l10n.dart';

final _mentionPattern = RegExp(r'<@([a-zA-Z0-9_-]+)>');

/// Nhãn thay cho lượt nhắc tới người không tra được trong danh sách thành viên
/// (đã rời nhóm, chưa nạp xong). Dùng chung với span mention trong bong bóng để
/// một tin nhắn không hiện hai kiểu tên khác nhau ở hai chỗ.
String get unknownMentionName => currentL10n().unknownUser;

/// Dịch tham chiếu `<@userId>` trong văn bản thành `@Tên` để hiển thị ở nơi
/// KHÔNG dựng span được — dòng xem trước trong danh sách hội thoại, thông báo.
///
/// Tên lấy từ [members], vốn là danh sách server đã áp tên gợi nhớ của chính
/// người xem; nhờ vậy dòng xem trước hiện đúng cái tên người dùng tự đặt thay vì
/// tên hiển thị toàn cục mà server dịch sẵn trong `previewText`.
///
/// Trả về null khi không dịch được trọn vẹn (thiếu người trong [members]) —
/// caller nên lùi về `previewText` của server thay vì hiện "@Người dùng".
String? resolveMentionsWithMembers(String text, List<RoomMember> members) {
  if (!text.contains('<@')) return text;
  if (members.isEmpty) return null;

  final nameById = {for (final m in members) m.userId: m.displayName};
  var resolvedEverything = true;
  final resolved = text.replaceAllMapped(_mentionPattern, (match) {
    final name = nameById[match.group(1)];
    if (name == null) {
      resolvedEverything = false;
      return match.group(0)!;
    }
    return '@$name';
  });
  return resolvedEverything ? resolved : null;
}

/// Dịch MỌI `<@userId>` thành `@Tên` cho những chỗ chỉ vẽ được văn bản thuần —
/// khung "đang trả lời" trên ô soạn tin.
///
/// Khác [resolveMentionsWithMembers], hàm này không bao giờ để lọt `<@userId>`
/// thô ra màn hình: người không tra được thành `@[unknownMentionName]`, giống
/// hệt cách bong bóng tin nhắn vẽ span mention. Ở đó không có `previewText` của
/// server để lùi về nên "dịch một phần" vẫn tốt hơn là hiện id.
String resolveMentionsToPlainText(String text, List<RoomMember> members) {
  if (!text.contains('<@')) return text;

  final nameById = {for (final m in members) m.userId: m.displayName};
  return text.replaceAllMapped(
    _mentionPattern,
    (match) => '@${nameById[match.group(1)] ?? unknownMentionName}',
  );
}
