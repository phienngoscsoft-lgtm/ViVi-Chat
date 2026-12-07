# Quickstart: My Documents đợt 2 — dung lượng, lưu tạm và dọn dẹp

**Feature**: 031-my-documents-storage | **Date**: 2026-08-02

## Chạy môi trường

```bash
make up
```

```bash
make backend
```

```bash
make frontend
```

Cần MinIO chạy (mọi thứ ở đợt này xoay quanh tệp) và Centrifugo đã nạp namespace `chat` như đợt 1 — kênh kho `chat:self:<userId>` không đổi.

## Chạy test

```bash
cd chat-backend && ./mvnw test
```

```bash
cd chat_frontend && flutter test
```

## Cấu hình

Bốn biến mới, tất cả có mặc định nên chạy được ngay mà không cần đặt gì:

| Biến | Mặc định | Ý nghĩa |
|---|---|---|
| `APP_MY_DOCUMENTS_QUOTA_MB` | `5120` | Hạn mức mỗi người dùng (5GB — nâng từ 100MB ngày 2026-08-10) |
| `APP_MY_DOCUMENTS_WARN_PERCENT` | `80` | Ngưỡng bắt đầu cảnh báo gần đầy |
| `APP_MY_DOCUMENTS_TEMPORARY_TTL_DAYS` | `30` | Thời hạn của nội dung lưu tạm |
| `APP_MY_DOCUMENTS_EXPIRY_CRON` | `0 0 3 * * *` | Lịch dọn nội dung hết hạn (sau hai GC job có sẵn) |

**Mẹo kiểm thử**: hạ hạn mức xuống 1MB để chạm trần trong vài lượt lưu, thay vì phải nạp đủ 5GB:

```bash
APP_MY_DOCUMENTS_QUOTA_MB=1 make backend
```

Hạ hạn mức **không** đổi diện của nội dung đã có và không xoá gì (FR-016) — đây cũng là một kịch bản kiểm thử ở mục 6 bên dưới.

## Kịch bản kiểm thử tay

Cần hai thiết bị (hoặc một trình duyệt + một app) đăng nhập **cùng một tài khoản**, và ít nhất một hội thoại 1-1 có sẵn ảnh/tệp để thử đường "lưu từ hội thoại khác".

### 1. Dung lượng hiển thị đúng (FR-001 → FR-006, SC-001)

1. Kho trống → mở màn dung lượng. Kỳ vọng: đã dùng 0, hiện hạn mức đang áp dụng.
2. Gửi thẳng vào kho một ảnh, một video, một tệp và một tin nhắn thoại, ghi lại kích thước từng cái.
3. Mở lại màn dung lượng. Kỳ vọng: tổng khớp **chính xác** tổng bốn tệp; phân rã theo loại cộng lại đúng bằng tổng.
4. Gửi thêm một dòng chữ và một liên kết. Kỳ vọng: dung lượng **không đổi** — văn bản không tính.

### 2. Một tệp chỉ tính một lần (FR-002)

1. Từ hội thoại 1-1, lưu một ảnh vào kho. Ghi lại mức đã dùng.
2. Lưu **đúng ảnh đó** thêm lần nữa.
3. Kỳ vọng: kho có hai mục nhưng mức đã dùng **không tăng**.

### 3. Dọn dẹp (FR-017 → FR-025, SC-003)

1. Mở màn dọn dẹp từ trong kho. Kỳ vọng: mục lớn nhất nằm trên cùng, mỗi dòng hiện kích thước.
2. Chạm một mục → xem trước được nội dung ngay tại màn, không phải rời đi.
3. Với một mục lưu từ hội thoại khác → chọn "về tin nhắn gốc". Kỳ vọng: mở đúng hội thoại, đúng tin.
4. Thu hồi tin gốc đó ở hội thoại kia, quay lại kho → chọn "về tin nhắn gốc". Kỳ vọng: báo nguồn không còn, **mục trong kho vẫn nguyên**.
5. Chọn 3–5 mục → xoá. Kỳ vọng: có một bước xác nhận nêu số mục và dung lượng sẽ giải phóng.
6. Sau khi xoá: mục biến mất khỏi **mọi tab** của kho, và mức đã dùng giảm đúng bằng tổng đã xoá.

### 4. Tệp dùng chung không bị vạ lây (FR-015, FR-024, SC-006) — **kịch bản quan trọng nhất**

1. Ở hội thoại 1-1, gửi một ảnh. Lưu ảnh đó vào kho.
2. Vào màn dọn dẹp, xoá mục ảnh trong kho.
3. Kỳ vọng: quay lại hội thoại 1-1 → **ảnh vẫn xem và tải được bình thường**.
4. Bây giờ xoá luôn tin ở hội thoại 1-1, đợi job dọn chạy. Khi không còn tin nào tham chiếu thì tệp mới thật sự biến mất khỏi MinIO.

### 5. Vượt trần thành lưu tạm (FR-009 → FR-014, SC-004, SC-005)

1. Chạy backend với `APP_MY_DOCUMENTS_QUOTA_MB=1`.
2. Lưu vài tệp cho tới khi màn dung lượng báo đã vượt trần.
3. Lưu thêm một tệp nữa. Kỳ vọng: **thao tác thành công**, tệp vào kho với nhãn lưu tạm kèm "còn 30 ngày".
4. Trên mục lưu tạm → chọn "giữ dài hạn". Kỳ vọng: bị từ chối vì kho không còn chỗ, kèm gợi ý dọn bớt.
5. Xoá bớt vài mục lớn cho kho dưới trần → thử "giữ dài hạn" lại. Kỳ vọng: thành công, nhãn hết hạn biến mất, mức đã dùng tăng lên tương ứng.
6. Ép hết hạn: sửa `expires_at` của một mục lưu tạm về quá khứ trong DB, rồi kích job (chỉnh cron về gần hoặc gọi trực tiếp trong test). Kỳ vọng: mục biến mất khỏi kho, dung lượng giải phóng.

### 6. Đổi hạn mức không phá dữ liệu (FR-016)

1. Kho đang có nội dung ở diện dài hạn.
2. Khởi động lại backend với `APP_MY_DOCUMENTS_QUOTA_MB` nhỏ hơn mức đang dùng.
3. Kỳ vọng: kho hiện trạng thái đã vượt trần, nhưng **không mục nào đổi diện**, **không mục nào bị xoá**. Chỉ nội dung lưu **mới** kể từ đó là lưu tạm.

### 7. Đồng bộ đa thiết bị (FR-026, SC-007)

1. Mở kho trên cả hai thiết bị.
2. Xoá vài mục ở thiết bị A.
3. Kỳ vọng: thiết bị B gỡ đúng các mục đó và cập nhật thanh dung lượng trong vòng ~3 giây, không cần tải lại.

### 8. Kho vẫn im lặng (FR-027, SC-008)

Lặp lại các thao tác ở mục 3 và 5 với ứng dụng ở nền trên **cả bốn nền tảng** (Android, iOS, web, desktop).

Kỳ vọng: **không có** thông báo đẩy nào, không badge nào tăng. Đây là bốn đường vẽ thông báo khác nhau nên phải kiểm đủ bốn — cùng lý do đợt 1 bắt buộc mục này.
