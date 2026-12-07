# Quickstart — 040 Định dạng văn bản tin nhắn

Cách chạy và kiểm tính năng sau khi làm xong. Chuẩn bị: hai tài khoản A và B. Có thêm máy cài bản cũ (APK/IPA 1.0.2 hoặc 1.0.4) thì càng tốt.

## 1. Chạy

```bash
make up
```

```bash
make backend
```

```bash
make frontend
```

Không có migration mới. Cấu hình tuỳ chọn trong `application.yml`:

```yaml
app:
  message-format:
    max-spans: 500
    max-list-lines: 500
```

## 2. Test tự động

```bash
make backend-test
```

```bash
cd chat_frontend && flutter test --no-pub test/features/chat/text/ test/data/models/
```

So số test đỏ với danh sách đỏ sẵn (memory `known-failing-frontend-tests`), không so tổng.

## 3. Kiểm API bằng curl

Gửi tin có định dạng tới B (thay `$TOKEN_A`, `$B_ID`):

```bash
curl -s -X POST localhost:8080/api/chat/dm/$B_ID/messages -H "Authorization: Bearer $TOKEN_A" -H 'Content-Type: application/json' -d '{"text":"Họp gấp\n• Báo cáo","format":{"v":1,"spans":[{"s":0,"e":7,"b":true,"color":"red"}],"lists":[{"line":1,"type":"bullet","level":1}]}}'
```

Kỳ vọng: 200, payload có `format` y như gửi.

Định dạng sai bị bỏ âm thầm (màu lạ, vị trí vượt chuỗi):

```bash
curl -s -X POST localhost:8080/api/chat/dm/$B_ID/messages -H "Authorization: Bearer $TOKEN_A" -H 'Content-Type: application/json' -d '{"text":"abc","format":{"v":1,"spans":[{"s":0,"e":99,"b":true},{"s":0,"e":3,"color":"pink"}]}}'
```

Kỳ vọng: 200. Tin lưu với chữ "abc"; `format` là null, hoặc không còn đoạn nào.

## 4. Kiểm tay (theo User Story)

| # | Thao tác | Kỳ vọng | FR/SC |
|---|----------|---------|-------|
| 1 | Máy tính: `Cmd/Ctrl+Shift+X`, `Cmd/Ctrl+B`, gõ chữ | Thanh mở, chữ đậm ngay trong ô soạn | FR-001, FR-005 |
| 2 | Bôi đen rồi bấm B, I, U, S, code | Chỉ vùng chọn đổi. Bấm lại thì bỏ | FR-004 |
| 3 | Gõ `*xin chào*`, rồi `Cmd/Ctrl+Z` | Tự đổi đậm. Hoàn tác trả lại dấu thô, gửi đi người nhận thấy `*xin chào*` | FR-007, FR-022 |
| 4 | Gõ Telex "Thoongr baos" có bật đậm | Chữ ghép đúng "Thông báo" và vẫn đậm | QĐ-01 |
| 5 | Danh sách đánh số 3 mục, Tab ở mục 2, Enter ở mục trống | Số tự đánh, cấp 2 lùi vào, Enter ở mục trống thì thoát | FR-010, FR-011 |
| 6 | Cỡ "Rất lớn" + màu Đỏ, xem ở giao diện tối, bong bóng của mình và người khác | Đọc rõ | FR-008, FR-009 |
| 7 | "Xoá định dạng" trên đoạn nhiều kiểu trong danh sách | Mất kiểu, còn chữ, còn danh sách | FR-012 |
| 8 | Hoàn tác/làm lại 50 bước | Lùi/tiến đủ, kể cả định dạng | FR-013 |
| 9 | Phóng to ô soạn, soạn dài, gửi | Ô soạn to, danh sách tin vẫn cuộn, gửi xong thu lại | FR-014 |
| 10 | Tin định dạng có @mention + link | Mention tô màu, bấm được, có thông báo nhắc. Link bấm được, có xem trước | FR-017 |
| 11 | Gửi ảnh kèm chú thích có đậm | Chú thích hiện đậm ở người nhận | FR-018 |
| 12 | Máy B dùng bản 1.0.2 / 1.0.4 nhận tin ở bước 5–6 | Đủ chữ, có "•"/"1.", không ký tự lạ | FR-026, SC-002 |
| 13 | Mở hội thoại có tin cũ `*Họp* lúc _9h_` | Hiện y như trước | FR-024, SC-003 |
| 14 | Danh sách hội thoại, thông báo đẩy, trả lời, banner ghim, tin đã lưu | Chữ thuần, không mã | FR-027, SC-007 |
| 15 | Tìm "xin chào" với tin có "xin" đậm và "chào" nghiêng | Ra tin | FR-029, SC-008 |
| 16 | Chuyển tiếp tin ở bước 6 | Giữ nguyên định dạng | FR-030 |
| 17 | "Sao chép" tin có danh sách, dán vào Notes | "• …" mỗi mục một dòng | FR-031 |
| 18 | Soạn dở có định dạng, đổi hội thoại, quay lại | Nháp còn nguyên | FR-016 |
| 19 | Tắt mạng, gửi tin định dạng, tắt app, mở lại, bật mạng | Tin đi ra đủ định dạng | FR-016 |
| 20 | Điện thoại: "Aa" | Hàng công cụ cuộn ngang đủ nút, không có phóng to | FR-006 |
| 21 | Hội thoại 400 tin định dạng dày, cuộn nhanh trên Oppo | Không giật hơn hội thoại chữ thường quá 10% | SC-006 |

## 5. Thứ tự triển khai lên VPS

1. Deploy backend trước (không migration). Kiểm curl ở mục 3.
2. Phát hành app sau. App mới gửi tới server cũ vẫn ra chữ, chỉ mất định dạng (research QĐ-14).
