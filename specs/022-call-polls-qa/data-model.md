# Data Model — Bình chọn & Hỏi–Đáp trong cuộc gọi (022)

Phase 1 output. 5 bảng mới trong Flyway `V44__call_poll_qa.sql`. Quy ước theo tiền lệ V42 (poll-hội-thoại) và V43 (call): id `VARCHAR(64)` dạng `<prefix>_<ULID>`, thời gian `TIMESTAMPTZ DEFAULT now()`, xoá theo cascade từ call.

## Sơ đồ quan hệ

```text
calls (V43)
  └─1:N─ call_polls ──1:N─ call_poll_options ──1:N─ call_poll_votes
  └─1:N─ call_questions ──1:N─ call_question_upvotes
```

Poll và Question đều tham chiếu `call_id` (FK `calls(id) ON DELETE CASCADE`) → khi call bị xoá, mọi tương tác đi kèm bị dọn.

---

## Bảng

### `call_polls`
| Cột | Kiểu | Ràng buộc | Ghi chú |
|---|---|---|---|
| `id` | VARCHAR(64) | PK | `cpoll_<ULID>` |
| `call_id` | VARCHAR(64) | NOT NULL, FK calls(id) ON DELETE CASCADE | scope theo cuộc gọi |
| `creator_id` | VARCHAR(64) | NOT NULL, FK users(id) | phải = `calls.initiator_id` (host, kiểm ở service) |
| `question` | VARCHAR(500) | NOT NULL | độ dài tối đa qua config |
| `poll_type` | VARCHAR(8) | NOT NULL, CHECK IN ('single','multiple') | R1/clarify |
| `closed` | BOOLEAN | NOT NULL DEFAULT false | |
| `created_at` | TIMESTAMPTZ | NOT NULL DEFAULT now() | |
| `closed_at` | TIMESTAMPTZ | NULL | set khi đóng / auto-close |

Index: `idx_call_polls_call ON call_polls(call_id)`. Ràng buộc "một poll mở/lúc" kiểm ở service (R6), không dùng partial unique index để giữ được thông điệp nghiệp vụ.

### `call_poll_options`
| Cột | Kiểu | Ràng buộc | Ghi chú |
|---|---|---|---|
| `id` | VARCHAR(64) | PK | `cpopt_<ULID>` |
| `poll_id` | VARCHAR(64) | NOT NULL, FK call_polls(id) ON DELETE CASCADE | |
| `text` | VARCHAR(200) | NOT NULL | độ dài tối đa qua config |
| `position` | INTEGER | NOT NULL DEFAULT 0 | thứ tự hiển thị |

Index: `idx_call_poll_options_poll ON call_poll_options(poll_id, position)`.

### `call_poll_votes`
| Cột | Kiểu | Ràng buộc | Ghi chú |
|---|---|---|---|
| `poll_id` | VARCHAR(64) | NOT NULL, FK call_polls(id) ON DELETE CASCADE | denormalize để query nhanh + kiểm khoá |
| `option_id` | VARCHAR(64) | NOT NULL, FK call_poll_options(id) ON DELETE CASCADE | |
| `user_id` | VARCHAR(64) | NOT NULL, FK users(id) ON DELETE CASCADE | |
| `created_at` | TIMESTAMPTZ | NOT NULL DEFAULT now() | |
| | | **PK (option_id, user_id)** | idempotent theo phương án + người |

Index: `idx_call_poll_votes_poll_user ON call_poll_votes(poll_id, user_id)` — phục vụ kiểm "user đã bỏ phiếu poll này chưa" (khoá sau submit, R3) và tổng hợp kết quả.

**Quy tắc phiếu (service)**:
- `single`: submit đúng 1 `option_id`.
- `multiple`: submit ≥1 `option_id` cùng poll, ghi trong 1 transaction.
- **Khoá**: nếu đã tồn tại bất kỳ dòng nào cho `(poll_id, user_id)` → từ chối submit mới (không đổi phiếu).
- Chỉ nhận phiếu khi `closed=false`.

### `call_questions`
| Cột | Kiểu | Ràng buộc | Ghi chú |
|---|---|---|---|
| `id` | VARCHAR(64) | PK | `cq_<ULID>` |
| `call_id` | VARCHAR(64) | NOT NULL, FK calls(id) ON DELETE CASCADE | |
| `asker_id` | VARCHAR(64) | NOT NULL, FK users(id) | |
| `text` | VARCHAR(1000) | NOT NULL | độ dài tối đa qua config |
| `answered` | BOOLEAN | NOT NULL DEFAULT false | host đánh dấu |
| `answered_at` | TIMESTAMPTZ | NULL | |
| `upvote_count` | INTEGER | NOT NULL DEFAULT 0 | denormalize; nguồn sự thật là bảng upvote, cập nhật trong cùng transaction |
| `created_at` | TIMESTAMPTZ | NOT NULL DEFAULT now() | |

Index: `idx_call_questions_call ON call_questions(call_id, created_at)`.

### `call_question_upvotes`
| Cột | Kiểu | Ràng buộc | Ghi chú |
|---|---|---|---|
| `question_id` | VARCHAR(64) | NOT NULL, FK call_questions(id) ON DELETE CASCADE | |
| `user_id` | VARCHAR(64) | NOT NULL, FK users(id) ON DELETE CASCADE | |
| `created_at` | TIMESTAMPTZ | NOT NULL DEFAULT now() | |
| | | **PK (question_id, user_id)** | idempotent 1 upvote/người/câu |

**Quy tắc upvote (service)**: thêm dòng + `upvote_count = upvote_count + 1` (idempotent: nếu đã có, no-op); rút lại = xoá dòng + `upvote_count - 1`. Cùng transaction để `upvote_count` không lệch.

---

## Ánh xạ Entity (JPA)

| Bảng | Entity | Repository |
|---|---|---|
| call_polls | `CallPollEntity` | `CallPollRepository` |
| call_poll_options | `CallPollOptionEntity` | `CallPollOptionRepository` |
| call_poll_votes | `CallPollVoteEntity` (PK ghép `@IdClass`/`@EmbeddedId`) | `CallPollVoteRepository` |
| call_questions | `CallQuestionEntity` | `CallQuestionRepository` |
| call_question_upvotes | `CallQuestionUpvoteEntity` (PK ghép) | `CallQuestionUpvoteRepository` |

DTO (record) trong `CallInteractionDtos` — **không lộ entity ra controller** (nguyên tắc II): `CreatePollRequest`, `VoteRequest(List<String> optionIds)`, `PollView(id, question, type, closed, List<OptionResult>)`, `OptionResult(optionId, text, voteCount)`, `AskQuestionRequest(String text)`, `QuestionView(id, text, askerId, answered, upvoteCount, upvotedByMe, createdAt)`.

## Trạng thái & chuyển tiếp

**Poll**: `open (closed=false)` → `closed=true` khi (a) host đóng, hoặc (b) call kết thúc (auto-close R4). Không quay lại open.

**Question**: `chưa trả lời (answered=false)` ↔ có thể host set `answered=true`; upvote_count biến động độc lập trạng thái answered.

## Cấu hình giới hạn (`CallInteractionProperties`, prefix `app.call.interaction`)

| Khoá | Mặc định | Dùng cho |
|---|---|---|
| `poll.question-max-length` | 500 | validate câu hỏi poll |
| `poll.option-max-length` | 200 | validate phương án |
| `poll.min-options` / `poll.max-options` | 2 / 10 | số phương án |
| `question.text-max-length` | 1000 | validate câu hỏi Q&A |

Không hard-code trong code (nguyên tắc III).
