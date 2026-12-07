# Quickstart — 033 Gửi tin nhắn tin cậy

## Chạy test

```bash
cd chat-backend && ./mvnw test -Dtest='MessageIdempotencyIT,DmControllerIT,RoomMessageControllerIT'
```

```bash
cd chat_frontend && flutter test test/features/chat/outbox test/data/outbox test/features/chat/state/message_timeline_order_test.dart
```

Baseline frontend đang đỏ sẵn (~77 test không liên quan, xem memory) — so theo danh sách test đỏ trước/sau, không so tổng.

## Kiểm tay (smoke)

Chuẩn bị: 2 tài khoản A, B; A dùng máy/trình duyệt có thể tắt mạng (DevTools → Network → Offline, hoặc chế độ máy bay).

| # | Kịch bản | Kỳ vọng |
|---|----------|---------|
| 1 | A tắt mạng, gửi "1", "2", "3" cho B; bật mạng | 3 tin hiện ngay "Đang gửi…", không có toast lỗi; ≤ 5s sau khi có mạng cả 3 thành đã gửi; B nhận đúng 1-2-3, không trùng |
| 2 | A tắt mạng, gửi 1 tin, **tắt hẳn app**; mở lại khi vẫn offline, rồi bật mạng | Tin vẫn "Đang gửi…" sau khi mở lại; có mạng thì tự gửi |
| 3 | Trong nhóm, B chặn quyền gửi của A (hoặc xoá A khỏi nhóm); A gửi tin | Tin thành "Gửi lỗi" kèm lý do ngay, không tự thử lại |
| 4 | Chạm tin lỗi ở #3 | Hiện Gửi lại / Xoá; Xoá → tin biến mất, mở lại hội thoại không thấy |
| 5 | Nhóm: A trả lời một tin và @nhắc B lúc offline → để thành lỗi (quá hạn giả lập hoặc chặn quyền rồi mở lại) → Gửi lại | Tin tới nơi có trích dẫn + nhắc tên B |
| 6 | A offline, gửi 2 ảnh + 1 tin chữ; bật mạng | 2 bong bóng ảnh hiện ngay với ảnh xem trước + vòng tiến trình; B nhận ảnh1, ảnh2, chữ đúng thứ tự |
| 7 | A gửi tệp, tắt mạng giữa lúc upload | Bong bóng giữ nguyên; có mạng lại tự upload lại và gửi |
| 8 | A offline gửi tin, trong lúc đó B gửi "X" | Phía A: "X" hiện phía trên tin đang chờ; sau khi gửi xong tin A xếp dưới "X" — giống phía B |
| 9 | A có tin đang chờ rồi đăng xuất, đăng nhập tài khoản C trên cùng máy | Không tin nào của A được gửi dưới tên C |
| 10 | Web: A offline gửi ảnh, tải lại trang, bật mạng | Ảnh vẫn gửi được (IndexedDB giữ bytes); nếu trình duyệt không giữ → "Gửi lỗi", Gửi lại báo cần chọn lại tệp |
| 11 | Mạng rất chậm (DevTools "Slow 3G"): A gửi 1 tin, request bị timeout rồi tự gửi lại | B chỉ nhận 1 tin, 1 thông báo đẩy |

## Giới hạn đợt này

- Tin nhắn thoại: phần upload bản ghi âm vẫn do composer làm; chỉ phần gửi tin đi qua hàng đợi.
- Chuyển tiếp, chia sẻ vào app, gửi từ kho, tạo bình chọn/nhắc hẹn/ghi chú: không đi qua hàng đợi.
- App đóng hẳn không tự gửi — gửi ở lần mở kế tiếp.
- Dòng xem trước danh sách hội thoại không hiện dấu đang gửi / lỗi.
