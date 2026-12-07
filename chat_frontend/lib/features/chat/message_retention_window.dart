/// Cửa sổ trượt cho danh sách tin nhắn giữ trong RAM của một hội thoại.
///
/// Mỗi lần cuộn lên, ChatScreen nạp thêm một trang lịch sử và giữ luôn trong
/// bộ nhớ. Không có trần thì một hội thoại mở lâu, cuộn ngược nhiều chục trang
/// sẽ tích luỹ hàng nghìn tin cùng GlobalKey của chúng — mỗi GlobalKey neo một
/// Element nên phần này không được thu hồi.
///
/// Cắt phần cũ nhất là an toàn khi người dùng đang ở đáy: với `ListView`
/// reverse=true, tin cũ nằm ở phía `maxScrollExtent`, xa khung nhìn, nên cắt
/// chỉ làm extent ngắn lại chứ không đẩy nội dung đang xem. Cuộn lên lại thì
/// trang vừa cắt được nạp lại từ server.
library;

/// Số tin giữ lại sau mỗi lượt cắt. 400 ≈ 8 trang lịch sử (mỗi trang 50).
const int kMaxRetainedMessages = 400;

/// Phải vượt trần thêm ngần này mới cắt. Khoảng đệm này khiến việc cắt xảy ra
/// theo lô thay vì kích hoạt lại ở từng tin mới tới khi đang đứng đúng trần.
const int kMessageTrimSlack = 100;

/// Khoảng cách tối đa tính từ đáy (pixel) còn được coi là "đang ở đáy".
/// Trùng ngưỡng hiện nút "cuộn xuống cuối" của ChatScreen.
const double kMessageTrimBottomThreshold = 300;

/// Quyết định cắt bao nhiêu tin CŨ NHẤT khỏi danh sách đang giữ.
///
/// Trả 0 nghĩa là chưa cắt gì. Các điều kiện chặn ([isAtBottom],
/// [hasPendingAnchor]) cố ý dựa trên trạng thái người dùng chứ không chỉ số
/// lượng: cắt trong lúc họ đang đọc lịch sử cũ sẽ giật màn hình, còn cắt khi
/// đang có mốc chờ (vạch chưa đọc, tin đang nhảy tới) sẽ làm mốc biến mất.
int planMessageTrimCount({
  required int loadedCount,
  required bool isAtBottom,
  required bool hasPendingAnchor,
  int maxRetained = kMaxRetainedMessages,
  int slack = kMessageTrimSlack,
}) {
  if (!isAtBottom || hasPendingAnchor) return 0;
  if (loadedCount <= maxRetained + slack) return 0;
  return loadedCount - maxRetained;
}
