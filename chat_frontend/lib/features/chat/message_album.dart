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
/// Đã thu hồi hay là tin chuyển tiếp thì cần khung riêng để hiện nhãn — gộp vào
/// lưới là mất các dấu hiệu đó.
///
/// Gửi nhiều ảnh cùng một lời nhắn (hoặc trong lúc trả lời một tin) thì ảnh
/// **mở đầu** cụm mang lời nhắn và trích dẫn. Như Zalo, phần đó hiện thành một
/// bong bóng chữ riêng ngay TRÊN lưới (xem [albumNeedsHeader]). Ảnh như vậy vì
/// thế luôn mở ra một cụm mới, không bao giờ nhập vào cụm đứng trước.

/// Số ảnh tối thiểu để tạo album. Một ảnh lẻ vẫn là bong bóng ảnh bình thường.
const int kAlbumMinImages = 2;

/// Số ô tối đa vẽ trong lưới; phần dư hiện dưới dạng "+N" trên ô cuối, chạm
/// vào mở trình xem ảnh (nơi lướt được hết).
const int kAlbumMaxVisibleImages = 12;

/// Khoảng cách thời gian tối đa giữa hai ảnh liền nhau trong cùng album —
/// bằng khoảng gộp cụm tin nhắn của khung chat.
const Duration kAlbumGap = Duration(minutes: 3);

/// Tin này có mở đầu được một album không — ảnh thuần hoặc ảnh kèm lời nhắn.
bool canStartAlbum(ChatMessage message) =>
    message.contentType == 'image' &&
    message.attachment != null &&
    !message.isRecalled &&
    !message.isForwarded &&
    // Ảnh đang gửi vào lưới luôn (ô tự vẽ bản xem trước trên máy) để khối ảnh
    // không đổi hình khi gửi xong. Ảnh gửi LỖI đứng riêng: nó cần nút Gửi lại /
    // Xoá của chính nó.
    message.status != MessageStatus.failed;

/// Tin này có nối tiếp được vào một album đã mở không: như [canStartAlbum]
/// nhưng phải là ảnh thuần, vì cụm chỉ hiện được lời nhắn của ảnh mở đầu.
bool canContinueAlbum(ChatMessage message) =>
    canStartAlbum(message) && !albumNeedsHeader(message);

/// Cụm mở đầu bằng ảnh [first] có cần bong bóng chữ phía trên lưới không.
bool albumNeedsHeader(ChatMessage first) =>
    first.text.trim().isNotEmpty || first.replyTo != null;

/// [next] có nối được vào album đang chứa [previous] không.
bool canJoinAlbum(ChatMessage previous, ChatMessage next) {
  if (!canStartAlbum(previous) || !canContinueAlbum(next)) return false;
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
