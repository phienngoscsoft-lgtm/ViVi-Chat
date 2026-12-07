# Implementation Plan: Message Actions on DM

**Branch**: `003-message-actions` | **Date**: 2026-05-17 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/003-message-actions/spec.md`

## Summary

Mang 10 hành động trên context menu tin nhắn DM lên đúng "ngang hàng" Zalo: 7 mục chưa có persist server-side (Reply / Forward multi-recipient / Bookmark persist / Recall không giới hạn thời gian / Delete-for-me persist / Submenu "Tuỳ chọn khác" / Multi-select batch) sẽ được thêm vào backend với DB schema mới, realtime sync qua kênh `chat:dm:<dmKey>` hiện hữu, và optimistic-update + rollback ở frontend giống pattern Pin/Reaction đã có.

Approach kỹ thuật:
- **Backend Spring Boot** mở rộng 4 package nghiệp vụ mới dưới `chat/`: `recall`, `forward`, `bookmark`, `userstate` (delete-for-me). Reply ref được nhúng vào package `dm` hiện có vì chia sẻ entity `messages` (không tạo package riêng cho 5 cột mới).
- **PostgreSQL Flyway** thêm V5..V9: cột reply ref + recall metadata + forward metadata trong `messages`; bảng mới `message_bookmarks`, `user_message_hidden`, `message_forward_batches`.
- **Frontend Flutter** mở rộng `ChatInteractionsNotifier` cho bookmark/delete-for-me sync; thêm route `/forward` (chọn nhiều recipient), `/bookmarks` (màn "Tin nhắn quan trọng"); thay 3 toast stub bằng API call thật + optimistic.
- **Realtime**: 3 event type mới qua kênh hiện có — `message.recalled`, `message.forwarded` (peer đích nhận `message.created` với `isForwarded=true`), pin event `unpinned` đi kèm khi recall tin đang được ghim.
- **Test-first**: mỗi endpoint mới có IT happy + ≥1 nhánh lỗi (401/403/404/409) theo pattern `@MockBean CentrifugoClient` + Testcontainers Postgres.

## Technical Context

**Language/Version**: Java 17 (backend), Dart 3.x / Flutter 3.11+ (frontend).

**Primary Dependencies**:
- Backend: Spring Boot 3.3.5 (`spring-boot-starter-{web,validation,data-jpa}`), `spring-security-crypto`, `io.jsonwebtoken:jjwt-* 0.12.x`, `flyway-core`, `postgresql`, Lombok.
- Frontend: `flutter_riverpod`, `go_router`, `http`, `flutter_secure_storage`, `centrifuge`.
- Centrifugo v6 cho realtime.

**Storage**: PostgreSQL 15 (compose) / 16 (target). Thêm 3 bảng + thêm cột trong `messages`. Không thay đổi `users`, `conversations`, `conversation_members`.

**Testing**:
- Backend: JUnit 5 + MockMvc + AssertJ + Testcontainers `postgres:16-alpine` qua `@ServiceConnection`; `@MockBean CentrifugoClient` (cần `-Dnet.bytebuddy.experimental=true` cho Java 25). Pattern theo `PinControllerIT`, `ReactionControllerIT`.
- Frontend: `flutter_test` + `mocktail` (cần thêm vào dev_dependencies) + `ProviderScope.override` cho repository fake.

**Target Platform**: Web (Flutter web là target chính theo CLAUDE.md); backend chạy JVM Linux server.

**Project Type**: Web application (frontend Flutter + backend Spring Boot + realtime broker).

**Performance Goals**:
- Reply quote render trong < 100 ms sau khi history page load (đo bằng widget rebuild).
- Recall event lan tới peer < 1 s ở 95% lần đo (theo SC-002).
- Forward batch 20 tin × 10 recipient = 200 message inserts hoàn thành < 2 s ở dev/test (theo SC-004).
- Bookmark list 100 entries trả về < 500 ms.

**Constraints**:
- Mọi endpoint mới phải dùng `ApiException` + `ApiError` JSON envelope (xem `common/`).
- Không hard-code limit trong code — đẩy lên `AppProperties` hoặc constant package-private.
- Backend không gọi repository trực tiếp từ controller (chỉ qua service).
- Frontend không gọi `http` trực tiếp từ widget (chỉ qua repository).
- Migration Flyway `V5__*` → `V9__*` — đặt số tăng dần, không sửa migration cũ.
- Không skip hooks git (--no-verify) khi commit.

**Scale/Scope**:
- Phạm vi mã: ước tính 8–10 file backend mới (5 controller, 5 service, 5 repo, 5 entity/projection, +5 migration); 6–8 file frontend mới (4 widget mới: ForwardScreen, BookmarksScreen, RecalledPlaceholder bubble variant, ForwardLabel; mở rộng `ChatInteractionsNotifier` + `ChatRepository`).
- Tests: ước tính 5 IT class backend × ~10 case/class ≈ 50 cases; 3–5 widget test frontend.
- Migration: 5 file Flyway, mỗi file < 50 dòng.

## Constitution Check

Constitution của repo chưa được ratify (`.specify/memory/constitution.md` còn ở template). Trong khi chờ constitution chính thức, gate được lấy từ **CLAUDE.md "Nguyên tắc cốt lõi (BẮT BUỘC)"** + tiền lệ feature 001/002.

| Gate | Yêu cầu | Trạng thái plan này | Note |
|---|---|---|---|
| **G1. Tách module theo nghiệp vụ** | Mỗi feature là 1 package dưới `com.example.chat`, tự chứa controller/service/repository/dto | ✅ Pass | Thêm 4 package: `recall`, `forward`, `bookmark`, `chat/userstate`. Reply ref nhúng vào `dm` vì share entity. |
| **G2. 4 vai trò rõ** | Controller chỉ HTTP, Service business, Repository data, DTO/Entity tách | ✅ Pass | Mỗi controller mới chỉ map HTTP → service; mọi mutation đi qua service; không lộ entity ra controller |
| **G3. Phụ thuộc 1 chiều** (FE) | `features → data/services → core`, không vòng | ✅ Pass | Thêm route mới ở `core/router.dart`; thêm screen ở `features/forward/`, `features/bookmarks/`; repository ở `data/` |
| **G4. Boundary ở interface** | Service phụ thuộc interface repository, không impl | ✅ Pass | Dùng JPA `Repository` interface như feature 001/002 |
| **G5. Cấu hình qua application.yml** | Không hard-code limit/TTL | ✅ Pass | Bookmark limit (1000), forward batch limit (20×10) đẩy vào `AppProperties` (`app.message-actions.*`) |
| **G6. Idempotent ở chỗ cần** | Recall idempotent, forward batch idempotent theo `clientBatchId` | ✅ Pass | Theo FR-012, FR-027; bảng `message_forward_batches` lưu key |
| **G7. Test ở biên** | Mọi endpoint công khai ≥1 IT happy + ≥1 error | ✅ Pass | Theo FR-041, SC-007 |
| **G8. Không over-engineer** | Không abstraction khi chưa có nhu cầu 2 | ✅ Pass | Không tạo interface generic "MessageAction" — mỗi service làm việc riêng |
| **G9. Bảo mật** | Không lộ text tin recall qua endpoint nào | ✅ Pass | Theo FR-010, SC-005 — repository projection filter `text=null when recalled_at not null` |
| **G10. Frontend optimistic + rollback** | Bookmark/delete-for-me theo pattern Pin/Reaction | ✅ Pass | Mở rộng `ChatInteractionsNotifier`; rollback trong catch block |

**Kết quả Constitution Check**: ✅ PASS — không có vi phạm cần justify.

## Project Structure

### Documentation (this feature)

```text
specs/003-message-actions/
├── plan.md              # This file
├── spec.md
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/
│   └── message-actions-api.yaml   # Phase 1 output (OpenAPI 3 cho 5 endpoint mới + extension shape)
├── checklists/
│   └── requirements.md
└── tasks.md             # Phase 2 output (/speckit-tasks)
```

### Source Code (repository root)

```text
chat-backend/
├── src/main/java/com/example/chat/
│   ├── chat/
│   │   ├── dm/                          # đã có — thêm reply ref fields vào DmDtos.MessagePayload, sendDm có replyTo
│   │   ├── message/                     # đã có MessageEntity — thêm cột recall + reply ref + forward ref
│   │   ├── recall/                      # MỚI: RecallController, RecallService, MessageRecallDtos
│   │   ├── forward/                     # MỚI: ForwardController, ForwardService, ForwardBatchEntity/Repo, ForwardDtos
│   │   ├── bookmark/                    # MỚI: BookmarkController, BookmarkService, MessageBookmarkEntity/Repo, BookmarkDtos
│   │   ├── userstate/                   # MỚI: HiddenMessageController, HiddenMessageService, UserMessageHiddenEntity/Repo, HiddenDtos
│   │   ├── pin/                         # đã có — sửa PinService để auto-unpin trong RecallService gọi
│   │   ├── reaction/                    # đã có — RecallService gọi để cascade xoá reactions
│   │   └── conversation/                # đã có — ConversationsService phải dùng anti-join với user_message_hidden
│   ├── common/                          # đã có — không thay đổi (ApiException codes mới được khai báo trong package gọi)
│   └── config/                          # đã có AppProperties — thêm nested record MessageActionsProperties
└── src/main/resources/db/migration/
    ├── V5__message_recall_and_reply.sql # MỚI: cột recalled_at + reply_to_id + reply_to_snippet + reply_to_sender_name + reply_to_is_recalled vào messages
    ├── V6__message_forward.sql          # MỚI: cột forwarded_from_message_id + forward_batch_id vào messages
    ├── V7__message_bookmarks.sql        # MỚI: bảng message_bookmarks
    ├── V8__user_message_hidden.sql      # MỚI: bảng user_message_hidden
    └── V9__message_forward_batches.sql  # MỚI: bảng message_forward_batches

chat_frontend/
├── lib/
│   ├── data/
│   │   ├── chat_repository.dart         # mở rộng: recall, forward, bookmark, hide
│   │   └── models/
│   │       ├── message.dart             # mở rộng: replyTo, isRecalled, isForwarded
│   │       ├── bookmark_entry.dart      # MỚI
│   │       └── forward_request.dart     # MỚI
│   ├── features/
│   │   ├── chat/
│   │   │   ├── chat_screen.dart         # bỏ 3 toast stub; thêm wire API recall/forward/bookmark/hide
│   │   │   ├── widgets/
│   │   │   │   ├── message_bubble.dart  # render placeholder recall + label "Đã chuyển tiếp"
│   │   │   │   ├── message_context_menu.dart  # ẩn Reply nếu isRecalled; submenu Tuỳ chọn khác
│   │   │   │   ├── reply_preview.dart   # cập nhật khi tin gốc recall mid-flight
│   │   │   │   └── selection_action_bar.dart  # batch hide + forward
│   │   │   └── state/
│   │   │       └── chat_interactions_state.dart  # bookmark/hide chuyển sang sync server
│   │   ├── forward/                     # MỚI
│   │   │   └── forward_screen.dart      # multi-recipient picker (dùng UserRepository + ConversationsRepository)
│   │   └── bookmarks/                   # MỚI
│   │       └── bookmarks_screen.dart    # màn "Tin nhắn quan trọng"
│   └── core/
│       └── router.dart                  # thêm /forward và /bookmarks routes

docs-app-chat/
├── api.md                               # cập nhật: thêm section Recall / Forward / Bookmark / Hide / Reply
└── roadmap.md                           # tick mục tương ứng khi merge
```

**Structure Decision**: Project type "Web application". Backend mở rộng theo nguyên tắc package-per-feature đã chốt trong CLAUDE.md; không tái cấu trúc package cũ. Frontend thêm 2 feature folder mới (`forward/`, `bookmarks/`) song song với `chat/`, không cross-import.

## Complexity Tracking

Không có vi phạm constitution check → bảng trống.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

## Phase 0 — Outline & Research

Đã sinh [research.md](./research.md). Tóm tắt các quyết định:

1. **Cascade khi recall**: dùng JPA `@Transactional` boundary + service orchestration (`RecallService.recall()` gọi `MessageReactionRepository.deleteByMessageId(id)`, `MessagePinRepository.deleteByMessageId(id)`, sau đó publish 2 event Centrifugo). Không dùng DB trigger để tránh ẩn logic.
2. **Reply ref denormalized vào messages** (5 cột: `reply_to_message_id`, `reply_to_snippet`, `reply_to_sender_name`, `reply_to_is_recalled` snapshot, không lưu nội dung tin gốc full): cho phép render quote ngay từ history một lần query, không join. Khi tin gốc recall thì gửi event `message.recalled` + client cập nhật quote → UI re-render placeholder.
3. **Forward multi-recipient atomic**: dùng 1 transaction Spring `@Transactional`, validate trước (self-forward, recalled, recipients exist, conv member), sau đó insert N×M messages + 1 forward_batch row + 1 publish per channel. Nếu validate fail bất kỳ recipient → rollback toàn bộ.
4. **Delete-for-me filter ở repository layer**: viết lại JPQL trong `MessageRepository.findHistory()` và `ConversationSummaryRepository.list()` để LEFT JOIN với `user_message_hidden` và filter `umh.user_id IS NULL` cho caller hiện tại. Không filter ở service layer.
5. **Bookmark limit check trước insert** (race condition rare nhưng có): SELECT count + INSERT cùng transaction; nếu vượt → throw `BOOKMARK_LIMIT_REACHED`. Không dùng DB constraint vì hard-code số trong DB khó đổi.
6. **Idempotency forward**: bảng `message_forward_batches` với UNIQUE INDEX trên `(caller_user_id, client_batch_id)`; INSERT first → SELECT existing nếu duplicate → trả response cũ. Lưu kết quả response (JSON) trong row để retry trả đúng.
7. **Reply tới tin đã recall**: validate ở service `SendMessageService` — nếu `replyToMessage.recalled_at IS NOT NULL` → 409 REPLY_TO_RECALLED. UI cũng hide action nhưng server vẫn validate (defense in depth).

## Phase 1 — Design & Contracts

Artifacts sinh ra cùng plan:

- [data-model.md](./data-model.md) — ER diagram + DDL cho 5 migration + entity/projection mapping.
- [contracts/message-actions-api.yaml](./contracts/message-actions-api.yaml) — OpenAPI 3.0 cho 5 endpoint mới (recall, forward, bookmark CRUD + list, hide single + batch); bổ sung shape `replyToRef` + `forwardedFromMessageId` + `isRecalled` vào response của send/history hiện có.
- [quickstart.md](./quickstart.md) — kịch bản thủ công cho mỗi US (P1 → P3).

### Agent context update

Plan reference trong `CLAUDE.md` (giữa marker `<!-- SPECKIT START -->` / `<!-- SPECKIT END -->` — hoặc dòng "Active feature plan" ở cuối file nếu marker không có) được cập nhật trỏ tới `specs/003-message-actions/plan.md` thay vì `specs/002-dm-conversations-ux/plan.md`.

## Post-Design Constitution Re-check

Sau Phase 1:

- G1, G2, G3, G4: 4 package backend mới đều tách rõ controller/service/repository/dto. Frontend 2 feature folder không cross-import.
- G5: `app.message-actions.bookmark.max-per-user=1000`, `app.message-actions.forward.max-messages-per-batch=20`, `app.message-actions.forward.max-recipients-per-batch=10` — đẩy vào `application.yml` + `AppProperties`.
- G6: Idempotency forward dùng bảng riêng (`message_forward_batches`); recall idempotent qua check `recalled_at IS NOT NULL` ở service trước khi gọi cascade.
- G7: Mỗi endpoint mới có ≥1 happy + ≥1 lỗi (xem contracts/ + sẽ chi tiết trong tasks).
- G8: Không tạo abstraction generic — mỗi service tự chứa logic.
- G9: Repository projection cho `findHistory()` và `findById()` chỉ trả `text` khi `recalled_at IS NULL`; sender cũng nhận `text=null` sau recall (an toàn — không lưu plaintext sau khi đã thu hồi).
- G10: `ChatInteractionsNotifier` mở rộng `toggleBookmark` (call API + rollback) và `hideForMe` (call API + rollback); pattern giống `togglePin`.

**Result**: ✅ PASS — vẫn không có vi phạm.

---

## Stop Point

Plan dừng ở đây. Bước kế tiếp: `/speckit-tasks` để sinh `tasks.md` chia 7 user story thành dependency-ordered tasks. KHÔNG chạy implement trong scope `/speckit-plan`.
