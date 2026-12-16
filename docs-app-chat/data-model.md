# Mô hình dữ liệu

Nguồn chân lý của schema là các migration Flyway trong
[`chat-backend/src/main/resources/db/migration/`](../chat-backend/src/main/resources/db/migration/).
Backend chạy `ddl-auto: validate`, nên entity lệch schema thì app không khởi động. Tài liệu này
mô tả schema ở **V75** (cập nhật sau rà soát DB 2026-09-26). Nó giải thích các bảng lõi, các bất
biến và các luật ghi đồng thời. Chi tiết từng cột phụ thì đọc migration.

## Quy ước chung

- **Id** là `VARCHAR`, dạng ULID kèm tiền tố theo loại: `u_` (user), `c_` (hội thoại), `m_` (tin),
  `att_` (tệp), `call_`, `cpoll_`… Độ dài 40 ở các bảng cũ, 64 từ V42 trở đi.
- **Thời gian** luôn là `timestamptz`.
- **`messages` không có khoá ngoại vật lý nào trỏ tới nó**, vì V27 gỡ chúng để chia partition.
  Mọi dữ liệu con (reaction, bookmark, ẩn tin, ghim, sự kiện ghim, trả lời) được dọn ở tầng ứng
  dụng, tại một điểm duy nhất: `MessagePurgeService`. Xoá tin theo đường khác sẽ để lại dòng mồ
  côi; `scripts/pg-health.sh --deep` đếm được chúng.

## Bảng lõi

### `users`

| Cột | Kiểu | Ghi chú |
|-----|------|---------|
| id | varchar(40) | PK |
| username | varchar(64) | NOT NULL. UNIQUE không phân biệt hoa thường (V70: `uq_users_username_lower` trên `lower(username)`) |
| password_hash | varchar(255) | BCrypt |
| display_name | varchar(128) | NOT NULL |
| role | varchar(16) | `USER` / `ADMIN` (CHECK, V62) |
| deactivated_at | timestamptz | khác null = tài khoản bị khoá |
| must_change_password | boolean | admin đặt mật khẩu hộ → buộc đổi |
| sessions_valid_from, sessions_revoked_reason | | token phát trước mốc này bị từ chối (V67/V68) |
| avatar_base_key, avatar_mime | | đi theo cặp (CHECK) |
| department, job_title, work_email | | hồ sơ công việc |

### `conversations`

| Cột | Kiểu | Ghi chú |
|-----|------|---------|
| id | varchar(40) | PK |
| type | varchar(8) | `dm` / `room` / `self` (CHECK) |
| dm_key | varchar(96) | UNIQUE. DM: `{minUserId}_{maxUserId}`. Kho cá nhân: `self:<userId>`. Null với nhóm |
| name, name_is_auto | | tên nhóm; `name_is_auto` = tên tự ghép từ tên thành viên |
| created_by | varchar(40) | với nhóm: **trưởng nhóm hiện tại**, không phải người tạo gốc (chuyển quyền sẽ ghi đè). Java: `ownerId`; DB có `COMMENT ON COLUMN` (V78) |
| client_room_id | varchar(64) | UNIQUE partial, dùng làm khoá idempotency khi tạo nhóm |
| deleted_at | timestamptz | nhóm đã giải tán |

### `conversation_members`

PK `(conversation_id, user_id)`. Một dòng bị nhiều luồng ghi, mỗi luồng ghi một cột riêng: mốc đọc,
ghim, tắt tiếng, thẻ, xoá lịch sử. Vì vậy entity có `@DynamicUpdate` (xem "Luật ghi đồng thời").

| Cột | Ghi chú |
|-----|---------|
| role | `admin` / `member` (CHECK, V77) |
| joined_at | mốc tham gia; Feature 029 dùng để chặn lịch sử cũ với thành viên mới |
| last_read_message_id, last_read_at | mốc đọc. **Chỉ tiến**, bằng `advanceLastRead` (UPDATE có điều kiện) |
| pinned_at, muted_until, assigned_tag_id, is_moved_to_khac | tuỳ chọn riêng của người xem |
| history_cleared_at | "xoá lịch sử phía tôi": mọi lối đọc phải lấy mốc muộn hơn giữa nó và mốc 029 |

### `messages` (chia partition theo tháng)

PK `(id, created_at)`. Mỗi tháng một partition `messages_yYYYYmMM`, cộng thêm `messages_default`
làm lưới an toàn.

| Cột | Ghi chú |
|-----|---------|
| conversation_id, sender_id, client_message_id | UNIQUE `(sender_id, client_message_id, created_at)` chống gửi trùng |
| content_type | `text`, `image`, `video`, `file`, `audio`, `sticker`, `contact`, `location`, `poll`, `appointment`, `call`, `system` (CHECK, V77 — khớp `MessageContentType`) |
| text | null với tin không chữ, và với tin đã thu hồi |
| metadata | **JSONB**: tệp (`attachment_id`, `attachment_object_key`, tên, mime…), sticker, danh thiếp, vị trí, link preview, người được nhắc, id bình chọn/nhắc hẹn/cuộc gọi |
| deleted_at / recalled_at | xoá mềm / thu hồi. Sau 30 ngày `MessageGcJob` xoá cứng tin xoá mềm; tin thu hồi thì **giữ dòng** (lịch sử vẫn hiện "đã thu hồi"), chỉ xoá tệp và đặt `metadata` = null |
| reply_to_message_id, reply_to_snippet, reply_to_sender_id/name, reply_to_is_recalled | trích dẫn chép sẵn lúc gửi |
| forwarded_from_message_id, forward_batch_id | chuyển tiếp |
| has_url, first_url | phục vụ tab Liên kết |

**Partition:** migration tạo sẵn tới 2027-12. `MessagePartitionScheduler` tạo tháng hiện tại + 3
tháng tới, chạy lúc khởi động và 01:00 hằng ngày. `messages_default` phải luôn rỗng. Nếu có dòng,
Postgres từ chối tạo partition cho tháng đó; backend ghi ERROR, `pg-health.sh` báo NGUY CẤP, cách xử
lý nằm ở [deploy-runbook-onprem.md](deploy-runbook-onprem.md) mục "Tin nhắn rơi vào messages_default".

**Tra theo id:** `jdbcFindById` suy thời điểm từ ULID trong id và tìm trong cửa sổ ±30 phút quanh
đó để chỉ chạm một partition. Bất biến: **id và `created_at` được sinh cùng lúc**. Nếu trượt cửa
sổ, hàm tra lại trên mọi partition và ghi WARN "lệch quá … so với thời điểm trong ULID". Tin vẫn tìm
được nhưng mỗi lần tra đều quét mọi partition, nên thấy WARN đó thì sửa luồng tạo tin tương ứng.

**Tìm kiếm** (tin và tên tệp) khớp bằng `strpos(search_normalize(col), search_normalize(:q)) > 0`,
đi từng hội thoại của người xem theo index `(conversation_id, created_at)`. Không có index trigram
trên `messages`: V71 đã bỏ, vì `LIKE` + trigram khiến planner quét danh sách ứng viên của cả hệ
thống. **Đừng đổi lại sang `LIKE`.**

**Thu hồi:** một câu UPDATE có điều kiện `recalled_at IS NULL` (`jdbcMarkRecalled`), chỉ chạm cột
thu hồi. `text` = null. `metadata` chỉ giữ `attachment_id` + `attachment_object_key`, để job dọn còn
xoá được tệp. `has_url`/`first_url` bị xoá. Mọi bản sao trích đoạn cũng bị xoá: `reply_to_snippet`
của các tin trả lời (bật `reply_to_is_recalled`) và `message_pin_events.message_preview`. Sau khi
thu hồi, không ghim / thả cảm xúc thêm được (409 `MESSAGE_RECALLED`). V76 dọn nốt các tin thu hồi
trước bản này.

Index chính (V34, V73): `idx_messages_active (conversation_id, created_at DESC, id DESC) WHERE
deleted_at IS NULL`; các index partial cho tab ảnh/tệp/liên kết; `reply_to_message_id`,
`forwarded_from_message_id`, `metadata->>'attachment_id'`; và `idx_messages_gc_candidates
(created_at, id) WHERE deleted_at IS NOT NULL OR (recalled_at IS NOT NULL AND metadata IS NOT NULL)`
cho `MessageGcJob`: chỉ chứa đúng các tin job còn phải xử lý.

### `attachments`

Một tệp đã tải lên storage. `status`: `PENDING` (tải lên, chưa gắn tin) → `ATTACHED`, hoặc
`DELETED`. `object_key` UNIQUE. Một tệp có thể nằm ở nhiều tin, vì chuyển tiếp và kho cá nhân dùng
chung object; object chỉ bị xoá khi tin cuối cùng tham chiếu nó bị xoá cứng.
`AttachmentGcJob` dọn `PENDING` quá 24h. Nó kiểm lại trạng thái dưới khoá dòng, và lượt gửi tin
cũng khoá cùng dòng, nên không thể xoá tệp vừa được gắn vào tin.

### `refresh_tokens`

| Cột | Ghi chú |
|-----|---------|
| token_hash | PK. **SHA-256 (hex) của refresh token**. DB không giữ chuỗi token thật (V74) |
| previous_token_hash | SHA-256 của refresh token liền trước (V86). Máy mất phản hồi refresh gửi token này để lấy lại đúng phiên đó thay vì bị đăng xuất. NULL = chưa xoay vòng |
| user_id, expires_at, created_at | tối đa `app.jwt.max-devices` phiên / người; phiên lâu không gia hạn nhất (`expires_at` nhỏ nhất) bị đá |

## Luật ghi đồng thời

Rà soát DB 2026-09-26 tái hiện được nhiều lỗi "đọc rồi ghi" khi hai request chạy cùng lúc. Cách
chặn đang dùng, theo từng chỗ:

| Chỗ | Cách chặn |
|-----|-----------|
| `users`, `conversations`, `conversation_members` | `@DynamicUpdate`: mỗi lần lưu chỉ ghi cột thật sự đổi, không đè thay đổi của luồng khác |
| Mốc đọc | `advanceLastRead`: UPDATE `… WHERE last_read_at < :mới` |
| Link preview | `jdbcMergeMetadataIfLive`: merge JSONB, chỉ khi tin chưa thu hồi/xoá |
| Tạo DM, tạo kho cá nhân | UNIQUE `dm_key` + transaction `REQUIRES_NEW`; bên thua đọc lại bản đã có |
| Đăng ký trùng username | UNIQUE `lower(username)` → 409 |
| Tạo cuộc gọi | UNIQUE `uq_calls_live_per_conversation`; bên thua nối vào cuộc gọi có sẵn |
| Nhấc máy / kết thúc cuộc gọi | `markAnswered` / `markEnded`: UPDATE có điều kiện trên `status`. Nhấc máy chốt `markAnswered` **trước** khi ghi participant `joined` |
| Bỏ phiếu (hội thoại, trong cuộc gọi), upvote câu hỏi | `SELECT … FOR UPDATE` dòng poll / câu hỏi |
| Một bình chọn mở mỗi cuộc gọi | UNIQUE partial `uq_call_polls_one_open_per_call` (V72) → 409 |
| Thêm người vào nhóm, duyệt yêu cầu | `SELECT … FOR UPDATE` dòng nhóm trước khi đếm chỗ / kiểm "đã là thành viên" |
| Thu hồi | `jdbcMarkRecalled`: UPDATE có điều kiện `recalled_at IS NULL`, chỉ chạm cột thu hồi. Hai lượt cùng lúc chỉ một lượt phát sự kiện; không đè `deleted_at` của lượt giải tán nhóm |
| Trả lời / ghim / thả cảm xúc ↔ thu hồi | đọc tin gốc bằng `jdbcFindByIdForShare` (`FOR SHARE`): thu hồi phải chờ, rồi các bước dọn của nó thấy được thứ vừa ghi |
| Job dọn tệp mồ côi ↔ gửi tin kèm tệp | cả hai khoá dòng `attachments` |
| Xoá object trên storage | `StorageClient.delete` ném lỗi thật (trừ object đã không còn). Bên gọi giữ nguyên trạng thái để thử lại; dọn storage **trước** mọi thao tác xoá trong DB |
| Hạn mức 100MB kho cá nhân | **cố ý không khoá**: hạn mức mềm, hai lượt lưu song song có thể vượt trần một chút |

Postgres huỷ cả transaction khi gặp lỗi ràng buộc. Vì vậy chỗ nào cần "thua thì đọc lại" phải chạy
bước tạo trong transaction riêng (`REQUIRES_NEW` hoặc `TransactionTemplate`), không bắt lỗi ngay
trong transaction đang dở.

## Quy ước id

Cột `id` là `varchar(40)` ở đa số bảng, `varchar(64)` ở các bảng bình chọn, cuộc gọi, ghi chú và
sticker. Cố ý không thống nhất: id sinh ra (tiền tố + ULID, dài nhất là `cpopt_…`) chỉ 32 ký tự, vừa
cả hai, nên đổi độ dài không đem lại gì.

## Kết nối DB

Mỗi kết nối của app có `statement_timeout` (mặc định 120s) và
`idle_in_transaction_session_timeout` (5 phút), đặt qua `connection-init-sql`, chỉnh bằng
`APP_DB_STATEMENT_TIMEOUT` và `APP_DB_IDLE_IN_TX_TIMEOUT`. Flyway dùng kết nối riêng không qua pool,
nên migration không bị trần này cắt.

## Các bảng khác theo tính năng

| Tính năng | Bảng (migration tạo) |
|-----------|----------------------|
| Reaction, ghim, bookmark, ẩn tin | `message_reactions` (V2), `message_pins` (V3), `message_pin_events` (V4), `message_bookmarks` (V7), `user_message_hidden` (V8) |
| Chuyển tiếp | `message_forward_batches` (V9): snapshot idempotency, `ForwardBatchGcJob` xoá sau 1 ngày |
| Sticker | `sticker_packs`, `stickers` (V12). Sticker cá nhân (V80) nằm chung `stickers`: `pack_id` null + `owner_user_id`, cờ `hidden_at` / `first_sent_at`; ảnh dùng chung theo hash ở `sticker_images` (object `chat-attachments/sticker/personal/<sha256>.<png\|jpg>`); lượt trong ngày ở `personal_sticker_daily_usage` |
| Avatar, ảnh bìa hồ sơ | `avatar_trash` (V18; V82 thêm scope `cover`). Ảnh bìa lưu ở `users.cover_base_key` + `cover_mime` (V82, luôn `image/jpeg`) |
| Nhắc hẹn | `appointments`, `appointment_assignees` (V21) |
| Hàng đợi sự kiện / tác vụ nền | `outbox_events` (V24), `background_tasks` (V26). Payload của event đã PROCESSED bị thay bằng `{}` sau 10 phút; dòng bị xoá sau 7 ngày |
| Push | `device_tokens` (V29) |
| Họp, công việc | `meetings`, `meeting_participants`, `tasks` (V30) |
| Bình chọn trong hội thoại | `polls`, `poll_options`, `poll_votes` (V42) |
| Cuộc gọi | `calls`, `call_participants` (V43); bình chọn / hỏi đáp trong cuộc gọi: `call_polls`, `call_poll_options`, `call_poll_votes`, `call_questions`, `call_question_upvotes` (V44) |
| Ghi chú | `notes` (V45) |
| Thẻ phân loại, thông báo, biệt danh | `user_tags` (V47), `user_notification_settings` (V49), `user_nicknames` (V58) |
| Kho cá nhân | `my_document_items` (V52) |
| Quyền nhóm, chặn, phê duyệt | `room_settings` (V55), `room_blocked_users` (V56), `room_join_requests` (V69) |
| License, phát hành app | `system_license_audit` (V57), `app_releases` (V65) |

## Tính năng đã bỏ: nhắn tin người lạ (V19 → V75)

V19 tạo bảng `relationships` (bạn bè / chặn), cột `conversation_members.stranger_status` và
`users.privacy_allow_stranger_chat`. Logic dùng chúng bị gỡ ngay sau đó, nhưng schema còn sót lại.
V75 xoá cả ba, nhưng dừng lại và báo nếu DB còn dữ liệu khác mặc định (chỉ có thể có ở DB từng
chạy bản `4ce01fd`…`c27609b` ngày 2026-06-02). Trường `strangerStatus` cũng đã bị gỡ khỏi API danh
sách hội thoại; client bản cũ tự coi thiếu trường này là `active`.

## Migration

- Mỗi thay đổi schema là một file `V{n}__description.sql` mới. Không sửa file đã merge.
- Cột kiểu enum có CHECK (V77, và các CHECK có từ trước). Thêm giá trị mới ở code thì phải thêm
  migration nới CHECK tương ứng, nếu không lượt ghi đầu tiên sẽ lỗi.
- Index trên `messages` không tạo được bằng `CONCURRENTLY`, vì bảng có partition và Flyway chạy
  migration trong transaction. Tạo index lúc đó sẽ khoá ghi `messages` trong suốt thời gian dựng,
  nên hãy ghi thời gian đo được vào comment của migration.
