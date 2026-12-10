# Quickstart — 048 Bảo vệ dữ liệu lưu trữ

Kịch bản kiểm chứng end-to-end. Chi tiết vận hành cho khách: `docs-app-chat/data-protection-ops.md`.

## A. Backend — nhật ký kiểm toán

```bash
cd chat-backend && ./mvnw -q -Dtest='AuditLogIT,AppUpdateControllerIT,AdminUserManagementIT,AdminAccessGuardTest' test
```

Kỳ vọng: admin xem nhật ký → có dòng `AUDIT_LOG_VIEWED`; công bố bản phát hành → `APP_RELEASE_PUBLISHED`;
người thường gọi API quản trị → 403 + dòng `ADMIN_ACCESS_DENIED`; không token → 401, không có dòng.

## B. Sao lưu mã hoá trên máy có Docker + age

```bash
brew install age        # macOS; máy chủ: sudo apt install -y age
./scripts/tests/backup-encryption-e2e.sh
```

Script tự dựng Postgres + MinIO tạm, gieo chuỗi đánh dấu vào một tin nhắn, một tệp và `.env`, rồi kiểm:

1. Sau `backup-prod.sh`: `grep -r` chuỗi đánh dấu trong thư mục sao lưu → **không thấy** (SC-001).
2. Chạy lại `backup-prod.sh` khi kho tệp không đổi → không file `.age` mới nào trong `minioenc_live`
   (FR-007); snapshot thứ hai dùng hard-link.
3. `restore-prod.sh --key <identity đúng>` diễn tập thành công; `--key <identity sai>` mã thoát 2;
   sửa 1 byte trong `pg_*.age` → `--verify` mã thoát 3 (SC-004).
4. `backup-key.sh rotate` (khoá thử) → bản mới có key-id mới; bản cũ vẫn diễn tập được bằng khoá cũ (US3).
5. Không đặt `BACKUP_AGE_RECIPIENT` → sao lưu dạng rõ vẫn chạy và in cảnh báo (FR-005).

## C. Trên máy chủ thật (người vận hành)

```bash
sudo ./scripts/backup-key.sh init --out /media/usb     # tạo khoá, chép ra USB, gõ DA CAT KHOA
sudo ./scripts/backup-prod.sh                          # sao lưu mã hoá
sudo ./scripts/restore-prod.sh --verify                # kiểm toàn vẹn, không cần khoá
sudo ./scripts/restore-prod.sh --key /media/usb/backup-key-<KEYID>.age   # diễn tập đầy đủ
sudo ./scripts/encrypt-file-store.sh                   # bản nâng cấp: bật mã hoá kho tệp + chuyển đổi tệp cũ
sudo ./scripts/check-protection.sh                     # 8 mục Đạt/Chưa đạt
```

## D. Kho tệp mã hoá khi lưu

```bash
docker exec app_chat_minio_prod sh -c 'grep -rl MARKER-048 /data' || echo "không thấy chuỗi đánh dấu dạng rõ"
```

Người dùng vẫn tải lên, xem ảnh, xem trước PDF/Office, tải về bình thường.
