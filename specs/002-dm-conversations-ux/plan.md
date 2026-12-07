# Implementation Plan: DM Conversations & User Discovery

**Branch**: `002-dm-conversations-ux` | **Date**: 2026-05-16 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/002-dm-conversations-ux/spec.md`

## Summary

Bổ sung hai endpoint khám phá còn thiếu của luồng DM (`GET /api/users/search`, `GET /api/conversations`) cùng UI tương ứng, để người dùng có thể đăng nhập → tìm bạn → mở chat → quay lại danh sách mà không cần biết `peerId` thủ công. Đồng thời lấp lỗ hổng test: viết integration test (Testcontainers Postgres) cho cả 4 endpoint DM (`send`, `history`, `users/search`, `conversations`).

Hiện trạng quan trọng: schema DB (`users`, `conversations`, `conversation_members`, `messages`) đã tồn tại từ giai đoạn 1 và `DmController` + `DmService` đã chạy. Plan này KHÔNG đụng schema, không sửa cơ chế publish realtime; chỉ thêm 2 endpoint đọc + lớp UI + test coverage.

## Technical Context

**Language/Version**:
- Backend: Java 17 (Spring Boot 3.3.5).
- Frontend: Dart 3.x / Flutter 3.11+.

**Primary Dependencies**:
- Backend (đã có): `spring-boot-starter-{web,validation,data-jpa,webflux}`, `flyway-core`, `postgresql`, `io.jsonwebtoken:jjwt-*` 0.12.x, `spring-security-crypto` (BCrypt). KHÔNG thêm dependency mới.
- Backend (test): `spring-boot-starter-test` (JUnit 5 + MockMvc + AssertJ), Testcontainers Postgres — đã được cấu hình ở `001-user-auth/AuthControllerIT`, tái sử dụng cùng base.
- Frontend (đã có): `flutter_riverpod`, `go_router`, `http`, `flutter_secure_storage`, `centrifuge`. KHÔNG thêm dependency mới.

**Storage**: PostgreSQL 15 (compose). Schema không thay đổi. Tận dụng các bảng đã có:
- `users(id, username UNIQUE, password_hash, display_name, ...)` — `username` đã có B-tree unique; `display_name` chưa có index riêng.
- `conversations(id, type, dm_key UNIQUE, ...)`.
- `conversation_members(conversation_id, user_id, role, joined_at)`.
- `messages(id, conversation_id, sender_id, text, created_at, deleted_at, ...)`.

**Testing**:
- Backend unit: tiếp tục JUnit 5 + AssertJ + Mockito (nếu cần). Mỗi service mới có một test trực tiếp khi logic non-trivial.
- Backend integration: `@SpringBootTest` + Testcontainers Postgres + MockMvc. Mỗi controller mới có `*IT.java` tổ chức bằng `@Nested` theo nhóm hành vi (happy / validation / auth / not-found), tuân thủ quy ước test backend trong [CLAUDE.md](../../CLAUDE.md).
- Backend bonus: viết `DmControllerIT` cho controller đã có (chưa có test cho `send`/`history`).
- Frontend widget test: `conversations_screen_test.dart` (render rỗng / có / điều hướng), `user_search_screen_test.dart` (gõ → debounce → kết quả), `chat_repository_test.dart` cho `listConversations`/`searchUsers`.

**Target Platform**:
- Backend: JVM, container deploy dev (localhost:8080).
- Frontend: Web (Flutter chrome) là target chính giai đoạn này; iOS/Android dùng chung code, không test riêng.

**Project Type**: Mobile + API (Spring Boot backend + Flutter client + Centrifugo realtime — không thay đổi từ 001).

**Performance Goals**:
- Search user: p95 < 300ms với DB ≤ 10k user (sequential scan ILIKE chấp nhận được ở quy mô này).
- List conversations: p95 < 500ms với user có ≤ 50 cuộc (SC-002: hiển thị trong 1s khi cộng overhead network/UI).
- Idempotent send (tái khẳng định, không thay đổi): cùng `clientMessageId` không tạo trùng.

**Constraints**:
- Backend memory < 512MB dev profile (không thay đổi).
- Không thêm bảng / migration phá vỡ; mọi truy vấn dùng index hiện có hoặc full-scan ở mức chấp nhận được cho 10k row.
- Search query length 1–64 ký tự, trả tối đa 20 kết quả (FR-004, FR-005).
- Last message preview cắt ở server tối đa 200 ký tự (FR-012).
- Idempotency theo `clientMessageId`: tái dùng cơ chế hiện có ở `DmService.persistDmMessage`.

**Scale/Scope**: < 10k user, < 50 cuộc DM mỗi user (Assumption "Quy mô hiện tại" trong spec). Pagination cho list conversations không nằm trong scope.

## Constitution Check

*GATE: Phải pass trước Phase 0. Re-check sau Phase 1.*

**Tình trạng**: `.specify/memory/constitution.md` vẫn ở dạng template (chưa customize). Áp dụng cùng bộ nguyên tắc mặc định như feature 001 và quy ước rõ trong [CLAUDE.md](../../CLAUDE.md):

| Nguyên tắc | Áp dụng cho feature này | Trạng thái |
|------------|--------------------------|-----------|
| Code rõ ràng, package theo feature | Backend: `chat/conversation/` (controller/service/dto/repository); `user/` thêm search controller/service/repo. Frontend: `features/conversations/`, `features/user_search/`. | Pass |
| Tách 4 vai trò (controller/service/repo/dto) | Mỗi endpoint mới có Controller mỏng + Service nghiệp vụ + Repository riêng + Dto record. | Pass |
| Test ở biên | Mọi endpoint mới có IT happy + ít nhất một nhánh từ chối/validation (FR-026). Bonus: backfill `DmControllerIT` cho send/history. | Pass |
| Không over-engineer | Không thêm cache, không trgm/pg_trgm index, không full-text search engine, không pagination cho list conversations. Defer rate limit (Q2). | Pass |
| Không log secret / PII | Logger chỉ log channel name + status; không log username/displayName/text nội dung trong production logs (chấp nhận log query trong DEBUG dev). | Pass |
| Tài liệu hiện diện | Cập nhật `docs-app-chat/api.md` + `roadmap.md` (FR-027, FR-028). | Pass |

**Pass** — không có vi phạm cần justify ở Complexity Tracking.

## Project Structure

### Documentation (this feature)

```text
specs/002-dm-conversations-ux/
├── plan.md              # File này
├── spec.md              # Đã có từ /speckit-specify
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output — read views, không phải bảng mới
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   └── dm-discovery-api.yaml
├── checklists/
│   └── requirements.md  # Đã có từ /speckit-specify
└── tasks.md             # Phase 2 output (/speckit-tasks)
```

### Source Code (repository root)

```text
chat-backend/
├── src/main/java/com/example/chat/
│   ├── chat/
│   │   ├── conversation/                        # ★ THÊM file mới trong package đã có
│   │   │   ├── ConversationsController.java     # GET /api/conversations
│   │   │   ├── ConversationsService.java        # join conv ↔ last msg ↔ peer
│   │   │   ├── ConversationsDtos.java           # ConversationSummary, PeerInfo, LastMessage
│   │   │   ├── ConversationEntity.java          # Đã có
│   │   │   ├── ConversationMemberEntity.java    # Đã có
│   │   │   ├── ConversationRepository.java      # Đã có — KHÔNG sửa
│   │   │   ├── ConversationMemberRepository.java # Đã có — KHÔNG sửa
│   │   │   └── ConversationSummaryRepository.java # ★ THÊM — query JOIN tối ưu
│   │   ├── dm/                                   # Đã có — không sửa logic
│   │   └── message/                              # Đã có — KHÔNG sửa
│   ├── user/
│   │   ├── UserRepository.java                   # Đã có
│   │   ├── UserSearchController.java             # ★ THÊM — GET /api/users/search
│   │   ├── UserSearchService.java                # ★ THÊM — gọi repo + map DTO + escape wildcard
│   │   ├── UserSearchDtos.java                   # ★ THÊM — UserSummary record
│   │   └── UserSearchRepository.java             # ★ THÊM — query prefix(username)/substring(displayName)
│   ├── auth/, centrifugo/, common/, config/, health/  # Đã có — không sửa
│   └── ChatApplication.java                      # Không sửa
└── src/test/java/com/example/chat/
    ├── chat/
    │   ├── dm/DmControllerIT.java                # ★ THÊM — backfill (chưa có)
    │   └── conversation/ConversationsControllerIT.java   # ★ THÊM
    └── user/
        ├── UserSearchControllerIT.java           # ★ THÊM
        └── UserSearchServiceTest.java            # ★ THÊM (unit cho escape wildcard)

chat_frontend/lib/
├── data/
│   ├── chat_repository.dart                      # ★ SỬA — thêm listConversations()
│   ├── user_repository.dart                      # ★ THÊM — searchUsers()
│   └── models/
│       ├── conversation_summary.dart             # ★ THÊM
│       └── user_summary.dart                     # ★ THÊM
├── features/
│   ├── conversations/
│   │   └── conversations_screen.dart             # ★ SỬA — đọc list thật từ API; trạng thái rỗng + nút "Tìm bạn"
│   ├── user_search/                              # ★ THÊM
│   │   └── user_search_screen.dart               # Ô input + debounce + kết quả + tap → /chat/:peerId
│   └── chat/chat_screen.dart                     # Đã có — không sửa
└── core/router.dart                              # ★ SỬA — thêm route /search

chat_frontend/test/
├── features/conversations/conversations_screen_test.dart   # ★ THÊM
├── features/user_search/user_search_screen_test.dart       # ★ THÊM
└── data/chat_repository_test.dart                          # ★ SỬA hoặc THÊM — phủ listConversations + searchUsers

docs-app-chat/
├── api.md             # ★ SỬA — thêm 2 endpoint
└── roadmap.md         # ★ SỬA — tick GĐ 2 phần persist + endpoint mới
```

**Structure Decision**: Giữ nguyên monorepo style từ feature 001 — `chat-backend/` + `chat_frontend/` cùng repo, mỗi feature là package theo nghiệp vụ. Search user gộp trong package `user/` (không tách `user/search/`) vì chỉ thêm 4 file là đủ rõ. Conversations đặt trong `chat/conversation/` ngay cạnh entity đã có, đúng nguyên tắc CLAUDE.md "package theo nghiệp vụ".

## Complexity Tracking

> Không có violation cần justify. Cột này để trống.
