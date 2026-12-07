# Data Model: Màn chi tiết bình chọn

**Feature**: 026-room-poll | **Ngày**: 2026-07-29

**Đợt 1: không có migration.** Chỉ đọc dữ liệu đã có và thêm một view-model ở frontend.

**Đợt 2 (bám giao diện Zalo): một migration `V45`** — xem mục 6 cuối tài liệu.

---

## 1. Dữ liệu lưu trữ (giữ nguyên)

Ba bảng từ migration `V42__poll.sql`, dùng nguyên trạng:

| Bảng | Cột dùng trong feature này | Ghi chú |
|---|---|---|
| `polls` | `id`, `question`, `allow_multiple`, `closed`, `conversation_id`, `creator_id` | Chỉ đọc |
| `poll_options` | `id`, `poll_id`, `text`, `position` | `position` là khoá phụ khi bằng phiếu (FR-003) |
| `poll_votes` | `poll_id`, `option_id`, `user_id`, `created_at` | **`created_at` lần đầu được dùng** — làm khoá sắp xếp cho FR-007a |

Index `idx_poll_votes_poll_user (poll_id, user_id)` đã đủ cho truy vấn `findByPollId...`; việc thêm `ORDER BY created_at` sắp xếp trên tập nhỏ (số phiếu của một bình chọn) nên không cần index mới.

---

## 2. Hợp đồng dữ liệu backend (giữ nguyên hình dạng, siết thứ tự)

`PollDtos.PollRef` và `PollOptionRef` **không đổi cấu trúc** — chỉ bổ sung một đảm bảo về thứ tự:

```
PollRef
├── id, conversationId, creatorId, question
├── allowMultiple, closed
├── totalVoters          ← số người tham gia (đã distinct) — phục vụ FR-011
└── options[]            ← thứ tự theo `position` tăng dần (đã có sẵn)
    └── PollOptionRef
        ├── id, text
        ├── voteCount     ← số lượt chọn của phương án
        └── voterIds[]    ← MỚI: đảm bảo thứ tự (created_at ASC, userId ASC)
```

**Bất biến mới**: `voterIds` sắp theo thời điểm bỏ phiếu tăng dần, khoá phụ là `userId`. Đây là hợp đồng client dựa vào — thay đổi nó là thay đổi phá vỡ (breaking).

**Hai con số cho FR-011**:
- Số người tham gia = `totalVoters` (đã distinct sẵn ở server).
- Tổng số lượt chọn = tổng `voteCount` các phương án (client tự cộng, không cần trường mới).

Với bình chọn chọn một, hai con số này bằng nhau — giao diện chỉ nêu một con số.

---

## 3. View-model frontend (mới)

### `PollVoter` — một người trong màn chi tiết

Đặt cạnh widget dùng nó (`poll_detail_sheet.dart`), theo đúng chỗ `ReactionUser` đang nằm.

| Trường | Kiểu | Ý nghĩa |
|---|---|---|
| `userId` | `String` | Khoá định danh |
| `displayName` | `String` | Tên hiển thị đã tra sẵn |
| `avatar` | `Avatar?` | Ảnh đại diện; `null` → ảnh thay thế theo chữ cái đầu |
| `isMe` | `bool` | Người đang xem — hiển thị "Bạn", luôn đứng đầu nhóm (FR-007b) |
| `hasLeft` | `bool` | Không còn trong nhóm — hiển thị "Người dùng đã rời nhóm" + ảnh trung tính (FR-015) |

Suy dẫn: `label` = `'Bạn'` nếu `isMe`, `'Người dùng đã rời nhóm'` nếu `hasLeft`, còn lại là `displayName`.

**Vì sao không tái dùng thẳng `ReactionUser`**: `ReactionUser` bắt buộc có `emoji` (vô nghĩa ở đây) và fallback về `userId` thô khi không tra được người — hiển thị id kỹ thuật cho người dùng cuối, không đạt FR-015. Hai loại đủ khác nhau để tách; gộp lại sẽ đẻ ra trường tuỳ chọn cho cả hai phía (Nguyên tắc IV).

### `PollDetailGroup` — một nhóm trong màn chi tiết

| Trường | Kiểu | Ý nghĩa |
|---|---|---|
| `optionId` | `String` | Phương án của nhóm *(đợt 2: bỏ kiểu cho phép null — không còn nhóm "Chưa bình chọn")* |
| `title` | `String` | Nội dung phương án |
| `voters` | `List<PollVoter>` | Đã sắp xếp sẵn |

---

## 4. Quy tắc dựng dữ liệu cho màn chi tiết

Thứ tự áp dụng, tất cả chạy ở client:

1. **Lọc**: bỏ phương án có `voterIds` rỗng (FR-005).
2. **Sắp nhóm**: giảm dần theo `voteCount`; bằng phiếu → theo chỉ số của phương án trong `poll.options` (FR-003, R6 — đưa khoá phụ vào hàm so sánh, không dựa vào tính ổn định của `sort`).
3. **Sắp người trong nhóm**: giữ nguyên thứ tự `voterIds` server trả về (đã là thời gian tăng dần), rồi đưa `isMe` lên đầu (FR-007a, FR-007b).
4. **Trạng thái rỗng**: không phương án nào có phiếu → hiện thông báo "Chưa có ai bình chọn" (FR-012).

> *Đợt 2 đã bỏ quy tắc dựng nhóm "Chưa bình chọn" (FR-017/018/019 gỡ khỏi spec) — Zalo không có nhóm này.*

---

## 5. Vòng đời dữ liệu khi lớp phủ đang mở

```
Centrifugo `poll.updated`
        ↓
chat_screen._applyPollUpdate(poll)
        ├─→ _messages[i] = m.copyWith(poll: poll)   (đã có — cập nhật bubble)
        └─→ _openPollDetail.value = poll            (MỚI — cập nhật lớp phủ)
                    ↓
        ValueListenableBuilder trong poll_detail_sheet
                    ↓
        dựng lại nhóm theo quy tắc mục 4
```

`_openPollDetail` là `ValueNotifier<Poll?>`, đặt `null` khi lớp phủ đóng. Cùng một hàm dựng nhóm phục vụ cả lần mở đầu tiên lẫn mỗi lần cập nhật — không có hai đường dữ liệu song song.

---

## 6. Đợt 2 — migration `V45__poll_events_and_settings.sql`

### 6.1 Bảng mới `poll_events` — dấu vết vòng đời

Nhân bản thiết kế `message_pin_events` (V4) đã chạy ổn ở feature 025.

| Cột | Kiểu | Ghi chú |
|---|---|---|
| `id` | `varchar(40)` PK | |
| `poll_id` | `varchar(64)` → `polls(id)` ON DELETE CASCADE | |
| `conversation_id` | `varchar(64)` → `conversations(id)` ON DELETE CASCADE | Khoá đọc theo hội thoại |
| `actor_id` | `varchar(64)` → `users(id)` | Người gây ra sự kiện |
| `action` | `varchar(8)` CHECK IN (`created`,`voted`,`shared`) | |
| `created_at` | `timestamptz` DEFAULT now() | |

Index: `(conversation_id, created_at)` — phục vụ truy vấn theo cửa sổ thời gian.

**Vì sao không có `pinned`/`unpinned`**: dấu vết ghim đã nằm trong `message_pin_events`. Thêm vào đây sẽ tạo hai nguồn sự thật cho cùng một hành động, và mỗi lần ghim phải ghi hai bảng. Client dựng chip ghim từ dấu vết sẵn có, chỉ đổi câu chữ khi tin được ghim là bình chọn (FR-064).

### 6.2 Cột mới `polls.allow_add_options`

`boolean NOT NULL DEFAULT false` — bình chọn đã tồn tại giữ hành vi cũ (không ai thêm được phương án) cho tới khi người tạo bật.

### 6.3 Ràng buộc mới chống trùng phương án

```sql
CREATE UNIQUE INDEX uq_poll_options_text
    ON poll_options (poll_id, lower(btrim(text)));
```

Chặn đua ghi khi hai người thêm cùng nội dung cùng lúc (FR-053) ở lớp dữ liệu thay vì dựa vào kiểm tra trong ứng dụng.

> **⚠️ Rủi ro dữ liệu hiện có**: nếu đã tồn tại bình chọn có hai phương án trùng tên, migration sẽ thất bại. Phải chạy truy vấn kiểm tra trước:
> ```sql
> SELECT poll_id, lower(btrim(text)), count(*)
> FROM poll_options GROUP BY 1, 2 HAVING count(*) > 1;
> ```
> Có kết quả → quyết định đổi tên hay bỏ ràng buộc trước khi triển khai.

### 6.4 Không đổi

`poll_votes` giữ nguyên. `polls.allow_multiple`, `polls.closed` giữ nguyên ý nghĩa — bảng cài đặt chỉ ghi vào `allow_add_options` và `closed`.
