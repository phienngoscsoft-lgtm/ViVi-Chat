# Implementation Plan: Sticker Pack

**Branch**: `011-sticker-pack` | **Date**: 2026-05-18 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/011-sticker-pack/spec.md`

## Summary

Cho phép user gửi sticker từ pack hệ thống vào DM 1-1; sticker render như image inline cỡ ≤120×120, không khung bubble. Backend bổ sung 2 entity (sticker_packs, stickers) + cột `messages.sticker_id` (nullable), 2 endpoint catalog (`GET /api/stickers/packs`, `GET /api/stickers/packs/{packId}`), mở rộng request body của endpoint `POST /api/chat/dm/{peerId}/messages` để chấp nhận thêm field optional `stickerId` (mutually exclusive với `text` và `attachment`). Content-type derive ở service (theo pattern 008/009). Frontend thêm `StickerRepository`, `StickerPickerSheet` (bottom sheet, tab pack + tab "Gần đây"), `MessageBubbleSticker` widget, wire icon "Sticker" trong composer action rail (đang stub "Sticker (sắp ra mắt)"). Asset seed bằng SQL migration + script bash copy file lên MinIO bucket `chat-attachments` prefix `sticker/`. Recent stickers lưu local qua `shared_preferences` (≤20 entries, FIFO, scoped theo user_id để chống cross-user leak khi đổi tài khoản trên cùng máy). Cross-cutting (reply/forward/react/bookmark/recall/hide) reuse cơ chế của 003 — không thay đổi business logic riêng cho sticker.

## Technical Context

**Language/Version**: Java 17 (backend Spring Boot 3.3.5), Dart/Flutter 3.11+ (frontend)

**Primary Dependencies**:
- Backend: Spring Boot Web/Data-JPA/Validation; Flyway; JJWT 0.12.x; AWS SDK S3 2.x (reuse 008); Apache Tika (reuse 008, không bắt buộc cho sticker vì asset đã được admin verify trước khi seed); reactor-core (publish Centrifugo)
- Frontend: `flutter_riverpod`, `http`, `cached_network_image` (reuse 008), `shared_preferences` (đã có), `centrifuge`. **KHÔNG** thêm dep mới.

**Storage**:
- Postgres (Flyway): 2 bảng mới `sticker_packs`, `stickers`; 1 cột mới `messages.sticker_id` (nullable, soft FK).
- MinIO bucket `chat-attachments` (reuse 008), prefix mới `sticker/{packSlug}/{stickerId}.{ext}`.
- Client persistence: `shared_preferences` key `sticker_recent_<userId>` (JSON array string).

**Testing**:
- Backend: JUnit 5 + MockMvc + AssertJ; integration test với Testcontainers Postgres (mọi endpoint mới). Unit cho service / repository / domain logic. `@DisplayName` tiếng Việt + `@Nested` nhóm (theo CLAUDE.md).
- Frontend: `flutter_test` cho widget (picker sheet render, bubble sticker), `mocktail` mock repository, unit cho parser/state.

**Target Platform**:
- Backend: container Linux (Spring Boot fat jar) chạy local qua `make backend`.
- Frontend: Flutter Web (Chrome primary), Flutter macOS/iOS/Android (best-effort, không tối ưu riêng).

**Project Type**: Web application — backend Spring Boot REST + frontend Flutter, có realtime gateway Centrifugo riêng.

**Performance Goals**:
- Gửi sticker → render ở peer p95 < 1.5s LAN (SC-001).
- Picker mở (cache hit) < 300ms; cold (network) < 800ms (SC-002).
- Backend endpoint catalog `GET /api/stickers/packs` p95 < 100ms (DB-only, không IO storage).
- Endpoint send sticker p95 < 200ms (giống path text hiện tại).

**Constraints**:
- KHÔNG thêm dep FE mới.
- Migration KHÔNG tách thành 2 file rời (V12 + V13) — gộp 1 file V12 vì cùng feature, dễ rollback nếu plan đổi.
- Asset seed phải qua script idempotent (chạy nhiều lần không double-insert).
- Recent sticker scope theo `userId` để chống cross-user leak khi share máy.
- Sticker file ≤ 200KB/file để đảm bảo render nhanh trên Flutter Web (CachedNetworkImage).

**Scale/Scope**:
- v1: 1–2 pack mặc định, ~16 sticker/pack, ~32 sticker total.
- Không phân trang trong endpoint chi tiết pack (vì max ~16/pack).
- Bảng `stickers` ước lượng ≤ 100 rows cả vòng đời v1.
- Số message kèm sticker dự kiến không vượt đáng kể so với message text.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution file (`.specify/memory/constitution.md`) vẫn còn ở template state — KHÔNG có gate cụ thể. Tuân theo `CLAUDE.md` của project (đã thiết lập nguyên tắc cốt lõi #1–#5) làm chuẩn ràng buộc:

- ✅ **Đặt tên rõ ràng**: `StickerPack`, `StickerPickerSheet`, `MessageBubbleSticker` — đọc tên là hiểu nhiệm vụ.
- ✅ **Một hàm một việc**: service tách rõ controller (HTTP) / service (business) / repository (data) cho mỗi entity.
- ✅ **Package theo feature**: `chat-backend/.../chat/sticker/` (Controller/Service/Repository/Entity/Dtos) — không gom vào `controllers/`.
- ✅ **DTO ≠ Entity**: dùng record cho DTO; entity riêng cho JPA.
- ✅ **Idempotency**: reuse `clientMessageId` cho send sticker; SQL seed idempotent qua `ON CONFLICT DO NOTHING`.
- ✅ **Không over-engineer**: KHÔNG tạo interface `StickerService` nếu chưa có nhu cầu thứ 2; KHÔNG tạo abstraction strategy cho content-type (vẫn switch field non-null).
- ✅ **Code dễ xoá**: feature tự đóng gói trong package `sticker/` + thư mục FE `features/chat/sticker/`. Migration là file mới (rollback bằng revert + new migration để drop bảng).

Không có violation cần justify.

## Project Structure

### Documentation (this feature)

```text
specs/011-sticker-pack/
├── spec.md              # Feature specification (done)
├── plan.md              # This file
├── research.md          # Phase 0 — kỹ thuật decision (created below)
├── data-model.md        # Phase 1 — entity + schema (created below)
├── quickstart.md        # Phase 1 — manual e2e (created below)
├── contracts/           # Phase 1 — API + payload (created below)
│   └── stickers-api.yaml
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
    │   │   │   ├── sticker/                        # ← Mới (package theo feature)
    │   │   │   │   ├── StickerController.java
    │   │   │   │   ├── StickerService.java
    │   │   │   │   ├── StickerRepository.java
    │   │   │   │   ├── StickerPackRepository.java
    │   │   │   │   ├── StickerPackEntity.java
    │   │   │   │   ├── StickerEntity.java
    │   │   │   │   └── StickerDtos.java
    │   │   │   ├── dm/
    │   │   │   │   ├── DmDtos.java                 # ← Mở rộng: SendMessageRequest thêm stickerId, MessagePayload thêm stickerRef
    │   │   │   │   └── DmService.java              # ← Mở rộng: validate + persist stickerId, JOIN khi serialize
    │   │   │   └── message/
    │   │   │       ├── MessageContentType.java     # ← Mở rộng: thêm STICKER
    │   │   │       └── MessageEntity.java          # ← Mở rộng: thêm cột sticker_id
    │   │   └── ...
    │   └── resources/
    │       └── db/migration/
    │           └── V12__sticker_packs_and_messages_sticker_ref.sql   # ← Mới (gộp)
    └── test/
        └── java/com/example/chat/chat/sticker/
            ├── StickerControllerIT.java
            ├── StickerServiceTest.java
            └── DmServiceStickerIT.java             # send sticker via /messages

chat_frontend/
└── lib/
│   ├── data/
│   │   ├── models/
│   │   │   ├── sticker_pack.dart                   # ← Mới
│   │   │   └── sticker.dart                        # ← Mới
│   │   ├── sticker_repository.dart                 # ← Mới
│   │   └── chat_repository.dart                    # ← Mở rộng: sendDm thêm stickerId
│   └── features/chat/
│       ├── sticker/                                # ← Mới (UI feature gói trọn)
│       │   ├── sticker_picker_sheet.dart
│       │   └── state/
│       │       └── recent_sticker_repository.dart  # local persistence
│       └── widgets/
│           ├── message_bubble.dart                 # ← Mở rộng: branch contentType=sticker
│           ├── message_bubble_sticker.dart         # ← Mới
│           └── message_composer.dart               # ← Mở rộng: wire onPickSticker
└── test/
    └── features/chat/
        ├── sticker/
        │   ├── recent_sticker_repository_test.dart
        │   └── sticker_picker_sheet_test.dart
        └── widgets/
            └── message_bubble_sticker_test.dart

scripts/
└── seed-stickers.sh                                # ← Mới: bash idempotent (copy file → MinIO + execute SQL insert)

docs-app-chat/
├── api.md                                          # ← Mở rộng: doc 2 endpoint catalog + sticker trong send body
├── data-model.md                                   # ← Mở rộng: schema sticker_packs/stickers
├── centrifugo-integration.md                       # ← Mở rộng: stickerRef trong payload
└── roadmap.md                                      # ← Tick 011
```

**Structure Decision**: Web application — phân chia backend/frontend đã có trong repo, mỗi side đi theo `package theo feature` (backend) / `feature folder` (frontend). Không tách monorepo / workspace mới. Sticker là feature mới hoàn toàn → nằm trong package `chat/sticker/` (backend) và `features/chat/sticker/` (frontend). Cross-cutting với DM chỉ qua extension `DmDtos`/`DmService`/`MessageEntity` — không tạo cross-package coupling khác.

## Complexity Tracking

> Không có violation đối với constitution / CLAUDE.md để track.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |
