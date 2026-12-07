# Implementation Plan: Nhật ký kiểm toán

**Branch**: `042-audit-log` | **Date**: 2026-12-07 | **Spec**: [spec.md](spec.md)

## Summary

Package mới `com.example.chat.audit`: bảng `audit_events` (V84), `AuditRecorder` ghi trong giao dịch riêng
(`REQUIRES_NEW`) để đăng nhập thất bại vẫn được lưu, gọi tường minh từ `AuthService` và `UserAdminService`.
API `GET /api/audit-events` cho admin, tác vụ dọn hằng ngày theo `app.audit.retention-days`. Frontend thêm màn
"Nhật ký hoạt động" mở từ khu quản trị.

## Technical Context

- Java 17 / Spring Boot 3.3.5, Spring Data JPA (`JpaSpecificationExecutor` cho lọc động); Flutter + Riverpod.
- IP client: `HttpServletRequest.getRemoteAddr()` — đã tin cậy vì `forward-headers-strategy=NATIVE` + `internal-proxies`
  (SEC-04). Đọc qua `RequestContextHolder` trong đúng một lớp (`ClientRequestInfo`) để service không biết HTTP.
- Scheduling đã bật (`@EnableScheduling`).

## Constitution Check

- Module theo nghiệp vụ: mọi thứ trong `audit/`; nơi phát sinh sự kiện chỉ gọi `AuditRecorder.record(...)`. ✅
- Không over-engineer: gọi tường minh, không AOP/annotation; không xuất SIEM. ✅
- Bảo mật: không lưu mật khẩu/token; chỉ admin đọc; không API sửa/xoá. ✅
- Test ở biên: `AuditLogIT` (MockMvc). ✅

## Data model — `V84__audit_events.sql`

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `id` | `BIGSERIAL PK` | |
| `occurred_at` | `TIMESTAMPTZ NOT NULL` | index DESC |
| `action` | `VARCHAR(64) NOT NULL` | enum `AuditAction` |
| `outcome` | `VARCHAR(16) NOT NULL` | `SUCCESS` / `FAILURE` |
| `actor_user_id` | `VARCHAR(40)` | không FK — giữ lịch sử khi user bị xoá |
| `actor_username` | `VARCHAR(64)` | tên tại thời điểm ghi / tên đã gõ khi đăng nhập sai |
| `target_user_id` | `VARCHAR(40)` | |
| `target_label` | `VARCHAR(255)` | |
| `detail` | `VARCHAR(500)` | mã lỗi, quyền mới… |
| `ip_address` | `VARCHAR(64)` | |
| `user_agent` | `VARCHAR(255)` | cắt ngắn |

## Contract

`GET /api/audit-events?action=&actorUserId=&targetUserId=&from=&to=&limit=50&offset=0` (admin)

```json
{ "items": [ { "id": 12, "occurredAt": "...", "action": "LOGIN_FAILED", "outcome": "FAILURE",
  "actorUserId": null, "actorUsername": "alice", "targetUserId": null, "targetLabel": null,
  "detail": "UNAUTHENTICATED", "ipAddress": "10.0.0.5", "userAgent": "..." } ], "total": 1 }
```

`limit` 1–200 (mặc định 50). 401 thiếu token, 403 không phải admin, 400 `action` không hợp lệ.

Cấu hình: `app.audit.retention-days` (env `APP_AUDIT_RETENTION_DAYS`, mặc định 400, sàn 365),
`app.audit.cleanup-cron` (mặc định `0 30 3 * * *`).

## Project Structure

```text
chat-backend/src/main/java/com/example/chat/audit/
├── AuditAction.java, AuditOutcome.java
├── AuditEntry.java              # dữ liệu một sự kiện (factory theo ngữ cảnh)
├── AuditEventEntity.java, AuditEventJpaRepository.java, AuditEventRepository.java
├── AuditRecorder.java           # ghi REQUIRES_NEW, không bao giờ ném lỗi
├── ClientRequestInfo.java       # IP + User-Agent của request hiện tại
├── AuditQueryService.java, AuditController.java, AuditEventDto.java
├── AuditProperties.java, AuditRetentionJob.java
chat_frontend/lib/
├── data/models/audit_event.dart, data/audit_repository.dart
└── features/admin/audit/audit_log_screen.dart
```
