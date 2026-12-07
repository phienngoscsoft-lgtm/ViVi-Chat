# Implementation Plan: Contact Card & More Menu

**Branch**: `012-contact-card-and-more-menu` | **Date**: 2026-05-19 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/012-contact-card-and-more-menu/spec.md`

## Summary

Cho phép user gửi "danh thiếp" (contact card) chia sẻ thông tin 1 user khác trong app. Composer thêm nút "..." mở bottom sheet "Tuỳ chọn khác" liệt kê 4 action (1 chính: Gửi danh thiếp; 3 stub: Tin nhắn thoại / Vị trí / Bình chọn). Tap "Gửi danh thiếp" → push modal route `/pick-contact` (fullscreen) reuse phần search UI của UserSearchScreen → tap kết quả → snapshot info (userId/username/displayName/avatarUrl) → gửi tin contentType="contact" qua endpoint hiện hữu `POST /messages` (thêm field optional `contact`). Bubble card render avatar + tên + nút "Mở chat" → tap điều hướng `/chat/<contact.userId>` (auto-create DM). Backend thêm 4 cột nullable `contact_*` trong `messages` (denormalized snapshot tại send-time, không live re-fetch — tránh privacy leak khi user đổi name). Cross-cutting (reply/forward/react/bookmark/recall/hide-for-me) reuse cơ chế message-id của 003. Forward copy snapshot sang tin mới (giống cách 011 forward sticker_id).

## Technical Context

**Language/Version**: Java 17 (backend Spring Boot 3.3.5), Dart/Flutter 3.11+ (frontend)

**Primary Dependencies**:
- Backend: reuse Spring Boot stack hiện có. **KHÔNG** thêm dep mới.
- Frontend: reuse `flutter_riverpod`, `go_router`, `http`, `cached_network_image` (cho avatar). **KHÔNG** thêm dep mới.

**Storage**:
- Postgres (Flyway): mở rộng bảng `messages` thêm 4 cột nullable `contact_user_id` / `contact_username` / `contact_display_name` / `contact_avatar_url`.
- KHÔNG cần bảng mới (denormalized snapshot, đồng nhất với pattern `attachment_*` của 008).
- KHÔNG dùng storage object (avatar URL là field text trỏ tới resource đã có hoặc null).

**Testing**:
- Backend: JUnit 5 + MockMvc + AssertJ; integration test với Testcontainers Postgres cho path send/history/forward contact. `@DisplayName` tiếng Việt + `@Nested` (CLAUDE.md convention).
- Frontend: `flutter_test` cho widget (bubble card, more-actions sheet, pick-contact route), `mocktail` mock repository, unit cho navigation logic.

**Target Platform**:
- Backend: container Linux (Spring Boot fat jar) chạy local qua `make backend`.
- Frontend: Flutter Web (Chrome primary), Flutter macOS/iOS/Android (best-effort).

**Project Type**: Web application — backend Spring Boot REST + frontend Flutter, có realtime gateway Centrifugo.

**Performance Goals**:
- Gửi card → render ở peer p95 < 1.5s LAN (SC-001).
- Tap "..." → bottom sheet hiển thị < 100ms (SC-002).
- Tap "Gửi danh thiếp" → modal `/pick-contact` mở < 300ms (SC-003).
- Tap "Mở chat" → điều hướng `/chat/<userId>` < 300ms (SC-006).
- Endpoint send card p95 < 200ms (giống path text — không thêm IO).

**Constraints**:
- KHÔNG thêm dep mới (BE và FE).
- KHÔNG validate `username/displayName/avatarUrl` trùng DB tại send (FR-012) — chỉ validate `userId` tồn tại.
- KHÔNG re-fetch contact info khi serialize/history — đọc snapshot từ 4 cột.
- KHÔNG share email/phone/PII (FR-006) — schema không có cột đó.
- Snapshot tại send-time, đồng nhất reply quote 003 pattern.

**Scale/Scope**:
- Số tin contact dự kiến chiếm tỷ lệ nhỏ trong tổng số message — không cần index riêng.
- Pick-contact modal sử dụng cùng search endpoint hiện hữu (≤20 kết quả).
- v1: không có UI quản lý "danh bạ riêng" (favorite contacts) — chỉ search trực tiếp mỗi lần gửi.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution file (`.specify/memory/constitution.md`) vẫn ở template state — KHÔNG có gate cụ thể. Tuân theo `CLAUDE.md` của project làm chuẩn:

- ✅ **Đặt tên rõ ràng**: `ContactRef`, `MessageBubbleContact`, `PickContactScreen`, `MoreActionsSheet` — đọc tên là hiểu nhiệm vụ.
- ✅ **Một hàm một việc**: validate ở DmService, snapshot ở persist, render ở widget riêng.
- ✅ **Package theo feature** (FE): tạo `chat_frontend/lib/features/chat/contact/` chứa pick-contact screen + state nếu cần; backend KHÔNG cần package mới vì entity mở rộng `messages` (không phải feature độc lập).
- ✅ **DTO ≠ Entity**: `ContactRef` record cho DTO; entity dùng 4 cột trên `MessageEntity`.
- ✅ **Idempotency**: reuse `clientMessageId` cho send contact.
- ✅ **Không over-engineer**: KHÔNG tạo bảng `contacts` riêng (denormalized snapshot là đủ); KHÔNG tạo strategy pattern cho content-type.
- ✅ **Code dễ xoá**: feature gói trong `features/chat/contact/` + 4 cột messages có thể drop migration sau, controller logic chỉ thêm 1 branch.

Không có violation cần justify.

## Project Structure

### Documentation (this feature)

```text
specs/012-contact-card-and-more-menu/
├── spec.md              # Feature specification (done)
├── plan.md              # This file
├── research.md          # Phase 0 — kỹ thuật decision (created below)
├── data-model.md        # Phase 1 — schema + entity (created below)
├── quickstart.md        # Phase 1 — manual e2e (created below)
├── contracts/           # Phase 1 — API + payload (created below)
│   └── contact-api.yaml
├── checklists/
│   └── requirements.md  # done at /speckit-specify
└── tasks.md             # Phase 2 output (/speckit-tasks)
```

### Source Code (repository root)

```text
chat-backend/
└── src/
    ├── main/
    │   ├── java/com/example/chat/
    │   │   ├── chat/
    │   │   │   ├── dm/
    │   │   │   │   ├── DmDtos.java                 # ← Mở rộng: ContactRef record, SendMessageRequest.contact, MessagePayload.contact
    │   │   │   │   └── DmService.java              # ← Mở rộng: validate contact + persist 4 cột + load khi serialize
    │   │   │   ├── forward/
    │   │   │   │   └── ForwardService.java         # ← Mở rộng: preserve contact snapshot khi forward
    │   │   │   ├── pin/
    │   │   │   │   └── PinService.java             # ← Mở rộng: build contact ref khi list pinned
    │   │   │   ├── bookmark/
    │   │   │   │   └── BookmarkService.java        # ← Mở rộng: build contact ref khi list bookmark
    │   │   │   └── message/
    │   │   │       ├── MessageContentType.java     # ← Mở rộng: thêm CONTACT
    │   │   │       └── MessageEntity.java          # ← Mở rộng: 4 cột contact_*
    │   │   └── user/
    │   │       └── UserRepository.java             # ← Reuse findById để validate userId
    │   └── resources/
    │       └── db/migration/
    │           └── V13__messages_contact_ref.sql   # ← Mới (4 ADD COLUMN)
    └── test/
        └── java/com/example/chat/chat/dm/
            └── DmServiceContactIT.java             # ← Mới (send + validate + forward contact)

chat_frontend/
└── lib/
│   ├── core/
│   │   └── router.dart                             # ← Mở rộng: route `/pick-contact`
│   ├── data/
│   │   ├── models/
│   │   │   ├── contact_ref.dart                    # ← Mới (model snapshot)
│   │   │   └── message.dart                        # ← Mở rộng: ChatMessage.contact field
│   │   └── chat_repository.dart                    # ← Mở rộng: sendDm thêm contact
│   └── features/chat/
│       ├── contact/                                # ← Mới (UI feature gói trọn)
│       │   └── pick_contact_screen.dart            # modal fullscreen reuse search UI
│       └── widgets/
│           ├── message_bubble.dart                 # ← Mở rộng: branch contentType=contact
│           ├── message_bubble_contact.dart         # ← Mới (card avatar + tên + button "Mở chat")
│           ├── message_composer.dart               # ← Mở rộng: wire nút "..." mở more_actions_sheet
│           └── more_actions_sheet.dart             # ← Mới (bottom sheet 4 action)
└── test/
    └── features/chat/
        ├── contact/
        │   └── pick_contact_screen_test.dart       # widget test
        └── widgets/
            ├── more_actions_sheet_test.dart        # 4 action stub + active
            └── message_bubble_contact_test.dart    # render + tap "Mở chat"

docs-app-chat/
├── api.md                                          # ← Mở rộng: doc contact field trong send body
├── data-model.md                                   # ← Mở rộng: schema messages.contact_*
├── centrifugo-integration.md                       # ← Mở rộng: contact field trong payload
└── roadmap.md                                      # ← Tick 012
```

**Structure Decision**: Web application — đi theo pattern đã thiết lập (008/009/011): backend mở rộng `MessageEntity` + `DmDtos` + `DmService` thay vì tạo package mới; frontend tạo folder feature `features/chat/contact/` cho pick screen + widget bubble riêng. Cross-cutting với DM chỉ qua extension hiện hữu — không tạo coupling khác.

## Complexity Tracking

> Không có violation đối với constitution / CLAUDE.md để track.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |
