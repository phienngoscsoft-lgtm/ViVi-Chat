# Data Model: My Documents — kho lưu trữ cá nhân

**Feature**: 030-my-documents | **Date**: 2026-08-02

## Tổng quan thay đổi

| Bảng | Thay đổi | Migration |
|---|---|---|
| `conversations` | **Không đổi schema** — chỉ dùng thêm một giá trị mới cho cột `type` | không |
| `conversation_members` | Không đổi | không |
| `messages` | Không đổi | không |
| `attachments` | Thêm `storage_class` + `expires_at` | `V50__attachment_storage_class.sql` |

Toàn bộ năng lực đợt 1 chạy trên schema hiện có. Migration duy nhất phục vụ đợt 2, đưa vào sớm vì lý do đã nêu ở [research.md](research.md) R5.

---

## 1. Kho cá nhân — dùng lại `conversations`

Không có bảng mới. Kho là một dòng trong `conversations` với:

| Cột | Giá trị với kho | Ghi chú |
|---|---|---|
| `type` | `'self'` | Giá trị thứ ba, cạnh `'dm'` và `'room'`. Cột đang là `varchar(8)` nên `'self'` vừa khít — **không cần ALTER**. |
| `dm_key` | `'self:<userId>'` | Tận dụng ràng buộc `UNIQUE` sẵn có làm khoá "mỗi người đúng một kho" (FR-001). |
| `name` | `NULL` | Tên hiển thị "My Documents" do client quyết định, không lưu DB — tránh dữ liệu chết khi đổi nhãn. |
| `created_by` | `userId` chủ kho | |
| `avatar_base_key`, `avatar_mime` | `NULL` | Biểu tượng kho do client vẽ, giống cách DM lấy avatar đối phương. |
| `client_room_id` | `NULL` | |
| `deleted_at` | Luôn `NULL` | Kho không xoá được (FR-004). |

**Thành viên**: đúng một dòng trong `conversation_members` trỏ tới chủ kho. Giữ nguyên bảng để mọi truy vấn hiện có (danh sách hội thoại, kiểm quyền đọc tin, kho lưu trữ theo hội thoại) chạy được mà không cần nhánh riêng.

### Bất biến

1. **INV-01**: Với mỗi `userId` tồn tại tối đa một `conversations` có `type='self'`. Đảm bảo bởi `UNIQUE(dm_key)` với khoá `self:<userId>` — không phụ thuộc vào tầng ứng dụng.
2. **INV-02**: Hội thoại `type='self'` luôn có đúng một thành viên, chính là `created_by`.
3. **INV-03**: `unread_count` do server trả về cho kho luôn bằng 0 (FR-006), bất kể trạng thái đọc thực tế trong DB.
4. **INV-04**: Không sự kiện push nào được phát sinh từ tin thuộc hội thoại `type='self'` (FR-007).
5. **INV-05**: `deleted_at` của hội thoại `type='self'` không bao giờ được set (FR-004).

---

## 2. Mục đã lưu — dùng lại `messages`

Không có bảng mới. Mỗi mục trong kho là một `messages` với `conversation_id` trỏ tới kho.

Với mục sinh ra từ thao tác "Lưu vào My Documents":

| Cột | Giá trị |
|---|---|
| `sender_id` | Chủ kho (người thực hiện lưu), **không phải** người gửi tin gốc |
| `content_type`, `text`, và các cột tham chiếu nội dung | Sao chép nguyên từ tin gốc |
| `forwarded_from_message_id` | Id tin gốc — giữ dấu vết nguồn, phục vụ "nhảy về tin gốc" ở đợt 2 |
| `created_at` | Thời điểm lưu, **không phải** thời điểm tin gốc được gửi |

### Bất biến

6. **INV-06**: Bản sao trong kho trỏ tới **cùng** `attachment_id` với tin gốc — không tạo object mới trên MinIO (FR-010).
7. **INV-07**: Xoá hoặc thu hồi tin gốc không được đụng tới bản sao trong kho (FR-009). `forwarded_from_message_id` chỉ là dấu vết, không phải khoá ngoại ràng buộc vòng đời.
8. **INV-08**: Attachment đã gắn tin (`status = 'ATTACHED'`) nằm ngoài diện dọn của `AttachmentGcJob` — job chỉ quét `status = 'PENDING'`. Bất biến này đã đúng sẵn; nhiệm vụ của feature là **khoá nó lại bằng test**, không phải sửa job.

---

## 3. `attachments` — hai cột mới (phục vụ đợt 2)

> **Cập nhật (feature 031)**: hai cột dưới đây đã bị **gỡ** ở `V53`. Diện lưu trữ
> chuyển sang bảng `my_document_items` vì chỗ đặt này va với INV-06 ngay phía
> trên: bản sao trong kho dùng **chung** attachment với tin gốc, nên đánh nhãn
> hết hạn ở đây sẽ xoá mất tệp của tin nhắn ngoài kho. Xem
> [031 research.md](../031-my-documents-storage/research.md) R1. Phần còn lại
> của mục này giữ nguyên để đọc lại được mạch quyết định của đợt 1.

```sql
-- V50__attachment_storage_class.sql
ALTER TABLE attachments
    ADD COLUMN storage_class varchar(16) NOT NULL DEFAULT 'PERMANENT'
        CHECK (storage_class IN ('PERMANENT', 'TEMPORARY')),
    ADD COLUMN expires_at    timestamptz;
```

| Cột | Ý nghĩa |
|---|---|
| `storage_class` | `PERMANENT` — giữ dài hạn, tính vào dung lượng đã dùng. `TEMPORARY` — giữ tạm, không tính vào dung lượng, sẽ bị dọn khi hết hạn (đợt 2). |
| `expires_at` | Mốc hết hạn, chỉ có giá trị khi `storage_class = 'TEMPORARY'`. |

### Bất biến

9. **INV-09**: `expires_at IS NOT NULL` khi và chỉ khi `storage_class = 'TEMPORARY'`. Đợt 1 chưa ràng buộc ở DB vì chưa có luồng nào sinh `TEMPORARY`; đợt 2 sẽ thêm CHECK constraint cùng lúc với luồng ghi.
10. **INV-10**: Dữ liệu cũ nhận `PERMANENT` qua `DEFAULT` — không backfill, không đoán.
11. **INV-11**: Đợt 1 mọi attachment mới đều là `PERMANENT`. Ngưỡng kích thước và thời hạn nằm trong `AppProperties` nhưng **chưa được đọc** ở đợt này.

---

## 4. Phân loại nội dung cho các tab

Không có cột mới. Tab nào hiện mục nào được suy ra từ `content_type` của `messages`, đúng như bốn endpoint kho lưu trữ đang làm:

| Tab | Nguồn |
|---|---|
| All | Đường đọc lịch sử tin nhắn của hội thoại |
| Photos | `GET /api/conversations/{id}/media` |
| Files | `GET /api/conversations/{id}/files` |
| Links | `GET /api/conversations/{id}/links` |
| Texts | `GET /api/conversations/{id}/texts` — **mới** |

`Texts` trả các tin `content_type = 'text'` **không** kèm link preview (tin có link đã thuộc tab Links), sắp xếp mới nhất trước, phân trang theo cùng quy ước với ba endpoint kia.

---

## 5. Quan hệ với các thực thể đang có

| Thực thể | Quan hệ | Ghi chú |
|---|---|---|
| `message_bookmarks` | Song song, không giao nhau | FR-024 — không migrate, không gộp. Một tin có thể vừa được bookmark vừa được lưu vào kho; hai thứ độc lập. |
| `user_tags` / thẻ phân loại | Kho không nhận thẻ ở đợt 1 | Tránh chồng lấn khái niệm trước khi có bộ sưu tập. |
| `message_pins`, `polls`, `appointments`, cuộc gọi, `reactions` | Không khả dụng trong kho ở đợt 1 | FR-027 — chặn ở backend, ẩn lối vào ở frontend. |
| `user_message_hidden` ("xoá ở phía tôi") | Áp dụng bình thường | Đây là cách người dùng xoá từng mục khỏi kho ở đợt 1. |
