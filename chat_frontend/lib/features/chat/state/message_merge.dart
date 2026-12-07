import '../../../data/models/message.dart';

/// Gộp tin nhắn vừa nhận (từ máy chủ, hoặc realtime) vào danh sách đang hiển thị.
///
/// Khung chat vẽ ngay từ cache đĩa để không nhấp nháy, rồi mới gọi máy chủ. Bản
/// từ máy chủ vì thế phải **thay thế** bản cache khi trùng id: nội dung tin đổi
/// được theo thời gian (tên trong lượt nhắc `<@userId>` được dịch lại theo hồ sơ
/// hiện tại, tin bị thu hồi, trích dẫn cập nhật). Bỏ qua bản mới như trước thì
/// cache cũ sống mãi trong phiên — tin cũ giữ tên cũ còn tin mới hiện tên mới,
/// nên nhìn như lúc được lúc không.
///
/// Ngoại lệ là tin đang gửi dở: nó chưa tồn tại ở máy chủ, đè lên là mất trạng
/// thái gửi/lỗi mà người dùng đang nhìn.
/// [replaceExisting] = false khi nguồn tin CHỈ dùng để bổ sung tin còn thiếu và
/// bản thân nó nghèo dữ liệu hơn lịch sử. Danh sách tin ghim là đúng trường hợp
/// đó: payload ghim không mang vai trò người gửi và không lọc trích dẫn nằm
/// ngoài phần lịch sử người xem được phép thấy, nên để nó đè lên bản lịch sử sẽ
/// làm mất nhãn vai trò và làm lộ lại trích dẫn đã bị che.
void mergeIncomingMessages({
  required List<ChatMessage> current,
  required Set<String> seenIds,
  required Iterable<ChatMessage> incoming,
  bool replaceExisting = true,
}) {
  for (final message in incoming) {
    final clientId = message.clientMessageId;
    if (clientId != null && clientId.isNotEmpty) {
      final optimisticIndex = current.indexWhere(
        (existing) =>
            existing.id == clientId || existing.clientMessageId == clientId,
      );
      if (optimisticIndex != -1) {
        // Khớp clientMessageId không có nghĩa là còn tin lạc quan: tin mình gửi
        // vẫn giữ clientMessageId sau khi đã có bản lịch sử đầy đủ. Nguồn phụ
        // chỉ được thay tin lạc quan, không được đè bản lịch sử đó.
        final existing = current[optimisticIndex];
        final isConfirmedCopy =
            existing.id == message.id && existing.status == MessageStatus.sent;
        if (replaceExisting || !isConfirmedCopy) {
          current[optimisticIndex] = message.copyWith(
            status: MessageStatus.sent,
          );
        }
        seenIds.add(message.id);
        continue;
      }
    }

    if (seenIds.add(message.id)) {
      current.add(message.copyWith(status: MessageStatus.sent));
      continue;
    }

    if (!replaceExisting) continue;

    final index = current.indexWhere((existing) => existing.id == message.id);
    if (index == -1) continue;
    if (current[index].status != MessageStatus.sent) continue;
    current[index] = message.copyWith(status: MessageStatus.sent);
  }
}
