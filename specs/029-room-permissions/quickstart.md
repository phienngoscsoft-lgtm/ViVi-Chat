# Quickstart — Kiểm thử tay feature 029

**Feature**: 029-room-permissions | **Date**: 2026-08-02

Hướng dẫn chạy thử đủ bảy cờ. Cần **hai tài khoản** và tốt nhất là **hai thiết bị** (hoặc một trình duyệt thường + một cửa sổ ẩn danh) vì phần lớn hành vi chỉ quan sát được từ phía thành viên thường.

## Chuẩn bị

```bash
make up             # postgres + centrifugo + redis
make backend        # :8080 — Flyway tự chạy V49
make frontend       # chrome
```

Kiểm tra migration đã chạy:

```bash
docker compose -f docker-compose.dev.yml exec postgres \
  psql -U chat -d chat -c "SELECT * FROM room_settings LIMIT 3;"
```

Nhóm tạo trước khi cập nhật phải có hàng với `allow_member_edit_profile = false` và sáu cột còn lại `true`. Nếu bảng rỗng trong khi đã có nhóm, backfill đã lỗi — nhưng ứng dụng vẫn phải chạy đúng (đọc khoan dung), nên hãy kiểm cả hai.

## Kịch bản 1 — Khoá nhóm (FR-013, FR-013a)

1. Tài khoản A (trưởng nhóm) mở nhóm → **Quản lý nhóm** → tắt **Gửi tin nhắn**.
2. Tài khoản B (thành viên thường) đang mở nhóm sẵn: ô soạn tin phải vô hiệu **trong vòng 5 giây**, kèm lý do tại chỗ, không cần bấm gì.
3. Nội dung B đang gõ dở phải còn nguyên trong ô, không bị xoá.
4. B thả cảm xúc lên một tin nhắn → **vẫn thành công**. Đây là chỗ dễ làm sai nhất.
5. Nếu nhóm có bình chọn đang mở, B bỏ phiếu → **vẫn thành công**.
6. Hàng tin phải xuất hiện một thông báo hệ thống về việc nhóm bị khoá.
7. A gửi tin → thành công (quản trị viên không bị chặn).
8. Bật lại cờ → B gửi được ngay, không cần tải lại trang.

**Kiểm tra hàng rào server** (bắt buộc — ẩn nút không phải bảo mật):

```bash
# Khoá nhóm bằng tài khoản A, rồi gửi tin bằng token của B
curl -X POST http://localhost:8080/api/rooms/{roomId}/messages \
  -H "Authorization: Bearer {TOKEN_CUA_B}" \
  -H "Content-Type: application/json" \
  -d '{"text":"lọt được không"}'
# Phải trả 403 PERMISSION_DENIED, KHÔNG phải 200
```

## Kịch bản 2 — Bốn quyền tạo nội dung (FR-009 → FR-012)

Với mỗi cờ (`Thay đổi tên & ảnh`, `Ghim`, `Tạo ghi chú/nhắc hẹn`, `Tạo bình chọn`):

1. A tắt cờ → lối vào tương ứng biến mất khỏi giao diện của B.
2. B gọi thẳng API bằng curl → 403 kèm message tiếng Việt nói rõ hành động nào bị chặn.
3. A vẫn làm được hành động đó.
4. Nội dung đã tạo/đã ghim từ trước **còn nguyên**, không bị gỡ (FR-014).
5. B vẫn sửa/xoá được nội dung do chính B tạo trước đó (FR-015) — kiểm riêng với ghi chú và bình chọn.

Chỗ hay bị bỏ sót: **ảnh nhóm** đi qua endpoint riêng (`POST /api/rooms/{id}/avatar`), không phải `PUT /api/rooms/{id}`. Phải thử cả hai.

## Kịch bản 3 — Nhãn trưởng/phó nhóm (FR-016, FR-017)

1. Bật **Đánh dấu tin nhắn từ trưởng/phó nhóm**.
2. A gửi tin → nhãn "Trưởng nhóm" hiện trên bong bóng, thấy được từ máy của B.
3. Nâng B lên phó nhóm, B gửi tin → nhãn "Phó nhóm".
4. Xem lại các tin B gửi **trước khi** được nâng → cũng mang nhãn phó nhóm (nhãn theo vai trò hiện tại, đúng thiết kế).
5. Tắt cờ → mọi nhãn biến mất trên cả hai máy, kể cả tin cũ.

## Kịch bản 4 — Giới hạn lịch sử (FR-018 → FR-020a)

Chuẩn bị: nhóm đã có sẵn tin nhắn, ít nhất một ghi chú, một bình chọn, một nhắc hẹn, và một tin đã ghim.

1. A tắt **Cho phép thành viên mới đọc tin nhắn gần nhất**.
2. A thêm tài khoản C vào nhóm.
3. Từ máy của C, kiểm **tất cả** các lối sau — mỗi lối là một chỗ từng để lọt:

   | Lối | Kỳ vọng |
   |---|---|
   | Cuộn ngược hàng tin | Dừng ở mốc C tham gia, không thấy tin cũ hơn |
   | Tìm kiếm trong hội thoại | Không ra tin cũ |
   | Danh sách ghim | Không thấy tin ghim tạo trước mốc |
   | Trích dẫn trả lời | Tin trả lời một tin cũ không lộ nội dung tin cũ |
   | Bản xem trước ở danh sách hội thoại | Không lộ tin cũ |
   | Bảng ghi chú | Không thấy ghi chú tạo trước mốc |
   | Bảng bình chọn / nhắc hẹn | Không thấy mục tạo trước mốc |

4. Tài khoản B (vào nhóm từ lâu) vẫn thấy đầy đủ như cũ.
5. A bật lại cờ → C thấy toàn bộ lịch sử ngay (đánh giá tại thời điểm đọc, FR-019).
6. Cho C rời nhóm rồi thêm lại, tắt cờ → C chỉ thấy từ lần tham gia **gần nhất**.

## Kịch bản 5 — Quyền sửa cấu hình và bị hạ quyền (FR-006, FR-024)

1. B là thành viên thường → không thấy nút **Quản lý nhóm**; gọi thẳng `PUT .../settings` bằng curl → 403.
2. Nâng B lên phó nhóm → B đổi được cấu hình (QĐ-1).
3. Trong lúc B đang mở màn Quản lý nhóm, A hạ B xuống thành viên thường. B gạt một cờ → bị từ chối, màn hình rời khỏi trạng thái chỉnh sửa được.

## Kịch bản 6 — Ba mục ngoài phạm vi (FR-025)

Mở màn Quản lý nhóm: **Chế độ phê duyệt thành viên mới**, **Cho phép dùng link tham gia nhóm**, **Chặn khỏi nhóm** phải ở trạng thái vô hiệu, có dấu hiệu "sắp có", và chạm vào không xảy ra gì. Đặc biệt: chúng không được trông như đang bật hay đang tắt.

## Kịch bản 7 — Cuộc trò chuyện 1-1 không đổi (FR-004)

Mở một DM: gửi tin, ghim, tạo ghi chú, tạo bình chọn — mọi thứ hoạt động y như trước, không có màn Quản lý nhóm, không có nhãn vai trò.

```bash
curl http://localhost:8080/api/rooms/{dmConversationId}/settings \
  -H "Authorization: Bearer {TOKEN}"
# Phải trả 404, không phải 200 với bộ mặc định
```

## Chạy test tự động

```bash
make backend-test    # hoặc: cd chat-backend && ./mvnw test
make frontend-test   # hoặc: cd chat_frontend && flutter test
```
