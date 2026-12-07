# Implementation Plan: Panel "Thông tin hội thoại" (Conversation Info Panel)

**Branch**: `013-conversation-info-panel` | **Date**: 2026-05-19 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/013-conversation-info-panel/spec.md`

---

## Summary

Thêm panel "Thông tin hội thoại" cho DM 1-1, gồm 5 khối: Header hồ sơ (avatar/tên/@username/online, icon nickname disabled), Quick Actions (Mute/Pin/CreateGroup disabled), Media gallery (8 ảnh+video mới nhất + Xem tất cả), File (5 file mới nhất + Xem tất cả), Link (5 link mới nhất + Xem tất cả, write-time URL extraction).

**Tiếp cận kỹ thuật**:
- Backend: 2 migration (`V14` pin/mute trên `conversation_members`, `V15` `has_url + first_url` trên `messages`); 3 package mới (`info/`, `media/`, `preferences/`) dưới `chat/conversation/`; mở rộng `DmService.sendDm` để extract URL.
- Frontend: thư mục mới `lib/features/chat/info/` với 11 file (panel widget + 8 sub-widget + 3 fullscreen screen + state); sửa `chat_shell.dart` thành responsive 3 cột (breakpoint 1024px); mở rộng `ChatRepository` 6 method mới; cập nhật `ConversationListItem` hiển thị pin/mute.

---

## Technical Context

| Mục | Giá trị |
|---|---|
| **Language/Version** | Backend: Java 17. Frontend: Dart 3.x / Flutter 3.11+. |
| **Primary Dependencies** | Backend: Spring Boot 3.3.5, spring-boot-starter-{web,data-jpa,validation}, Flyway, PostgreSQL 15, JJWT 0.12, Lombok. Frontend: flutter_riverpod, go_router, http, flutter_secure_storage, centrifuge, url_launcher (mở link). |
| **Storage** | PostgreSQL 15 (compose) — mở rộng schema: `conversation_members`, `messages`. |
| **Testing** | Backend: JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres. Frontend: `flutter test` + `mocktail`. |
| **Target Platform** | Backend: Linux server (port 8080). Frontend: Flutter Web (chrome) + iOS/Android (sau). Responsive ≥1024px ↔ <1024px. |
| **Project Type** | Web application (Spring Boot backend + Flutter frontend), realtime qua Centrifugo. |
| **Performance Goals** | Pin/Mute toggle: <300 ms p95. Media/File/Link section render: <1 s với ≤1000 row trong conversation. Conversation list re-sort sau pin/mute: <1 s. |
| **Constraints** | Reuse JWT app token; mọi endpoint mới phải verify membership (403 nếu không phải member). URL regex chỉ bắt `https?://...` (không hỗ trợ scheme-less). Mute trên client-side: compare `muted_until` với `now()`. |
| **Scale/Scope** | DM 1-1 chỉ. Mỗi conversation tối đa vài ngàn message, vài trăm media/file/link — đủ cho query trực tiếp có index. Không scope nhóm. |

Không còn NEEDS CLARIFICATION (đã chốt trong spec.md bảng C1-C12).

---

## Constitution Check

> Constitution mặc định của repo là template, do đó tham chiếu thực tế là **5 nguyên tắc cốt lõi của [CLAUDE.md](../../CLAUDE.md)** kèm 4 ràng buộc Definition of Done.

### Gates

| Gate | Yêu cầu | Đánh giá ban đầu | Đánh giá sau Phase 1 |
|---|---|---|---|
| **G1 — Tên gọi rõ ràng** | Class/method/biến nói lên ý đồ; không viết tắt | ✅ Tên dự kiến: `ConversationInfoService`, `ConversationPreferencesController`, `pinConversation`, `muteConversation`, `MediaGrid`, `InfoSection`… đều mô tả nghiệp vụ. | ✅ giữ. |
| **G2 — Package theo nghiệp vụ** | Backend không gom `controllers/`, `services/`. Mỗi feature một package. | ✅ Đặt dưới `chat/conversation/{info,media,preferences}/`. | ✅ giữ. |
| **G3 — Tách Controller/Service/Repository/DTO** | Controller không gọi repository trực tiếp; entity ≠ DTO. | ✅ Mỗi package có Controller + Service + Dto record + (nếu cần) repository query method extension. | ✅ giữ. |
| **G4 — Hướng phụ thuộc một chiều FE** | `features → data/services → core` | ✅ `info/` chỉ import từ `data/`. Repository không import widget. | ✅ giữ. |
| **G5 — Không over-engineer** | Không thêm abstraction khi chưa cần | ✅ Không thêm interface "UrlExtractor" — viết hàm static thẳng. Không tách "LinkAggregatorStrategy" — query tự nhiên. | ✅ giữ. |
| **G6 — Boundary ở interface** | Reuse repository facade hiện có | ✅ Tận dụng `MessageRepository`, `ConversationMemberRepository`. | ✅ giữ. |
| **G7 — Test ở biên** | Mỗi endpoint công khai cần ≥1 IT happy + 1 error | ✅ Plan có IT cho mỗi controller mới. | ✅ giữ. |
| **G8 — Có migration Flyway** | Tăng V tuần tự | ✅ V14 + V15. | ✅ giữ. |
| **G9 — Tài liệu API cập nhật** | docs-app-chat/api.md phải có endpoint mới | ✅ Phase 1 tạo contracts/conversation-info-api.yaml + cập nhật api.md trong tasks. | ✅ giữ. |
| **G10 — Bảo mật**: không log secret, không user enumeration, verify membership | ✅ 403 khi không member; không log payload pin/mute. | ✅ giữ. |

**Kết quả**: PASS — không có violation cần justify ở Complexity Tracking.

---

## Project Structure

### Documentation (this feature)

```text
specs/013-conversation-info-panel/
├── plan.md              # file này
├── spec.md              # ✅ đã có
├── research.md          # Phase 0 — sẽ tạo
├── data-model.md        # Phase 1
├── quickstart.md        # Phase 1
├── contracts/
│   └── conversation-info-api.yaml   # OpenAPI 3.0 cho 6 endpoint
├── checklists/
│   └── requirements.md  # ✅ đã có
└── tasks.md             # /speckit-tasks sẽ tạo
```

### Source Code (repository root)

```text
chat-backend/src/main/
├── java/com/example/chat/
│   └── chat/
│       └── conversation/
│           ├── info/                       # MỚI
│           │   ├── ConversationInfoController.java
│           │   ├── ConversationInfoService.java
│           │   └── ConversationInfoDtos.java
│           ├── media/                      # MỚI
│           │   ├── ConversationMediaController.java
│           │   ├── ConversationMediaService.java
│           │   └── ConversationMediaDtos.java
│           ├── preferences/                # MỚI
│           │   ├── ConversationPreferencesController.java
│           │   ├── ConversationPreferencesService.java
│           │   └── ConversationPreferencesDtos.java
│           ├── ConversationEntity.java     # đã có
│           ├── ConversationMemberEntity.java   # sửa: thêm pinned_at, muted_until
│           └── ConversationsController.java    # đã có; sửa: trả isPinned + mutedUntil + sort
│       └── message/
│           ├── MessageEntity.java          # sửa: thêm has_url, first_url
│           ├── MessageRepository.java      # sửa: thêm query method
│           └── UrlExtractor.java           # MỚI — static utility
│       └── dm/
│           └── DmService.java              # sửa: extract URL khi sendDm

chat-backend/src/main/resources/db/migration/
├── V14__conversation_member_pin_mute.sql   # MỚI
└── V15__messages_has_url.sql               # MỚI

chat-backend/src/test/java/com/example/chat/chat/conversation/
├── info/ConversationInfoControllerIT.java         # MỚI
├── media/ConversationMediaControllerIT.java       # MỚI
├── preferences/ConversationPreferencesControllerIT.java   # MỚI
└── (cập nhật ConversationsControllerIT nếu có)

chat-backend/src/test/java/com/example/chat/chat/message/
└── UrlExtractorTest.java                  # MỚI — unit

chat_frontend/lib/
├── core/router.dart                       # sửa: thêm route /chat/:id/info
├── data/
│   ├── chat_repository.dart               # sửa: thêm 6 method
│   └── models/
│       ├── conversation_info.dart         # MỚI
│       ├── conversation_summary.dart      # sửa: thêm isPinned, mutedUntil
│       └── shared_item.dart               # MỚI — model dùng chung cho media/file/link
└── features/chat/
    ├── chat_screen.dart                   # sửa: thêm IconButton info
    ├── chat_shell.dart                    # sửa: responsive 3 cột
    ├── conversations_screen.dart          # sửa: hiển thị pin/mute badge
    └── info/                              # MỚI
        ├── conversation_info_panel.dart
        ├── conversation_info_state.dart   # Riverpod providers
        ├── media_gallery_screen.dart
        ├── files_screen.dart
        ├── links_screen.dart
        └── widgets/
            ├── info_header.dart
            ├── info_quick_actions.dart
            ├── info_section.dart
            ├── media_grid.dart
            ├── file_list_preview.dart
            ├── link_list_preview.dart
            ├── empty_state.dart
            └── mute_duration_sheet.dart

chat_frontend/test/features/chat/info/
├── info_section_test.dart                 # widget test collapse/expand
├── media_grid_test.dart                   # widget test 8 thumbnail + empty
└── conversation_info_state_test.dart      # provider test với mock repo
```

**Structure Decision**: Web application — Spring Boot backend + Flutter frontend. Tuân thủ "package theo nghiệp vụ" (G2): tạo 3 sub-package mới dưới `chat/conversation/` thay vì gom theo layer. Frontend tách feature module `features/chat/info/` độc lập, không thay đổi cấu trúc các feature khác. Migration Flyway tăng tuần tự V14 → V15.

---

## Phase 0 — Research

Đã chốt trong spec.md (bảng Clarifications C1-C12 + Assumptions A1-A10). Phase 0 chủ yếu xác nhận lựa chọn kỹ thuật và liệt kê alternatives đã bác. Xem [research.md](research.md).

---

## Phase 1 — Design & Contracts

Sẽ tạo 3 artifact:

1. **data-model.md** — chi tiết schema delta (V14/V15), DTO mới, các view query mẫu.
2. **contracts/conversation-info-api.yaml** — OpenAPI 3.0 cho 6 endpoint + cập nhật `GET /api/conversations`.
3. **quickstart.md** — hướng dẫn chạy local + verify thủ công các scenario chính.

---

## Phase 2 — Tasks

Sẽ do `/speckit-tasks` sinh ra tasks.md theo dependency order. Ước lượng ~30-35 task chia 4 cụm:
- BE-Schema (V14, V15)
- BE-Endpoint (info, media, files, links, pin, mute + sửa conversations)
- FE-Repository + State (model + provider + repo method)
- FE-UI (chat_shell responsive + panel + 5 widget section + 3 fullscreen screen)
- Test (BE IT + UrlExtractor unit + FE widget test)
- Docs (api.md, roadmap.md)

---

## Complexity Tracking

> Không có violation cần justify. Tất cả gates PASS.
