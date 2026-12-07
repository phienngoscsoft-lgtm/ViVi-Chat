import '../../data/models/message.dart';

/// Quy tắc gộp nhiều ảnh gửi liên tiếp thành một **album** (khối lưới) kiểu
/// Zalo.
///
/// Mỗi ảnh gửi đi là MỘT tin nhắn riêng (một tin — một attachment), nên việc
/// gom là chuyện của tầng hiển thị: các tin ảnh nằm liền nhau, cùng người gửi,
/// cùng ngày và cách nhau không quá [kAlbumGap] thì vẽ chung một lưới thay vì
/// xếp thành từng bong bóng rời. Nhờ vậy một lượt gửi 8 ảnh không còn chiếm
/// trọn màn hình.
///
/// Chỉ gộp những tin **thuần ảnh**: có lời nhắn kèm, đã thu hồi, là tin chuyển
/// tiếp hay tin trả lời đều cần khung riêng để hiện caption / nhãn / trích dẫn
/// — gộp vào lưới là mất các dấu hiệu đó.

/// Số ảnh tối thiểu để tạo album. Một ảnh lẻ vẫn là bong bóng ảnh bình thường.
const int kAlbumMinImages = 2;

/// Số ô tối đa vẽ trong lưới; phần dư hiện dưới dạng "+N" trên ô cuối, chạm
/// vào mở trình xem ảnh (nơi lướt được hết).
const int kAlbumMaxVisibleImages = 9;

/// Khoảng cách thời gian tối đa giữa hai ảnh liền nhau trong cùng album —
/// bằng khoảng gộp cụm tin nhắn của khung chat.
const Duration kAlbumGap = Duration(minutes: 3);

/// Tin này có đủ điều kiện làm một ô trong album không.
bool isAlbumImage(ChatMessage message) =>
    message.contentType == 'image' &&
    message.attachment != null &&
    !message.isRecalled &&
    !message.isForwarded &&
    message.replyTo == null &&
    message.text.trim().isEmpty &&
    // Tin chưa lên server (đang gửi / gửi lỗi) cần xem trước tệp cục bộ và nút
    // Gửi lại / Xoá của riêng nó — ô lưới album chỉ vẽ được ảnh đã có URL.
    message.status == MessageStatus.sent;

/// [next] có nối được vào album đang chứa [previous] không.
bool canJoinAlbum(ChatMessage previous, ChatMessage next) {
  if (!isAlbumImage(previous) || !isAlbumImage(next)) return false;
  if (previous.from != next.from) return false;
  final prevTime = previous.dateTime;
  final nextTime = next.dateTime;
  if (prevTime.year != nextTime.year ||
      prevTime.month != nextTime.month ||
      prevTime.day != nextTime.day) {
    return false;
  }
  return nextTime.difference(prevTime).abs() <= kAlbumGap;
}
