# Quickstart: Secure Attachment Access (016)

## Chạy dev

```bash
make up          # centrifugo + redis + postgres + minio (compose đã bỏ anonymous download cho chat-attachments)
make backend     # :8080 — Flyway tự chạy V40 (bảng attachments) + V41 (backfill)
make frontend    # flutter run -d chrome
```

## Môi trường ĐANG CHẠY từ trước (volume MinIO cũ)

Bucket cũ đã bật anonymous download — phải tắt thủ công **một lần** (compose `minio-init` chỉ chạy khi tạo mới):

```bash
docker exec app_chat_minio_init sh -c \
  "mc alias set local http://minio:9000 \$MINIO_ROOT_USER \$MINIO_ROOT_PASSWORD && mc anonymous set none local/chat-attachments"
# hoặc dùng mc trên host:
mc anonymous set none local/chat-attachments
```

Bucket `avatars` GIỮ NGUYÊN public (ngoài phạm vi feature).

## Cấu hình mới (`.env` / `application.yml`)

| Biến | Mặc định | Ý nghĩa |
|------|----------|---------|
| `APP_STORAGE_DOWNLOAD_URL_TTL_MINUTES` | 15 | TTL presigned GET |
| `APP_ATTACHMENT_ORPHAN_HOURS` | 24 | Hạn file mồ côi |
| `APP_ATTACHMENT_GC_CRON` | `0 30 2 * * *` | Chu kỳ dọn mồ côi |

## Smoke test end-to-end (theo Success Criteria)

1. **SC-001 — chặn truy cập trái phép**: đăng nhập user A, gửi ảnh cho B. Copy URL ảnh, mở tab ẩn danh → phải bị từ chối (SignatureDoesNotMatch/AccessDenied sau khi hết TTL; truy cập không chữ ký bị chặn ngay). Đăng nhập user C (ngoài hội thoại) gọi `GET /api/attachments/{id}/url` → 403.
2. **SC-002 — link hết hạn**: lấy `url` từ payload, đợi quá TTL (đặt tạm `APP_STORAGE_DOWNLOAD_URL_TTL_MINUTES=1` để test nhanh) → tải lại bằng URL cũ phải bị từ chối.
3. **SC-006 — dữ liệu cũ**: với DB có tin nhắn ảnh/file từ trước, sau khi backend chạy V41, cuộn lịch sử + mở gallery media/files + file đã bookmark → tất cả hiển thị/tải bình thường.
4. **SC-004 — fake mime qua presign**: `POST /api/attachments/presign` khai `application/pdf`, PUT nội dung file khác (vd script), gửi tin nhắn với attachmentId → 400 `INVALID_MIME`; kiểm tra object đã biến mất khỏi bucket (MinIO console :9001).
5. **SC-005 — mồ côi**: upload không gửi tin, chỉnh `orphan-hours=0` + trigger job (hoặc đợi cron) → row DELETED, object biến mất.
6. **FR-004 — auto refresh FE**: mở chat có ảnh, đợi quá TTL, điều hướng đi rồi quay lại → ảnh hiện lại bình thường, không hiện ảnh vỡ, không thao tác gì.

## Test tự động

```bash
make backend-test    # AttachmentAccessControlIT / AttachmentVerifyIT / AttachmentGcJobTest + regression
make frontend-test   # widget test bubble image/file refresh
```

## Lưu ý khi review

- Không log presigned URL (chứa chữ ký). Log từ chối: userId + attachmentId.
- `mc anonymous set none` idempotent — chạy lại không lỗi.
- Backfill V41: sau migration, chạy `SELECT count(*) FROM messages WHERE attachment_url IS NOT NULL AND attachment_id IS NULL;` — phải bằng 0; nếu >0 nghĩa là còn URL không khớp pattern base-url (xử lý tay trước khi khoá bucket production).
