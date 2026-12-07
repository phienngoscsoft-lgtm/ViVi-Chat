import '../../../data/models/message.dart';

/// Thứ tự hiển thị tin trong khung chat (feature 033, FR-028).
///
/// Tin chưa được server xác nhận (đang gửi / gửi lỗi) luôn nằm SAU mọi tin đã
/// xác nhận: giờ của nó là giờ trên máy lúc soạn, còn vị trí thật do server
/// quyết định lúc nhận — xếp theo giờ máy sẽ làm tin chờ chen lên giữa các tin
/// người khác gửi trong lúc mất mạng, rồi nhảy xuống khi gửi xong.
int compareTimelineOrder(ChatMessage a, ChatMessage b) {
  final aConfirmed = a.status == MessageStatus.sent;
  final bConfirmed = b.status == MessageStatus.sent;
  if (aConfirmed != bConfirmed) return aConfirmed ? -1 : 1;

  final byTime = a.ts.compareTo(b.ts);
  if (byTime != 0) return byTime;
  return (a.clientMessageId ?? a.id).compareTo(b.clientMessageId ?? b.id);
}
