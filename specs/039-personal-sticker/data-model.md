# Data Model — 039 Sticker cá nhân

Migration: `V80__personal_stickers.sql` (V79 là bản mới nhất hiện có).

## 1. `stickers` (mở rộng bảng của feature 011)

| Cột | Kiểu | Mới? | Ghi chú |
|---|---|---|---|
| `id` | VARCHAR(64) PK | | Sticker cá nhân: `ps_<ULID>` |
| `pack_id` | VARCHAR(64) NULL, FK `sticker_packs` ON DELETE CASCADE | **đổi thành NULL** | null ⇔ sticker cá nhân |
| `owner_user_id` | VARCHAR(40) NULL, FK `users` ON DELETE CASCADE | ✔ | Chủ sở hữu. User đã gửi tin thì không xoá cứng được (`messages.sender_id` FK RESTRICT), nên CASCADE chỉ dọn sticker của user chưa từng gửi gì |
| `image_hash` | VARCHAR(64) NULL, FK `sticker_images(hash)` | ✔ | Bắt buộc với sticker cá nhân |
| `sort_order` | INT | | Sticker cá nhân luôn 0 (sắp theo `collected_at`) |
| `url`, `mime`, `width`, `height` | | | Chép từ `sticker_images` lúc tạo. Mọi lối đọc cũ (`refOrNullById`) chạy y nguyên |
| `created_at` | TIMESTAMPTZ | | Lần tạo đầu |
| `collected_at` | TIMESTAMPTZ NULL | ✔ | Lúc thêm hoặc khôi phục vào bộ sưu tập. Sắp xếp "Của tôi" mới nhất trước |
| `hidden_at` | TIMESTAMPTZ NULL | ✔ | Khác null = đã xoá khỏi bộ sưu tập (ẩn) |
| `first_sent_at` | TIMESTAMPTZ NULL | ✔ | Lần đầu được gửi. Khác null thì xoá chỉ được ẩn |

Ràng buộc và index:

```sql
CHECK ((pack_id IS NULL) <> (owner_user_id IS NULL))            -- đúng một loại
CHECK (owner_user_id IS NULL OR (image_hash IS NOT NULL AND collected_at IS NOT NULL))
CREATE UNIQUE INDEX uq_stickers_owner_image
    ON stickers(owner_user_id, image_hash) WHERE owner_user_id IS NOT NULL;   -- R6
CREATE INDEX idx_stickers_owner_active
    ON stickers(owner_user_id, collected_at DESC)
    WHERE owner_user_id IS NOT NULL AND hidden_at IS NULL;                    -- liệt kê + đếm trần 100
CREATE INDEX idx_stickers_image_hash
    ON stickers(image_hash) WHERE image_hash IS NOT NULL;                     -- "còn ai dùng ảnh này?"
```

### Trạng thái một sticker cá nhân

```
                 tạo / lưu (trừ 1 lượt)
   (không có) ───────────────────────────► ĐANG CÓ (hidden_at = null)
                                             │   │
            gửi lần đầu: first_sent_at=now   │   │ xoá khi first_sent_at = null
                                             │   ▼
                                             │  (dòng bị xoá; ảnh bị xoá nếu không ai dùng)
                         xoá khi đã gửi      ▼
                                           ĐÃ ẨN (hidden_at ≠ null)
                                             │
                tạo/lưu lại cùng ảnh         │ (trừ 1 lượt, collected_at = now)
                                             ▼
                                           ĐANG CÓ
```

- Gửi chỉ hợp lệ ở trạng thái ĐANG CÓ và bởi chính chủ.
- Tin đã gửi luôn render được: dòng sticker ở trạng thái ĐÃ ẨN vẫn còn đủ `url`/`mime`/`width`/`height`.

## 2. `sticker_images` (mới)

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `hash` | VARCHAR(64) PK | SHA-256 hex của bytes đã xử lý |
| `object_key` | VARCHAR(200) NOT NULL | `sticker/personal/<hash>.<png\|jpg>` trong bucket `chat-attachments` |
| `url` | VARCHAR(500) NOT NULL | URL public (`StorageClient.upload` trả về) |
| `mime` | VARCHAR(32) NOT NULL | `image/png` \| `image/jpeg` (CHECK) |
| `width`, `height` | INT NOT NULL | ≤ 512, > 0 (CHECK) |
| `size_bytes` | INT NOT NULL | ≤ 500KB lúc tạo (không CHECK cứng: trần cấu hình được) |
| `created_at` | TIMESTAMPTZ NOT NULL | |

- Không có `ref_count`. "Còn ai dùng" = `EXISTS (SELECT 1 FROM stickers WHERE image_hash = ?)`, có index.
- Chỉ xoá dưới khoá ảnh, khi dòng sticker cuối cùng trỏ tới nó bị xoá hẳn (research R7).

## 3. `personal_sticker_daily_usage` (mới)

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `user_id` | VARCHAR(40) FK `users` ON DELETE CASCADE | |
| `usage_date` | DATE | Ngày lịch theo `app.personal-sticker.quota-zone` |
| `used_count` | INT NOT NULL CHECK (used_count >= 0) | |
| PK | `(user_id, usage_date)` | |

- Ghi dưới khoá người dùng.
- Cùng transaction xoá dòng `usage_date < hôm nay` của chính người đó, nên mỗi người tối đa 1 dòng.

## 4. Cấu hình — `PersonalStickerProperties` (`app.personal-sticker.*`)

| Khoá | Mặc định | Biến môi trường |
|---|---|---|
| `max-active-per-user` | 100 | `APP_PERSONAL_STICKER_MAX_ACTIVE` |
| `daily-create-limit` | 30 | `APP_PERSONAL_STICKER_DAILY_LIMIT` |
| `quota-zone` | `Asia/Ho_Chi_Minh` | `APP_PERSONAL_STICKER_QUOTA_ZONE` |
| `max-upload-bytes` | 5242880 | `APP_PERSONAL_STICKER_MAX_UPLOAD_BYTES` |
| `max-input-edge` | 4096 | `APP_PERSONAL_STICKER_MAX_INPUT_EDGE` |
| `max-aspect-ratio` | 4.0 | `APP_PERSONAL_STICKER_MAX_ASPECT_RATIO` |
| `output-max-edge` | 512 | `APP_PERSONAL_STICKER_OUTPUT_MAX_EDGE` |
| `output-max-bytes` | 512000 | `APP_PERSONAL_STICKER_OUTPUT_MAX_BYTES` |
| `max-concurrent-processing` | 2 | `APP_PERSONAL_STICKER_MAX_CONCURRENT` |
| `processing-wait-timeout` | `PT30S` | `APP_PERSONAL_STICKER_WAIT_TIMEOUT` |

Ứng dụng nhận các giới hạn dùng cho kiểm tra trước (100 / 30 / đã dùng) qua `quota` trong response. Ứng dụng tự giữ hằng số của mình: 100MP, xem trước 2048, xuất 512, tỉ lệ 4:1.

## 5. DTO

```text
StickerRef            { id, url, mime, width, height, personal }      ← thêm `personal`
PersonalStickerQuota  { maxActive, activeCount, dailyLimit, usedToday }
PersonalStickerListResponse   { items: StickerRef[], quota }
PersonalStickerSaveResponse   { sticker: StickerRef, alreadyInCollection, quota }
SaveFromMessageRequest        { messageId }   (@NotBlank @Size(max=64))
```

## 6. Model phía ứng dụng

- `Sticker` (đã có) thêm `final bool personal` (mặc định `false` khi JSON thiếu).
- `PersonalStickerQuota` và `PersonalStickerCollection { items, quota }` trong `data/models/personal_sticker_collection.dart`. Getter `isFull`, `isDailyLimitReached` dùng cho kiểm tra trước (FR-022).
- `StickerCropRect` (thuần Dart): `left, top, width, height` theo điểm ảnh của ảnh xem trước. Các phép `moveBy`, `resizeCorner` luôn kẹp trong ảnh và giữ tỉ lệ ≤ 4:1.
- `PreparedSticker { bytes, mimeType, fileName }`.
