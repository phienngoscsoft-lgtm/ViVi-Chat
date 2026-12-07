# Tasks: Nhật ký kiểm toán

## Phase 1: Foundational

- [X] T001 Migration `chat-backend/src/main/resources/db/migration/V84__audit_events.sql`
- [X] T002 [P] Enum `AuditAction`, `AuditOutcome`, record `AuditEntry` trong `chat-backend/src/main/java/com/example/chat/audit/`
- [X] T003 [P] `AuditProperties` (`app.audit.*`, sàn 365 ngày) + khối cấu hình trong `application.yml`, `.env.example`
- [X] T004 `AuditEventEntity`, `AuditEventJpaRepository` (Specification), `AuditEventRepository` trong `audit/`
- [X] T005 `ClientRequestInfo` + `AuditRecorder` (REQUIRES_NEW, nuốt lỗi, cắt độ dài) trong `audit/`

## Phase 2: US1 — Ghi sự kiện (P1)

- [X] T006 [US1] Ghi `LOGIN_SUCCEEDED` / `LOGIN_FAILED` / `PASSWORD_CHANGED` trong `auth/AuthService.java`
- [X] T007 [US1] Ghi các sự kiện admin trong `user/UserAdminService.java`
- [X] T008 [US1] Test `AuditLogIT` nhóm "Ghi sự kiện" trong `chat-backend/src/test/java/com/example/chat/audit/AuditLogIT.java`

## Phase 3: US2 — Xem & lọc (P1)

- [X] T009 [US2] `AuditEventDto`, `AuditQueryService`, `AuditController` (`GET /api/audit-events`)
- [X] T010 [US2] Test API: admin xem/lọc, user thường 403, action sai 400 trong `AuditLogIT`
- [X] T011 [P] [US2] `audit_event.dart` + `audit_repository.dart` trong `chat_frontend/lib/data/`
- [X] T012 [US2] Màn `features/admin/audit/audit_log_screen.dart` + nút mở từ `admin_user_management_pane.dart` + chuỗi l10n
- [X] T013 [P] [US2] Test frontend `test/data/models/audit_event_test.dart`

## Phase 4: US3 — Giữ & dọn (P2)

- [X] T014 [US3] `AuditRetentionJob` (@Scheduled) trong `audit/`
- [X] T015 [US3] Test dọn: dòng quá hạn bị xoá, dòng mới còn; sàn 365 ngày

## Phase 5: Polish

- [X] T016 [P] `docs-app-chat/api.md` mục Nhật ký kiểm toán
- [X] T017 Chạy test auth/user/audit + flutter test liên quan; `dart format`
