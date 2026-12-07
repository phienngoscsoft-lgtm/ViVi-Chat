# Implementation Plan: Bình chọn & Hỏi–Đáp trong cuộc gọi (Polls / Q&A)

**Branch**: `022-call-polls-qa` | **Date**: 2026-07-21 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/022-call-polls-qa/spec.md`

## Summary

Bổ sung cho cuộc gọi LiveKit đang có (feature 017/021) khả năng **bình chọn nhanh (Poll)** và **Hỏi–Đáp (Q&A)** trong phiên gọi. Host (= người khởi tạo cuộc gọi) tạo/đóng poll và đánh dấu câu hỏi đã trả lời; participant bỏ phiếu (khoá sau khi gửi), đặt câu hỏi và upvote. Dữ liệu **lưu bền trong Postgres** để giữ toàn vẹn kết quả; sự kiện realtime đẩy qua **Outbox → Centrifugo** tới kênh `system:{userId}` của từng participant (tái dùng đúng cơ chế `publishCallStatus` để cả khách được mời — không sub kênh hội thoại — vẫn nhận được).

Kỹ thuật cốt lõi: một **feature package backend mới `chat/call/interaction`** (poll + Q&A scope theo `call_id`), tách khỏi feature poll-hội-thoại sẵn có (`chat/poll`) vì khác vòng đời (host-only, khoá phiếu, auto-close khi call kết thúc, phát tới tập participant cuộc gọi). Frontend thêm repository + models + các sheet UI trong `features/call/`, đấu vào `call_controller`/`call_state` đã có.

## Technical Context

**Language/Version**: Java 17 (backend), Dart 3.x / Flutter 3.11+ (frontend)

**Primary Dependencies**: Spring Boot 3.3.5 (`spring-boot-starter-{web,validation,data-jpa}`), Flyway, PostgreSQL driver; Flutter `flutter_riverpod`, `go_router`, `package:http`, `centrifuge`. Realtime qua Centrifugo v6. Media plane LiveKit (không đụng tới trong feature này).

**Storage**: PostgreSQL — 5 bảng mới qua Flyway `V44__call_poll_qa.sql` (`call_polls`, `call_poll_options`, `call_poll_votes`, `call_questions`, `call_question_upvotes`).

**Testing**: Backend JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres (integration test hậu tố `IT`). Frontend `flutter test` + `mocktail`.

**Target Platform**: Backend Linux server (:8080); Frontend Flutter web + Android/iOS (feature này không phụ thuộc nền tảng riêng — thuần REST + realtime + UI).

**Project Type**: Web/mobile app 3 thành phần (`chat_frontend ⇄ chat-backend ⇄ centrifugo`).

**Performance Goals**: Poll/Q&A realtime tới mọi participant ≤ 2s (SC-001, SC-002, SC-006). Quy mô ≤ 8 participant/cuộc gọi (không đổi `maxParticipants`).

**Constraints**: Backend là nguồn sự thật; frontend không tự suy diễn kết quả. Idempotent: 1 phiếu/(user+poll), 1 upvote/(user+question). Phiếu khoá sau submit. Auto-close poll khi call kết thúc. Không log PII/nội dung nhạy cảm.

**Scale/Scope**: 6 REST endpoint (4 poll-liên-quan + Q&A), 6 loại sự kiện realtime, 5 bảng, ~3–4 sheet UI Flutter. Không thay đổi giới hạn người tham gia.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| I. Code rõ ràng | ✅ | Tên miền rõ (`CallPoll`, `CallQuestion`); hằng số giới hạn (độ dài câu hỏi/phương án, số phương án) đẩy vào `@ConfigurationProperties`. |
| II. Module theo nghiệp vụ | ✅ | Backend: package mới `com.example.chat.chat.call.interaction` tự chứa controller/service/repository/dto/entity. Frontend: gói trong `data/` + `features/call/`. |
| III. Dễ mở rộng | ✅ | Service phụ thuộc repository interface; realtime qua `OutboxService` sẵn có; giới hạn qua config, không hard-code. |
| IV. Không over-engineer / không trùng lặp | ⚠️→✅ | Có feature poll-hội-thoại (`chat/poll`) trùng *hình dạng* dữ liệu. Quyết định: **không tái dùng** vì khác vòng đời/hành vi (xem [research.md](research.md) R1) — mirror schema shape nhưng scope theo call, giữ mỗi module dễ xoá. Được ghi nhận, không phải vi phạm. |
| V. Bảo mật | ✅ | Không secret mới; không log nội dung câu hỏi/phiếu. Quyền host kiểm ở service. |
| VI. Test ở biên (NON-NEGOTIABLE) | ✅ | Mỗi endpoint có ≥1 IT (happy + error path), `@DisplayName` tiếng Việt, trace `// FR-xxx`. Widget test cho sheet UI. |
| VII. Vietnamese-first | ✅ | Spec/plan/docs + `@DisplayName` tiếng Việt; định danh code tiếng Anh. |

**Kết luận**: PASS. Không có vi phạm cần ghi vào Complexity Tracking (điểm IV đã được biện giải trong research.md, giữ ranh giới module sạch).

## Project Structure

### Documentation (this feature)

```text
specs/022-call-polls-qa/
├── plan.md              # This file
├── spec.md              # Feature spec (đã clarify)
├── research.md          # Phase 0 — quyết định kiến trúc
├── data-model.md        # Phase 1 — 5 bảng + entity
├── quickstart.md        # Phase 1 — cách chạy & smoke test
├── contracts/
│   ├── rest-api.md      # REST endpoint call poll/qa
│   └── realtime-events.md  # Envelope sự kiện Centrifugo
└── checklists/
    └── requirements.md  # Từ /speckit-specify
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/chat/call/interaction/   # PACKAGE MỚI
├── CallPollController.java          # REST /api/calls/{callId}/polls...
├── CallQuestionController.java      # REST /api/calls/{callId}/questions...
├── CallPollService.java            # tạo/vote/close/auto-close, quyền host, idempotent
├── CallQuestionService.java        # đặt/answer/upvote, idempotent
├── CallInteractionRealtimePublisher.java  # đẩy Outbox → system:{userId} mọi participant
├── CallPollEntity.java             # + CallPollOptionEntity, CallPollVoteEntity
├── CallQuestionEntity.java         # + CallQuestionUpvoteEntity
├── CallPollRepository.java         # + option/vote/question/upvote repositories
├── CallInteractionDtos.java        # record request/response (không lộ entity)
└── CallInteractionProperties.java  # @ConfigurationProperties giới hạn

chat-backend/src/main/resources/db/migration/
└── V44__call_poll_qa.sql           # 5 bảng mới

chat-backend/src/test/java/com/example/chat/chat/call/interaction/
├── CallPollControllerIT.java
└── CallQuestionControllerIT.java

chat_frontend/lib/data/
├── call_interaction_repository.dart     # REST client (MỚI)
└── models/call_interaction.dart         # CallPoll, PollOption, PollResults, CallQuestion (MỚI)

chat_frontend/lib/features/call/
├── call_controller.dart                 # +state poll/qa, route realtime event (SỬA)
├── call_state.dart                      # + activePoll, questions (SỬA)
└── widgets/
    ├── poll_create_sheet.dart           # host tạo poll (MỚI)
    ├── poll_sheet.dart                  # vote + kết quả realtime (MỚI)
    └── qa_sheet.dart                    # đặt câu hỏi + upvote + answer (MỚI)

chat_frontend/lib/features/call/widgets/call_controls.dart  # + nút mở Poll/Q&A trong menu "…" (SỬA)

chat_frontend/test/
├── data/call_interaction_repository_test.dart
└── features/call/poll_sheet_test.dart / qa_sheet_test.dart
```

**Structure Decision**: Backend theo nguyên tắc II — feature package con `chat/call/interaction` tự chứa 4 vai trò, đặt cạnh `chat/call` (cùng bounded context cuộc gọi) nhưng tách khỏi `chat/poll` (poll-hội-thoại) vì khác vòng đời. Frontend theo `data/ → features/call/`, tái dùng `call_controller`/`call_state`/`centrifugo` đã có; không tạo util chung.

## Complexity Tracking

> Không có vi phạm Constitution cần biện giải. Điểm IV (trùng hình dạng với `chat/poll`) đã được phân tích và chấp nhận trong [research.md](research.md) R1 với ranh giới module rõ ràng — không phải là thêm abstraction thừa mà là tách hai vòng đời khác nhau.
