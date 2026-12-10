# Implementation Plan: Bảo vệ dữ liệu lưu trữ (theo hướng Slack)

**Branch**: `048-at-rest-protection` | **Date**: 2026-12-10 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/048-at-rest-protection/spec.md`

## Summary

Nâng bộ script vận hành on-premise và nhật ký kiểm toán để dữ liệu được bảo vệ khi nằm yên:

1. **Sao lưu mã hoá bằng `age` với khoá tách đôi** — máy chủ chỉ giữ khoá công khai (mã hoá được, không mở
   được); khoá giải mã khoá bằng mật khẩu, do người giữ khoá cất ngoài máy chủ. Kho tệp được mã hoá **từng
   object** để giữ sao lưu tăng dần + snapshot hard-link; mỗi bản có manifest SHA-256 để kiểm toàn vẹn không
   cần khoá.
2. **Khôi phục/diễn tập bằng khoá**, kiểm toàn vẹn + đúng khoá trước khi đụng dữ liệu; bản dạng rõ cũ vẫn
   khôi phục được.
3. **Thay khoá** qua `backup-key.sh rotate`, có `key-history.log`.
4. **Kho tệp mã hoá khi lưu** bằng MinIO SSE-S3 (KMS tích hợp một khoá trong `.env`) + script chuyển đổi tệp cũ.
   Không đổi code Java.
5. **Nhật ký kiểm toán**: gom ba bản kiểm quyền admin về `AdminAccessGuard`, ghi thêm `ADMIN_ACCESS_DENIED`,
   `AUDIT_LOG_VIEWED`, `APP_RELEASE_PUBLISHED`.
6. **`check-protection.sh`** (8 mục Đạt/Chưa đạt) + tài liệu phân quyền vận hành.

Chi tiết quyết định: [research.md](research.md).

## Technical Context

**Language/Version**: Bash 5 (script vận hành, chạy trên Ubuntu 22.04/24.04); Java 17 / Spring Boot 3.3.5 (backend)

**Primary Dependencies**: `age` ≥ 1.0 (apt, chạy trên máy chủ), `rsync`, Docker + image `minio/mc`, `minio/minio`
(SSE-S3 + `MINIO_KMS_SECRET_KEY`); backend không thêm thư viện

**Storage**: thư mục sao lưu trên đĩa + đích đồng bộ rsync/rclone; MinIO; PostgreSQL bảng `audit_events`
(không migration)

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers (backend); `scripts/tests/backup-encryption-e2e.sh`
(Docker + age) và `shellcheck` cho script

**Target Platform**: máy chủ Linux on-premise chạy `docker-compose.prod.yml`

**Project Type**: web-service + bộ script vận hành

**Performance Goals**: sao lưu hằng ngày ≤ +25% thời gian; dung lượng snapshot kho tệp ≤ +10%; tải lên/tải
về 10 MB ≤ +10% (SC-003, SC-005)

**Constraints**: không bản dạng rõ tạm trên đĩa trong lúc sao lưu mã hoá; không in bí mật; máy chủ có thể
không có Internet (không tải gì lúc chạy); chạy lại an toàn (idempotent)

**Scale/Scope**: máy chủ đơn; kho tệp tới ~100 nghìn object / vài trăm GB; ~500 người dùng

## Constitution Check

| Nguyên tắc | Đánh giá |
|---|---|
| I. Code dễ đọc | Script tách hàm nhỏ có tên rõ; phần mã hoá dùng chung đặt trong `scripts/lib/backup-crypto.sh` (một domain rõ ràng, không phải "utils" chung). ✅ |
| II. Module theo nghiệp vụ | Backend chỉ chạm `audit/`, `user/`, `appupdate/`. Controller không đổi; logic ở service/guard. ✅ |
| III. Mở rộng, cấu hình | Mọi đường dẫn, khoá, cờ đọc từ `.env`; không hard-code. Script idempotent. ✅ |
| IV. Không over-engineer | Không KMS/KES/Vault, không mã hoá tầng ứng dụng; dùng công cụ có sẵn. Gom 3 bản kiểm quyền admin thành 1 (giảm nhân bản). ✅ |
| V. Bảo mật bắt buộc | Không log/in khoá; identity dạng rõ chỉ trong thư mục tạm 0700; không commit khoá thử (test sinh khoá lúc chạy). ✅ |
| VI. Test ở biên | Endpoint chạm tới (`/api/audit-events`, `/api/app/releases`, `/api/users` quản trị) có IT cho happy + error path; script có e2e. ✅ |
| VII. Vietnamese-first | Thông báo script, tài liệu, `@DisplayName` bằng tiếng Việt. ✅ |

Không vi phạm ⇒ không cần Complexity Tracking. Re-check sau Phase 1: giữ nguyên.

## Project Structure

### Documentation (this feature)

```text
specs/048-at-rest-protection/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── cli.md
│   └── audit-events.md
├── checklists/requirements.md
└── tasks.md            # /speckit-tasks
```

### Source Code (repository root)

```text
scripts/
├── lib/backup-crypto.sh          # MỚI — key id, kiểm age, manifest ghi/kiểm, giải mã identity tạm
├── backup-key.sh                 # MỚI — init / rotate / status / purge-plaintext
├── backup-prod.sh                # SỬA — chế độ mã hoá, flock, trạng thái, cảnh báo, đồng bộ chọn lọc
├── restore-prod.sh               # SỬA — --key, --verify, kiểm toàn vẹn/khoá trước khi đụng dữ liệu
├── encrypt-file-store.sh         # MỚI — bật SSE-S3 + chuyển đổi object cũ
├── check-protection.sh           # MỚI — 8 mục Đạt/Chưa đạt, --json
├── setup-backup.sh               # SỬA — cài/kiểm age, ép init khoá cho cài mới, cron --verify, gọi check
├── package-on-premise.sh         # SỬA — chép script mới; install.sh sinh MINIO_KMS_SECRET_KEY, MINIO_ENCRYPT_AT_REST
└── tests/backup-encryption-e2e.sh  # MỚI

docker-compose.prod.yml           # SỬA — minio: MINIO_KMS_SECRET_KEY; minio-init: mc encrypt set khi bật
.env.example                      # SỬA — BACKUP_AGE_RECIPIENT, BACKUP_KEY_ID, MINIO_KMS_SECRET_KEY, MINIO_ENCRYPT_AT_REST

chat-backend/src/main/java/com/example/chat/
├── audit/AuditAction.java        # + AUDIT_LOG_VIEWED, APP_RELEASE_PUBLISHED, ADMIN_ACCESS_DENIED
├── audit/AuditEntry.java         # + factory adminAccessDenied / adminSystemAction
├── audit/ClientRequestInfo.java  # + method/path của request hiện tại
├── audit/AuditQueryService.java  # ghi AUDIT_LOG_VIEWED
├── user/AdminAccessGuard.java    # ghi ADMIN_ACCESS_DENIED
├── user/UserAdminService.java    # dùng AdminAccessGuard thay requireAdmin riêng
└── appupdate/AppUpdateService.java  # dùng AdminAccessGuard; ghi APP_RELEASE_PUBLISHED

chat-backend/src/test/java/com/example/chat/
├── audit/AuditLogIT.java         # + nhóm @Nested cho 048
├── appupdate/AppUpdateControllerIT.java
├── user/AdminUserManagementIT.java
└── user/AdminAccessGuardTest.java  # MỚI

docs-app-chat/
├── data-protection-ops.md        # MỚI — vai trò, giữ khoá, thay khoá, nghỉ việc, diễn tập, LUKS
├── deploy-runbook-onprem.md      # SỬA — mục sao lưu mã hoá
└── api.md                        # SỬA — action mới của audit
```

**Structure Decision**: Không thêm module backend mới; phần lớn công việc ở `scripts/` (đúng nơi đang sống
của cơ chế sao lưu). Phần dùng chung giữa backup/restore/check gom vào `scripts/lib/backup-crypto.sh` vì cả ba
cần cùng một định nghĩa key ID và định dạng manifest — nhân bản ở 3 chỗ sẽ lệch nhau.

## Complexity Tracking

Không có vi phạm.
