import '../../data/models/message.dart';

/// Quy tắc gộp cụm tin nhắn kiểu Zalo: nhiều tin liên tiếp của cùng một người
/// dính thành một cụm — chỉ tin đầu cụm mang tên + ảnh đại diện người gửi, chỉ
/// tin cuối cụm mang giờ.
///
/// Tách khỏi `chat_screen.dart` để quy tắc này kiểm chứng được mà không phải
/// dựng cả màn hình chat.

/// Tin hệ thống ("Nhóm đã được tạo", "{X} đã thêm {Y}") không thuộc cụm của ai.
///
/// Backend đặt `sender_id` của chúng bằng người gây ra biến cố, nên tính như
/// tin thường thì tin đầu tiên người đó gửi ngay sau biến cố bị coi là nằm
/// giữa cụm — mất cả tên lẫn ảnh đại diện. Về hiển thị chúng là dải pill giữa
/// khung, không phải bong bóng của ai.
bool breaksCluster(ChatMessage message) => message.contentType == 'system';

/// True khi [next] nối tiếp được vào cụm mà [previous] đang mở.
///
/// [gap] là khoảng lặng đủ dài để tách hai cụm dù cùng người gửi.
bool belongsToSameCluster(
  ChatMessage previous,
  ChatMessage next,
  Duration gap,
) {
  if (breaksCluster(previous) || breaksCluster(next)) return false;
  if (previous.from != next.from) return false;
  if (!_isSameDay(previous.dateTime, next.dateTime)) return false;
  return next.dateTime.difference(previous.dateTime).abs() <= gap;
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
