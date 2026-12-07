---
description: "Task list — Bình chọn & Hỏi–Đáp trong cuộc gọi (022)"
---

# Tasks: Bình chọn & Hỏi–Đáp trong cuộc gọi (Polls / Q&A)

**Input**: Design documents từ `specs/022-call-polls-qa/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/)

**Tests**: Bắt buộc theo Constitution VI — mỗi endpoint công khai có ≥1 integration test (happy + 1 error path), `@DisplayName` tiếng Việt, trace `// FR-xxx`.

**Organization**: Theo user story để triển khai/kiểm độc lập. MVP = US1 (Poll).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong).
- **[Story]**: US1 (Poll) / US2 (Q&A) / US3 (Upvote).

---

## Phase 1: Setup (Shared Infrastructure)

- [X] T001 [P] Tạo package backend `chat-backend/src/main/java/com/example/chat/chat/call/interaction/` + `CallInteractionProperties.java` (`@ConfigurationProperties(prefix="app.call.interaction")`: question-max-length, option-max-length, min/max-options, question.text-max-length).
- [X] T002 [P] Khai báo mặc định giới hạn trong `chat-backend/src/main/resources/application.yml` (block `app.call.interaction`) + đăng ký properties (theo cách `config/AppProperties.java` / `@EnableConfigurationProperties` hiện có).
- [X] T003 [P] Tạo `chat_frontend/lib/data/models/call_interaction.dart` — model rỗng có field: `CallPoll`, `PollOption`, `OptionResult`, `PollView`(gồm myVote), `CallQuestion`/`QuestionView`.

---

## Phase 2: Foundational (Blocking Prerequisites)

**⚠️ CRITICAL**: Hoàn tất Phase này trước khi bắt đầu bất kỳ user story nào.

- [X] T004 Flyway migration `chat-backend/src/main/resources/db/migration/V44__call_poll_qa.sql` — 5 bảng `call_polls`, `call_poll_options`, `call_poll_votes`, `call_questions`, `call_question_upvotes` + index + CHECK/PK ghép đúng [data-model.md](data-model.md).
- [X] T005 [P] Entities poll trong package interaction: `CallPollEntity.java`, `CallPollOptionEntity.java`, `CallPollVoteEntity.java` (PK ghép `@IdClass`/`@EmbeddedId` theo (option_id,user_id)).
- [X] T006 [P] Entities Q&A: `CallQuestionEntity.java`, `CallQuestionUpvoteEntity.java` (PK ghép (question_id,user_id)).
- [X] T007 [P] Repositories poll: `CallPollRepository`, `CallPollOptionRepository`, `CallPollVoteRepository` (query: poll đang mở theo callId; kiểm tồn tại phiếu theo (pollId,userId); đếm phiếu theo option).
- [X] T008 [P] Repositories Q&A: `CallQuestionRepository` (list theo callId sắp xếp upvoteCount desc, createdAt), `CallQuestionUpvoteRepository`.
- [X] T009 `CallInteractionDtos.java` — record request/response theo [contracts/rest-api.md](contracts/rest-api.md) (CreatePollRequest, VoteRequest, PollView, OptionResult, AskQuestionRequest, UpvoteRequest, AnswerRequest, QuestionView). Không lộ entity.
- [X] T010 `CallInteractionRealtimePublisher.java` — helper `broadcast(call, type, payload)`: lấy participant JOINED/RINGING từ `CallParticipantRepository`, lặp `outboxService.saveEvent(ChannelNames.system(pid), envelope)` với envelope versioned `{v,type,callId,ts,payload}` ([contracts/realtime-events.md](contracts/realtime-events.md)).
- [X] T011 [P] `chat_frontend/lib/data/call_interaction_repository.dart` — REST client 7 endpoint (`createPoll/vote/closePoll/getPolls`, `askQuestion/upvote/answer/getQuestions`) qua `api_client.dart`.
- [X] T012 `chat_frontend/lib/features/call/call_state.dart` — thêm `activePoll`, `pollHistory`, `questions`; `call_controller.dart` — route realtime `call.poll.*`/`call.qa.*` từ kênh `system:{userId}` đã lắng nghe (parse envelope, khử trùng theo id).
- [X] T013 `chat_frontend/lib/features/call/widgets/call_controls.dart` — thêm mục menu "…" mở Poll/Q&A (chỉ điều hướng sheet, nội dung ở các story).

**Checkpoint**: Hạ tầng dữ liệu + realtime + khung FE sẵn sàng.

---

## Phase 3: User Story 1 - Bình chọn nhanh (Priority: P1) 🎯 MVP

**Goal**: Host tạo poll → participant vote (khoá sau submit) → kết quả realtime → host/auto đóng.

**Independent Test**: Cuộc gọi 2+ người, tạo poll, vote, thấy kết quả ≤2s cho mọi người; đóng poll chốt kết quả.

### Tests (viết trước, phải FAIL)

- [X] T014 [P] [US1] `chat-backend/src/test/java/com/example/chat/chat/call/interaction/CallPollControllerIT.java` — nhóm "Tạo poll": happy (host, 200 + options voteCount=0); 403 non-host; 409 khi đã có poll mở; 400 validation (câu hỏi rỗng / <2 option). `// FR-001,002,006,014`.
- [X] T015 [P] [US1] `CallPollControllerIT` — nhóm "Bỏ phiếu": happy single (200 + voteCount tăng); 409 khoá khi vote lần 2; 409 khi poll đã đóng; 400 số option sai type. `// FR-003,004`.

### Implementation

- [X] T016 [US1] `CallPollService.createPoll` — kiểm host (`call.initiatorId`), one-open (R6→409), validate độ dài/số option qua properties.
- [X] T017 [US1] `CallPollService.vote` — idempotent + khoá sau submit (đã có phiếu (pollId,userId)→409), single=1 option / multiple≥1, chỉ khi `closed=false`, tổng hợp `OptionResult`.
- [X] T018 [US1] `CallPollService.close` + `closeAllOpenPolls(callId)` (idempotent).
- [X] T019 [US1] `CallPollController` — `POST /api/calls/{callId}/polls`, `/{pollId}/vote`, `/{pollId}/close`, `GET /polls` (activePoll+history+myVote).
- [X] T020 [US1] Phát realtime `call.poll.opened`/`results`/`closed` qua `CallInteractionRealtimePublisher` trong service.
- [X] T021 [US1] Hook auto-close trong `chat-backend/.../chat/call/CallLifecycleService.java` — tại điểm set `calls.status='ended'` gọi `callPollService.closeAllOpenPolls(callId)` (một dòng orchestration, R4). Giữ tối thiểu.
- [X] T022 [P] [US1] `chat_frontend/lib/features/call/widgets/poll_create_sheet.dart` — host nhập câu hỏi + chọn kiểu single/multiple + thêm/xoá phương án, gọi repository.
- [X] T023 [P] [US1] `chat_frontend/lib/features/call/widgets/poll_sheet.dart` — hiển thị poll, vote, khoá sau vote, cập nhật kết quả realtime; lấy snapshot qua `getPolls` khi mở (FR-015/016).
- [X] T024 [US1] Đấu poll vào `call_controller`/`call_state` (mở sheet khi nhận `call.poll.opened`) + `chat_frontend/test/features/call/poll_sheet_test.dart` (widget test vote + khoá).

**Checkpoint**: US1 chạy độc lập — MVP xong.

---

## Phase 4: User Story 2 - Hỏi–Đáp (Priority: P2)

**Goal**: Participant gửi câu hỏi text; mọi người thấy realtime; host đánh dấu đã trả lời.

**Independent Test**: Gửi câu hỏi → mọi người thấy ≤2s; host mark answered → trạng thái đổi cho mọi người.

### Tests

- [X] T025 [P] [US2] `chat-backend/src/test/java/com/example/chat/chat/call/interaction/CallQuestionControllerIT.java` — nhóm "Đặt câu hỏi": happy (200 + xuất hiện trong GET); 400 rỗng/quá dài; 403 non-participant. `// FR-009,010`.
- [X] T026 [P] [US2] `CallQuestionControllerIT` — nhóm "Đánh dấu trả lời": happy (host, answered=true); 403 non-host. `// FR-012,014`.

### Implementation

- [X] T027 [US2] `CallQuestionService.ask` (validate độ dài) + `answer` (kiểm host, idempotent).
- [X] T028 [US2] `CallQuestionController` — `POST /api/calls/{callId}/questions`, `/{questionId}/answer`, `GET /questions`.
- [X] T029 [US2] Phát realtime `call.qa.created` / `call.qa.updated` (answered) qua publisher.
- [X] T030 [P] [US2] `chat_frontend/lib/features/call/widgets/qa_sheet.dart` — ô nhập câu hỏi + danh sách + nút "đã trả lời" (chỉ host thấy); snapshot qua `getQuestions` khi mở.
- [X] T031 [US2] Đấu Q&A vào `call_controller`/`call_state` + `chat_frontend/test/features/call/qa_sheet_test.dart` (gửi câu hỏi + cập nhật answered).

**Checkpoint**: US1 + US2 độc lập.

---

## Phase 5: User Story 3 - Upvote ưu tiên câu hỏi (Priority: P3)

**Goal**: Participant upvote câu hỏi (idempotent, rút lại được); danh sách xếp theo upvote.

**Independent Test**: Nhiều người upvote một câu → số upvote tăng, câu xếp lên trên; upvote lại không tăng thêm.

### Tests

- [X] T032 [P] [US3] `CallQuestionControllerIT` — nhóm "Upvote": happy (upvoteCount tăng, upvotedByMe=true); idempotent (upvote lại không tăng); rút lại (giảm); GET xếp theo upvoteCount desc. `// FR-013a,013b`.

### Implementation

- [X] T033 [US3] `CallQuestionService.upvote(userId, questionId, up)` — thêm/xoá dòng `call_question_upvotes` + cập nhật `upvote_count` cùng transaction; idempotent.
- [X] T034 [US3] `CallQuestionController` — `POST /api/calls/{callId}/questions/{questionId}/upvote`; đảm bảo `GET /questions` xếp `upvoteCount desc, createdAt` + trả `upvotedByMe`.
- [X] T035 [US3] Phát realtime `call.qa.updated` khi upvote đổi qua publisher.
- [X] T036 [US3] Nút upvote + số đếm trong `qa_sheet.dart` (`upvotedByMe`) + bổ sung widget test upvote trong `qa_sheet_test.dart`.

**Checkpoint**: Cả 3 story độc lập.

---

## Phase 6: Polish & Cross-Cutting

- [X] T037 [P] Cập nhật `docs-app-chat/api.md` — nhóm endpoint call poll/Q&A + quy ước lỗi; `docs-app-chat/roadmap.md` đánh dấu GĐ3.
- [X] T038 [P] Cập nhật `docs-app-chat/centrifugo-integration.md` — mô tả sự kiện `call.poll.*` / `call.qa.*` trên kênh `system:{userId}`.
- [X] T039 `dart format .`; `make backend-test` + `make frontend-test` xanh; `mvn verify`.
- [ ] T040 Chạy [quickstart.md](quickstart.md) smoke 2 thiết bị (gồm 1 khách được mời) đối chiếu SC-001..SC-006.

---

## Dependencies & Execution Order

- **Setup (P1)** → **Foundational (P2)** BLOCKS mọi story. US1→US2→US3 theo ưu tiên (hoặc song song sau P2 nếu đủ người).
- **Trong story**: test trước (FAIL) → service → controller/endpoint → realtime → FE → wire+widget test.
- **Điểm nối liên story**: US2 và US3 cùng chạm `CallQuestionService`/`qa_sheet.dart` → làm US2 trước, US3 mở rộng (không phá US2).
- **Foundational lưu ý**: bảng upvote nằm ở V44 (T004) nhưng logic upvote ở US3 — migration đủ 5 bảng ngay từ đầu để tránh sửa schema nhiều lần.

## Parallel Opportunities

- Setup: T001–T003 song song.
- Foundational: T005–T008, T011 song song (khác file); T009,T010,T012,T013 sau khi entity/repo có.
- US1 tests T014,T015 song song; FE T022,T023 song song với BE.
- Sau Phase 2, ba story có thể chia người làm song song (chú ý điểm nối US2/US3).

## Implementation Strategy

1. Phase 1 + 2 → nền tảng.
2. Phase 3 (US1) → **STOP & VALIDATE** MVP (poll chạy end-to-end 2 máy).
3. Phase 4 (US2) → validate Q&A.
4. Phase 5 (US3) → validate upvote.
5. Phase 6 polish + smoke đối chiếu Success Criteria.

## Notes

- [P] = khác file, không phụ thuộc. Commit sau mỗi task/nhóm hợp lý.
- Backend là nguồn sự thật: FE không tự cộng trừ voteCount/upvoteCount.
- Không log nội dung câu hỏi/phiếu (Constitution V).
