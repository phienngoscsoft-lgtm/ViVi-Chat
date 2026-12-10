---
description: "Task list — 048 Bảo vệ dữ liệu lưu trữ"
---

# Tasks: Bảo vệ dữ liệu lưu trữ (theo hướng Slack)

**Input**: `specs/048-at-rest-protection/` — plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Theo Constitution VI — endpoint chạm tới (`/api/audit-events`, `/api/app/releases`, `/api/users` quản trị) có
IT happy + error path; script sao lưu có e2e (`scripts/tests/backup-encryption-e2e.sh`).

## Format: `[ID] [P?] [Story] Description`

---

## Phase 1: Setup

- [x] T001 Thêm khối biến `BACKUP_AGE_RECIPIENT`, `BACKUP_KEY_ID`, `MINIO_KMS_SECRET_KEY`, `MINIO_ENCRYPT_AT_REST` (kèm chú thích tiếng Việt) vào `.env.example`
- [x] T002 [P] Tạo `scripts/lib/backup-crypto.sh` (khung, `set -euo pipefail`-safe khi được `source`) và thêm nó vào danh sách chép của `scripts/package-on-premise.sh`

---

## Phase 2: Foundational (chặn US1, US2, US3)

- [x] T003 Viết các hàm dùng chung trong `scripts/lib/backup-crypto.sh`: `crypto_require_age`, `crypto_key_id <recipient>`, `crypto_valid_recipient`, `crypto_manifest_header`, `crypto_manifest_verify <dir> <ts> <quick|full>`, `crypto_identity_from_file <file> <tmpdir>` (giải mã file `.age` bằng mật khẩu hoặc nhận identity dạng rõ; trả đường dẫn identity tạm 0700), `crypto_identity_recipient <identity>` — theo data-model §3–4

---

## Phase 3: User Story 1 — Bản sao lưu được mã hoá (P1) 🎯 MVP

**Goal**: mọi thành phần sao lưu chỉ tồn tại ở dạng mã hoá; chỉ bản mã hoá rời máy chủ.

**Independent Test**: quickstart §B.1–B.2, B.5.

- [x] T004 [US1] Tạo `scripts/backup-key.sh` lệnh `init`/`rotate`/`status` (contracts/cli.md): sinh identity bằng `age-keygen` chỉ giữ trong bộ nhớ, đi thẳng qua ống vào `age -p` thành `backup-key-<KEYID>.age` ở `--out`, ghi `BACKUP_AGE_RECIPIENT`/`BACKUP_KEY_ID` vào `.env`, thêm dòng vào `backups/key-history.log`, ép gõ `DA CAT KHOA`, xoá identity dạng rõ
- [x] T005 [US1] (FR-004, FR-008) Trong `scripts/backup-prod.sh`: thêm khoá chạy `mkdir $BACKUP_DIR/.backup.lock` (có pid, lấy lại khi tiến trình giữ đã chết), trap ghi `.last-backup status=failed` + xoá `*.partial` + gọi `scripts/send-alert.sh` khi lỗi; kiểm `BACKUP_AGE_RECIPIENT` hợp lệ trước khi ghi gì
- [x] T006 [US1] Trong `scripts/backup-prod.sh`: chế độ mã hoá cho Postgres (`pg_dump | gzip | age -r` → `pg_<TS>.sql.gz.age.partial` → mv) và cấu hình (`tar -cz … | age` → `config_<TS>.tar.gz.age`)
- [x] T007 [US1] Trong `scripts/backup-prod.sh`: mirror kho tệp đã mã hoá từng object `minioenc_live/` với chỉ mục `.index/<bucket>.tsv` (container `minio/mc` sống suốt lần chạy qua `scripts/lib/mc-helper.sh`, `age` chạy trên máy chủ — research R2), snapshot `minioenc_<TS>/` bằng `rsync --link-dest` (research R2)
- [x] T008 [US1] (FR-002, FR-006) Trong `scripts/backup-prod.sh`: ghi `manifest_<TS>.txt`, kiểm nhanh, ghi `.last-backup status=ok encrypted=1 key_id=…`, gói `full_<TS>.tar` từ thành phần mã hoá; dọn hạn lưu giữ cho tên mới; đồng bộ rsync/rclone chỉ thành phần mã hoá (`--include`/`--exclude`)
- [x] T009 [US1] Trong `scripts/backup-prod.sh`: chế độ dạng rõ khi chưa có khoá giữ nguyên hành vi cũ + cảnh báo mỗi lần qua `send-alert.sh` + `.last-backup encrypted=0`; ở chế độ mã hoá đếm bản dạng rõ cũ còn lại và cảnh báo kèm lệnh `purge-plaintext`
- [x] T010 [US1] Thêm lệnh `purge-plaintext` vào `scripts/backup-key.sh` (liệt kê, xác nhận `XOA BAN RO`, xoá)
- [x] T011 [US1] Sửa `scripts/setup-backup.sh`: cài/kiểm `age` trên máy chủ; bản cài mới bắt buộc `backup-key.sh init`, bản nâng cấp cảnh báo; chép `backup-key.sh`, `lib/` trong vòng kiểm script; cron diễn tập hằng tháng giữ lệnh cũ (bản mã hoá không có `--key` tự dừng ở mức kiểm toàn vẹn)

**Checkpoint**: sao lưu mã hoá chạy độc lập; quét chuỗi đánh dấu không thấy gì.

---

## Phase 4: User Story 2 — Khôi phục và diễn tập bằng khoá (P1)

**Goal**: khôi phục/diễn tập bản mã hoá; kiểm toàn vẹn + khoá trước khi đụng dữ liệu; bản rõ cũ vẫn dùng được.

**Independent Test**: quickstart §B.3.

- [x] T012 [US2] Trong `scripts/restore-prod.sh`: nhận cờ `--key FILE`, `--verify`; nhận diện bản mã hoá (có `manifest_<TS>.txt`) và bản rõ; `--list` thêm cột mã hoá + key ID; `resolve_source` nhận cả thư mục chỉ có bản mã hoá
- [x] T013 [US2] Trong `scripts/restore-prod.sh`: hàm `verify_encrypted_set` (manifest đầy đủ, mã thoát 3) và `verify_key_matches` (key ID của identity khớp manifest + giải mã thử config, mã thoát 2) chạy trước mọi thao tác ghi
- [x] T014 [US2] Trong `scripts/restore-prod.sh`: diễn tập bản mã hoá (DB tạm từ `age -d | gunzip`, bucket tạm nạp từng object `age -d | mc pipe` qua container helper), ghi `.last-full-drill`; không có `--key` ⇒ chỉ kiểm toàn vẹn và nói rõ cần khoá
- [x] T015 [US2] (FR-009, FR-011) Trong `scripts/restore-prod.sh`: `--apply` cho bản mã hoá (giải mã config lấy `.env` khi máy mới, nạp DB, nạp lại hai bucket rồi xoá object thừa, `--with-config` bung config đã giải mã); bản rõ cũ giữ nguyên luồng + cảnh báo không mã hoá

**Checkpoint**: US1 + US2 = MVP vận hành được.

---

## Phase 5: User Story 3 — Thay khoá (P2)

**Independent Test**: quickstart §B.4.

- [x] T016 [US3] Hoàn thiện `rotate` trong `scripts/backup-key.sh`: giữ cảnh báo "giữ lại file khoá cũ tới khi bản cuối dùng nó hết hạn", `status` đếm bản theo key ID đọc từ manifest

---

## Phase 6: User Story 4 — Kho tệp mã hoá khi lưu (P2)

**Independent Test**: quickstart §D.

- [x] T017 [US4] Sửa `docker-compose.prod.yml`: service `minio` nhận `MINIO_KMS_SECRET_KEY`; `minio-init` chạy `mc encrypt set sse-s3` cho hai bucket khi `MINIO_ENCRYPT_AT_REST=1`
- [x] T018 [US4] Sửa `install.sh` sinh trong `scripts/package-on-premise.sh`: luôn sinh `MINIO_KMS_SECRET_KEY` nếu thiếu (cả bản nâng cấp), cài mới đặt `MINIO_ENCRYPT_AT_REST=1`, nâng cấp để `0`; chép `encrypt-file-store.sh`, `check-protection.sh`, `backup-key.sh`, `lib/backup-crypto.sh`
- [x] T019 [US4] (FR-015) Tạo `scripts/encrypt-file-store.sh`: bật SSE-S3 mặc định cho hai bucket, chép đè tại chỗ object chưa mã hoá, bỏ qua object đã mã hoá, báo tiến độ, đặt `MINIO_ENCRYPT_AT_REST=1`

---

## Phase 7: User Story 5 — Nhật ký kiểm toán đủ thao tác nhạy cảm (P2)

**Independent Test**: quickstart §A.

- [x] T020 [P] [US5] Thêm `AUDIT_LOG_VIEWED`, `APP_RELEASE_PUBLISHED`, `ADMIN_ACCESS_DENIED` vào `chat-backend/src/main/java/com/example/chat/audit/AuditAction.java`; thêm factory `adminAccessDenied(callerUserId, detail)` và `adminOperation(action, adminUserId, detail)` vào `audit/AuditEntry.java`
- [x] T021 [P] [US5] Thêm `ClientRequestInfo.currentRequestLine()` (METHOD + URI không query) và hàm public `AuditRecorder.recordAdminAccessDenied(callerUserId)` dùng nó, trong `chat-backend/src/main/java/com/example/chat/audit/`
- [x] T022 [US5] `chat-backend/src/main/java/com/example/chat/user/AdminAccessGuard.java`: khi 403, ghi `ADMIN_ACCESS_DENIED` qua `AuditRecorder` trước khi ném lỗi; 401 không ghi
- [x] T023 [US5] (FR-018) Rà mọi thao tác admin tác động lên tài khoản/dữ liệu người khác (UserAdminService, TwoFactorController, UserDataExport/EraseService) xác nhận đều đã ghi audit; bỏ `requireAdmin` riêng, dùng `AdminAccessGuard` trong `chat-backend/src/main/java/com/example/chat/user/UserAdminService.java` và `chat-backend/src/main/java/com/example/chat/appupdate/AppUpdateService.java`
- [x] T024 [US5] Ghi `APP_RELEASE_PUBLISHED` trong `AppUpdateService.publishRelease` sau khi lưu thành công
- [x] T025 [US5] Ghi `AUDIT_LOG_VIEWED` với tóm tắt bộ lọc trong `chat-backend/src/main/java/com/example/chat/audit/AuditQueryService.java`
- [x] T026 [P] [US5] Unit test `chat-backend/src/test/java/com/example/chat/user/AdminAccessGuardTest.java` (admin qua, người thường 403 + ghi, không token 401 + không ghi, admin bị khoá 403 + ghi)
- [x] T027 [P] [US5] IT `@Nested` 048 trong `chat-backend/src/test/java/com/example/chat/audit/AuditLogIT.java`: xem nhật ký ghi `AUDIT_LOG_VIEWED` kèm bộ lọc; người thường xem → 403 + `ADMIN_ACCESS_DENIED`; `DELETE/PUT /api/audit-events` không làm được (FR-020)
- [x] T028 [P] [US5] IT trong `chat-backend/src/test/java/com/example/chat/appupdate/AppUpdateControllerIT.java`: công bố → `APP_RELEASE_PUBLISHED`; trùng versionCode → không ghi; người thường → 403 + `ADMIN_ACCESS_DENIED` (cập nhật assertion thông điệp)
- [x] T029 [P] [US5] IT trong `chat-backend/src/test/java/com/example/chat/user/AdminUserManagementIT.java`: người thường gọi API quản trị người dùng → 403 + `ADMIN_ACCESS_DENIED` với `METHOD /path`

---

## Phase 8: User Story 6 — Kiểm tra bảo vệ và hướng dẫn vận hành (P3)

- [x] T030 [US6] Tạo `scripts/check-protection.sh` với 8 mục (research R6), `--json`, mã thoát 0/1, hướng dẫn khắc phục từng mục
- [x] T031 [US6] Gọi `check-protection.sh` ở cuối `scripts/setup-backup.sh` (không làm setup thất bại)
- [x] T032 [P] [US6] (FR-022) Viết `docs-app-chat/data-protection-ops.md`: vai trò vận hành & quyền, giữ khoá (≥ 2 nơi ngoài máy chủ), thay khoá, khi người giữ quyền nghỉ việc, diễn tập đầy đủ, mã hoá ổ đĩa LUKS khi dựng máy, giới hạn (R3)

---

## Phase 9: Polish

- [x] T033 Tạo `scripts/tests/backup-encryption-e2e.sh` theo quickstart §B (Postgres + MinIO tạm, khoá thử sinh lúc chạy)
- [x] T034 [P] Cập nhật `docs-app-chat/deploy-runbook-onprem.md` (mục sao lưu mã hoá, khôi phục bằng khoá) và `docs-app-chat/api.md` (action audit mới), thêm dòng vào bảng tài liệu trong `CLAUDE.md`
- [x] T035 Chạy `bash -n` + `shellcheck` (nếu có) cho mọi script đổi; `./mvnw verify` backend; chạy e2e nếu máy có Docker + age

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 → US1 → US2 (US2 cần định dạng của US1) → US3.
- US4 (MinIO SSE) và US5 (backend audit) độc lập với US1–US3, làm song song được.
- US6 cần US1 + US4 (đọc trạng thái của chúng).
- Polish cuối cùng.

## Parallel Example

```text
Song song: T020, T021 (file khác nhau trong audit/)  |  T026–T029 (file test khác nhau)  |  T032 với mọi task script
```

## Implementation Strategy

MVP = US1 + US2 (sao lưu mã hoá khôi phục được). Sau đó US5 (nhỏ, giá trị cao), US4, US3, US6.
