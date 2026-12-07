# Quickstart: Màn chi tiết bình chọn

**Feature**: 026-room-poll | **Ngày**: 2026-07-29

## Chạy môi trường

```bash
make up          # centrifugo + redis + postgres
make backend     # :8080
make frontend    # flutter run -d chrome
```

Cần **ít nhất 3 tài khoản** để kiểm tra có ý nghĩa (nhóm phương án, thứ tự, nhóm "Chưa bình chọn"). Mở thêm cửa sổ ẩn danh hoặc thiết bị thật cho tài khoản thứ hai/ba.

## Chạy test

```bash
cd chat-backend && ./mvnw test -Dtest=PollControllerIT
cd chat_frontend && flutter test test/features/chat/widgets/poll_detail_sheet_test.dart
cd chat_frontend && flutter test test/features/chat/widgets/message_bubble_poll_test.dart
```

## Kịch bản smoke thủ công

Chuẩn bị: một nhóm có 4 thành viên (A, B, C, D). A tạo bình chọn "Đi đâu ăn trưa?" với 4 phương án.

| # | Thao tác | Kỳ vọng | FR |
|---|---|---|---|
| 1 | A, B, C bỏ phiếu cho 3 phương án khác nhau; D chưa bỏ | Bubble hiện ảnh đại diện **thật** của từng người dưới phương án tương ứng — không còn biểu tượng người chung chung nào | FR-013, SC-004 |
| 2 | A chạm vào hàng ảnh đại diện dưới một phương án | Màn chi tiết mở **tức thì** (không có vòng quay chờ mạng), cuộn sẵn tới nhóm phương án đó; **phiếu của A không đổi** | FR-001, FR-001a, FR-001b, SC-001, SC-002 |
| 3 | Quan sát thứ tự nhóm | Phương án nhiều phiếu nhất trên cùng; phương án 0 phiếu không xuất hiện | FR-003, FR-005 |
| 4 | Cuộn xuống cuối | Nhóm "Chưa bình chọn (1)" chứa D, khác biệt thị giác rõ so với nhóm phương án | FR-017, FR-019 |
| 5 | Trong lúc A đang mở lớp phủ, D bỏ phiếu ở máy khác | Lớp phủ của A tự cập nhật < 3s: D chuyển từ "Chưa bình chọn" sang nhóm phương án; nhóm "Chưa bình chọn" biến mất | FR-009, FR-018, SC-003 |
| 6 | A chạm nút quay lại | Về khung chat / tầng bình chọn, không thoát hẳn ngoài ý muốn | FR-008 |
| 7 | A mở lại lớp phủ hai lần liên tiếp | Thứ tự nhóm và thứ tự người **giống hệt nhau** cả hai lần | FR-007a, SC-005 |
| 8 | A tìm chính mình trong danh sách | Hiện "Bạn", đứng đầu nhóm | FR-007, FR-007b |
| 9 | Xoá D khỏi nhóm sau khi D đã bỏ phiếu | D vẫn hiện trong nhóm phương án với nhãn "Người dùng đã rời nhóm"; số ở tiêu đề nhóm không đổi; D **không** xuất hiện ở "Chưa bình chọn" | FR-015, FR-015a, FR-015b |
| 10 | Tạo bình chọn mới, chưa ai bỏ phiếu, chạm dòng "Chưa có ai bình chọn" | Lớp phủ mở, hiện trạng thái rỗng + nhóm "Chưa bình chọn" đủ 4 người | FR-001c, FR-012 |
| 11 | Tạo bình chọn cho phép **chọn nhiều**, 3 người bỏ tổng 7 lượt | Đầu màn chi tiết nêu rõ "3 người · 7 lượt chọn"; một người xuất hiện ở nhiều nhóm | FR-011 |
| 12 | Thu hẹp cửa sổ trình duyệt xuống kích thước điện thoại | Lớp phủ chuyển từ hộp thoại giữa màn sang trượt từ đáy | FR-020 |
| 13 | Lặp bước 2 trong hội thoại **1-1** (DM) | Tên và ảnh của người kia hiển thị đúng, không phải id thô | R3 |
| 14 | Thử chạm vào tiêu đề nhóm trong màn chi tiết | Không có gì xảy ra — màn chi tiết chỉ đọc | FR-021 |
| 15 | Chèn thẳng vào cơ sở dữ liệu ~200 phiếu cho một bình chọn (xem đoạn SQL dưới), mở màn chi tiết và cuộn hết lên xuống vài lượt | Mở không đọng, cuộn không giật thấy được bằng mắt, không có vệt tràn bố cục vàng-đen | SC-006 |

## Tạo dữ liệu tải cho bước 15

Không cần 200 tài khoản thật — chèn thẳng phiếu vào cơ sở dữ liệu. Đổi hai biến cho khớp bình chọn đang thử:

```sql
-- Đổi :poll_id và :option_id thành giá trị thật (lấy từ log backend hoặc bảng polls)
INSERT INTO users (id, username, display_name, password_hash, created_at)
SELECT 'load-' || i, 'load' || i, 'Người thử ' || i, 'x', now()
FROM generate_series(1, 200) AS i
ON CONFLICT DO NOTHING;

INSERT INTO poll_votes (poll_id, option_id, user_id, created_at)
SELECT :poll_id, :option_id, 'load-' || i, now() + (i || ' ms')::interval
FROM generate_series(1, 200) AS i
ON CONFLICT DO NOTHING;
```

`created_at` tăng dần theo `i` để thứ tự hiển thị tất định — đúng như hợp đồng ở [poll-voter-order.md](contracts/poll-voter-order.md).

Sau khi đo xong, dọn: `DELETE FROM users WHERE id LIKE 'load-%';` (phiếu tự xoá theo `ON DELETE CASCADE`).

Lưu ý: 200 người này **không** thuộc nhóm, nên họ chỉ xuất hiện với nhãn "Người dùng đã rời nhóm" — vẫn đúng mục đích đo tải hiển thị, và tiện thể kiểm luôn FR-015 ở quy mô lớn.

## Bẫy khi kiểm tra

- **Bước 2 là bước quan trọng nhất.** Nếu chạm hàng ảnh đại diện mà phiếu bị đổi thì tính năng làm hỏng dữ liệu thật, không chỉ hỏng giao diện. Kiểm tra lại số phiếu trước và sau khi chạm.
- **Bước 7** phải mở lại **sau khi** đã có người khác bỏ phiếu ở giữa — đó mới là lúc thứ tự không tất định lộ ra.
- **Bước 9** cần xoá thành viên từ tài khoản chủ nhóm, và kiểm tra ở máy của A (không phải máy D).
- Emoji cờ vùng lãnh thổ (🏴 England) hiển thị sai trên Windows là **giới hạn đã biết**, không phải lỗi của feature này — xem [research.md](research.md) R10.
