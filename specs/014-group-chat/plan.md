# Implementation Plan: Group Chat (Nhóm trò chuyện)

**Branch**: `014-group-chat` | **Date**: 2026-05-20 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/014-group-chat/spec.md`

---

## Summary

Triển khai chức năng Nhóm trò chuyện (Group Chat) — user tạo phòng nhiều thành viên (3-100), gửi tin nhắn realtime, quản lý thành viên (thêm/kick/đổi role), với 2 vai trò admin/member. Mở khoá Giai đoạn 3 roadmap và "trả nợ" nút "Tạo nhóm" disabled trong feature 013.

**Tiếp cận kỹ thuật**:
- Backend: 2 migration (`V17` thêm metadata room vào `conversations`, `V18` thêm role+joined_at vào `conversation_members`); package mới `chat/room/` với Room/RoomMember/RoomMessage controller+service+dto; refactor `DmService.sendDm` lõi thành `MessageService` để Room reuse pipeline gửi tin (URL extract, link preview, idempotency).
- Frontend: thư mục mới `lib/features/chat/room/` với create-room screen + room-members screen + widgets (member_picker, room_avatar, role_badge, member_tile); branch DM/ROOM ở các nơi: `chat_screen` (header/bubble/subscribe channel), `conversation_info_panel` (RoomInfoBody), `conversation_tile` (avatar/preview); mở rộng `ChatRepository` ~10 method mới.
- Centrifugo: kênh `chat:room:{roomId}` cấp subscribe-token sau khi verify membership; events `room.member_added`, `room.member_removed`, `room.member_role_changed`, `room.updated`, `room.deleted` cho phép client patch state realtime.

---

## Technical Context

| Mục | Giá trị |
|---|---|
| **Language/Version** | Backend: Java 17. Frontend: Dart 3.x / Flutter 3.11+. |
| **Primary Dependencies** | Backend: Spring Boot 3.3.5, spring-boot-starter-{web,data-jpa,validation}, Flyway, PostgreSQL 15, JJWT 0.12, Lombok. Frontend: flutter_riverpod, go_router, http, flutter_secure_storage, centrifuge. |
| **Storage** | PostgreSQL 15 — mở rộng schema `conversations` + `conversation_members`. Không tạo bảng mới. |
| **Testing** | Backend: JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres. Frontend: `flutter test` + `mocktail`. |
| **Target Platform** | Backend: Linux server (port 8080). Frontend: Flutter Web + Mobile. Reuse responsive 3 cột của feature 013. |
| **Project Type** | Web application (Spring Boot backend + Flutter frontend), realtime qua Centrifugo. |
| **Performance Goals** | Tạo nhóm 100 thành viên: <5 s. Gửi tin trong nhóm 100 thành viên: 95% nhận trong <2 s. Auto-promote admin: atomic trong cùng transaction. Verify membership: <100 ms (index hit). |
| **Constraints** | Reuse JWT app token; mọi endpoint room phải verify membership (403); admin-only endpoint verify role (403); idempotent createRoom theo `clientRoomId`. Nhóm min 3, max 100 thành viên. |
| **Scale/Scope** | MVP nhóm private invite-only. Tối đa 100 thành viên/nhóm. Không scope public room, mention, voice/video call, E2EE. |

Không còn NEEDS CLARIFICATION (đã chốt 13 quyết định trong [research.md](research.md)).

---

## Constitution Check

> Constitution mặc định repo là template; tham chiếu thực tế là **5 nguyên tắc cốt lõi của [CLAUDE.md](../../CLAUDE.md)** + Definition of Done.

### Gates

| Gate | Yêu cầu | Đánh giá ban đầu | Đánh giá sau Phase 1 |
|---|---|---|---|
| **G1 — Tên gọi rõ ràng** | Class/method nói lên ý đồ | ✅ `RoomService`, `RoomMemberController`, `addRoomMembers`, `kickRoomMember`, `autoPromoteOldestMember`, `MemberPicker`, `RoleBadge`. | ✅ giữ. |
| **G2 — Package theo nghiệp vụ** | Mỗi feature một package | ✅ Đặt dưới `chat/room/` (controller+service+dto cùng package). | ✅ giữ. |
| **G3 — Tách Controller/Service/Repository/DTO** | Controller không gọi repository trực tiếp | ✅ RoomController → RoomService → ConversationRepo/ConversationMemberRepo. DTO record riêng. | ✅ giữ. |
| **G4 — Hướng phụ thuộc một chiều FE** | `features → data/services → core` | ✅ `room/` chỉ import `data/`. Repository không import widget. | ✅ giữ. |
| **G5 — Không over-engineer** | Không abstraction khi chưa cần | ✅ Không tạo interface "GroupChatStrategy" hay "AdminAction" pattern. Method service trực tiếp. | ✅ giữ. |
| **G6 — Boundary ở interface** | Reuse facade hiện có | ✅ MessageService lõi (refactor) cho cả DM lẫn Room. ConversationMemberRepository (đã có) reuse. | ✅ giữ. |
| **G7 — Test ở biên** | Mỗi endpoint cần ≥1 IT happy + 1 error | ✅ IT cho RoomController (create/get/update/delete), RoomMemberController (add/kick/role), RoomMessageController (send/list). | ✅ giữ. |
| **G8 — Migration Flyway tăng tuần tự** | V17 → V18 | ✅ Đúng thứ tự, không reorder. | ✅ giữ. |
| **G9 — Tài liệu API cập nhật** | docs-app-chat/api.md có endpoint mới | ✅ Phase 1 tạo `contracts/rooms-api.yaml`; task polish cập nhật `api.md`. | ✅ giữ. |
| **G10 — Bảo mật** | Verify membership, không user enumeration, không log payload sensitive | ✅ 403 cho non-member ở mọi endpoint room. Admin-only check trước thao tác đặc quyền. Không log danh sách userId. | ✅ giữ. |

**Kết quả**: PASS — không violation cần justify ở Complexity Tracking.

---

## Project Structure

### Documentation (this feature)

```text
specs/014-group-chat/
├── plan.md              # ✅ file này
├── spec.md              # ✅ đã có
├── research.md          # ✅ 13 decisions
├── data-model.md        # ✅ V17/V18 + entities + queries
├── quickstart.md        # ✅ manual smoke test 6 phần
├── contracts/
│   └── rooms-api.yaml   # ✅ OpenAPI 3.0 cho 11 endpoint
├── checklists/
│   └── requirements.md  # ✅ all PASS
└── tasks.md             # /speckit-tasks sẽ tạo
```

### Source Code (repository root)

```text
chat-backend/src/main/
├── java/com/example/chat/
│   └── chat/
│       ├── room/                            # MỚI
│       │   ├── RoomController.java
│       │   ├── RoomService.java
│       │   ├── RoomMemberController.java
│       │   ├── RoomMemberService.java
│       │   ├── RoomMessageController.java
│       │   └── RoomDtos.java
│       ├── message/                         # SỬA
│       │   └── MessageService.java          # MỚI — lõi gửi tin tách từ DmService
│       ├── dm/
│       │   └── DmService.java               # SỬA — delegate to MessageService
│       ├── conversation/
│       │   ├── ConversationEntity.java      # SỬA — thêm name, avatarUrl, createdBy, clientRoomId, deletedAt
│       │   ├── ConversationMemberEntity.java # SỬA — thêm role, joinedAt
│       │   └── ConversationsService.java    # SỬA — list trả thêm name/avatarUrl/memberCount/lastSenderName
│       └── centrifugo/
│           └── CentrifugoTokenService.java  # SỬA — verify membership trước cấp subscribe-token
└── resources/db/migration/
    ├── V17__room_metadata.sql               # MỚI
    └── V18__member_role.sql                 # MỚI

chat-backend/src/test/
└── java/com/example/chat/chat/
    ├── room/
    │   ├── RoomControllerIT.java            # MỚI
    │   ├── RoomMemberControllerIT.java      # MỚI
    │   └── RoomMessageControllerIT.java     # MỚI
    └── conversation/
        └── ConversationListSortIT.java      # SỬA — thêm scenario có ROOM

chat_frontend/lib/
├── data/
│   ├── chat_repository.dart                 # SỬA — thêm ~10 method
│   └── models/
│       ├── conversation_summary.dart        # SỬA — thêm name/avatarUrl/memberCount/lastSenderName
│       └── room.dart                        # MỚI — Room, RoomMember class
├── features/chat/
│   ├── room/                                # MỚI
│   │   ├── create_room_screen.dart
│   │   ├── room_members_screen.dart
│   │   ├── room_state.dart
│   │   └── widgets/
│   │       ├── member_picker.dart
│   │       ├── room_avatar.dart
│   │       ├── room_member_tile.dart
│   │       └── role_badge.dart
│   ├── chat_screen.dart                     # SỬA — branch DM/ROOM header + bubble + subscribe channel
│   ├── chat_shell.dart                      # NO CHANGE
│   ├── widgets/
│   │   ├── conversation_tile.dart           # SỬA — branch DM/ROOM avatar + preview format
│   │   ├── message_bubble.dart              # SỬA — show sender info cho ROOM (đầu cụm)
│   │   └── chat_header.dart                 # SỬA — branch DM/ROOM title format
│   └── info/
│       ├── conversation_info_panel.dart     # SỬA — branch DM/ROOM body
│       └── widgets/
│           ├── info_quick_actions.dart      # SỬA — Tạo nhóm wire route + Room quick actions mới
│           └── room_info_body.dart          # MỚI — header room + members section
└── core/
    └── router.dart                          # SỬA — thêm /rooms/new, /rooms/:id/members

chat_frontend/test/
└── features/chat/
    ├── room/
    │   ├── create_room_screen_test.dart     # MỚI
    │   ├── room_members_screen_test.dart    # MỚI
    │   └── room_state_test.dart             # MỚI
    └── info/
        └── conversation_info_panel_room_test.dart  # MỚI — branch DM/ROOM
```

**Structure Decision**: Web application (Option 2) — backend Spring Boot + frontend Flutter. Theo nguyên tắc "package theo nghiệp vụ" của CLAUDE.md, đặt code Room trong `chat/room/` (backend) và `features/chat/room/` (frontend), giữ phụ thuộc một chiều `features → data → core`.

---

## Phase 0 — Research

✅ Hoàn tất. Xem [research.md](research.md):
- R1: Reuse `conversations` table với type=ROOM (không tạo bảng riêng).
- R2: `role VARCHAR(16)` + `joined_at TIMESTAMPTZ` trên `conversation_members`.
- R3: Package `chat/room/` riêng (RoomController + RoomMemberController + RoomMessageController + service + dto).
- R4: Refactor `MessageService` lõi cho cả DM và Room.
- R5: Centrifugo channel `chat:room:{id}` + subscribe-token verify membership.
- R6: Route fullscreen `/rooms/new`.
- R7: MessageBubble cluster theo sender (5 min gap), avatar+name chỉ ở đầu cụm.
- R8: Avatar nhóm placeholder generated client-side; cột `avatar_url` để dành phase 2.
- R9: Soft-delete bằng `deleted_at` (không hard-delete).
- R10: Auto-promote admin cuối trong cùng transaction khi leave.
- R11: 5 event Centrifugo + 2 event system: kênh personal.
- R12: Idempotent createRoom theo `clientRoomId` (partial unique index).
- R13: ConversationSummary mở rộng thêm name/avatarUrl/memberCount/lastSenderName.

---

## Phase 1 — Design & Contracts

✅ Hoàn tất:
- [data-model.md](data-model.md): V17/V18 migration, JPA entity updates (`ConversationEntity` thêm 5 field, `ConversationMemberEntity` thêm 2 field), DTO records, 4 query patterns chính (create/verify/auto-promote/list).
- [contracts/rooms-api.yaml](contracts/rooms-api.yaml): OpenAPI 3.0 cho 11 endpoint (POST/GET/PUT/DELETE rooms, leave, members CRUD, messages send/list).
- [quickstart.md](quickstart.md): Smoke test 6 phần phủ 4 user stories + DM regression + performance.

---

## Phase 2 — Tasks

Sẽ được tạo bởi `/speckit-tasks` từ artifact trên. Dự kiến chia phase:
- Phase 1: Setup (cấu hình migration V17/V18, ChatApplication không thay đổi).
- Phase 2: Foundational (refactor `MessageService` lõi, mở rộng entity, DTO).
- Phase 3 (US1 — P1 MVP): Tạo nhóm + gửi/nhận tin.
- Phase 4 (US2): Quản lý thành viên + admin actions.
- Phase 5 (US3): Info panel cho nhóm + members screen.
- Phase 6 (US4): Conversation list + tile branch type.
- Phase 7: Polish (docs, tests cleanup, manual smoke).

---

## Complexity Tracking

> Không có violation. Section trống.
