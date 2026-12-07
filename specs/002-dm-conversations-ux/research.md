# Research: DM Conversations & User Discovery (Feature 002)

**Date**: 2026-05-16 | **Status**: Phase 0 complete

Mọi `[NEEDS CLARIFICATION]` đã được giải quyết trước Phase 0 trong stage `/speckit-clarify` (xem `spec.md > Clarifications`). File này ghi lại các quyết định kỹ thuật ràng buộc Phase 1 (design) và Phase 2 (tasks).

---

## D1. Truy vấn tìm kiếm user — chiến lược khớp

**Quyết định**:
- `username`: khớp `ILIKE 'q%' ESCAPE '\\'` (prefix case-insensitive).
- `displayName`: khớp `ILIKE '%q%' ESCAPE '\\'` (substring case-insensitive).
- Một row được trả về nếu khớp ở **ít nhất một** trong hai trường.
- Trước khi build pattern, escape các ký tự đặc biệt SQL LIKE trong `q`: `\` → `\\`, `%` → `\%`, `_` → `\_`. Bắt buộc ở phía service.
- Loại trừ user gọi: `id <> :viewerId`.
- Order: `username ASC` (cố định, dễ test).
- Limit 20 hard ở SQL (`fetch first 20 rows only`).

**Lý do**:
- Khớp với clarification Q1 (option B).
- Escape là điều bắt buộc về correctness (`%` ở query không được trở thành wildcard) và an toàn — JPA prepared statement bảo vệ SQL injection, nhưng KHÔNG ngăn wildcard abuse trong pattern.
- Order theo `username` ổn định cho test (assertThat list order), hơn là theo "relevance" mơ hồ.

**Alternatives considered**:
- Prefix cả hai trường: bị loại vì display name nhiều từ (Q1).
- Full-text search `tsvector` + unaccent: over-engineer ở <10k user (constraint plan).
- `pg_trgm` GIN index cho similarity: cùng lý do, defer.

**Hệ quả Phase 1**:
- `UserSearchRepository` cần JPQL hoặc native query với 2 mẫu pattern khác nhau.
- Test unit cho `UserSearchService` MUST cover: `%`, `_`, `\` trong query → vẫn khớp literal, không match tất cả.

---

## D2. Truy vấn list conversations — cấu trúc JOIN

**Quyết định**: Một query duy nhất join 3 bảng với subquery lấy last message:

```sql
select c.id                  as conversation_id,
       c.dm_key               as dm_key,
       peer.id                as peer_id,
       peer.username          as peer_username,
       peer.display_name      as peer_display_name,
       last_msg.id             as last_message_id,
       last_msg.sender_id      as last_message_sender_id,
       substring(last_msg.text from 1 for 200) as last_message_text,
       last_msg.created_at     as last_message_created_at
from conversations c
join conversation_members me  on me.conversation_id = c.id and me.user_id = :viewerId
join conversation_members peer_mem on peer_mem.conversation_id = c.id and peer_mem.user_id <> :viewerId
join users peer on peer.id = peer_mem.user_id
join lateral (
    select m.id, m.sender_id, m.text, m.created_at
    from messages m
    where m.conversation_id = c.id and m.deleted_at is null
    order by m.created_at desc
    limit 1
) last_msg on true
where c.type = 'dm'
order by last_msg.created_at desc
fetch first 200 rows only;
```

**Lý do**:
- `LEFT JOIN LATERAL ... LIMIT 1` là cách chuẩn Postgres để lấy "row mới nhất per group" trong một câu lệnh, tốt hơn nhiều so với window function trên toàn bảng messages (vốn rất to).
- Dùng `INNER JOIN LATERAL` (không `LEFT`) để **bỏ qua hội thoại không có message nào** — đúng FR-011.
- `substring(... from 1 for 200)` cắt server-side đúng FR-012.
- Order theo `last_message.created_at DESC` đúng FR-010.
- Hard limit 200 (safety cap > assumption 50) chống pathological case khi user vượt ngưỡng giả định mà không gây dump khổng lồ.

**Alternatives considered**:
- 2 query (list members → batch fetch messages): N+1, từ chối.
- View `latest_message_per_conversation`: thêm artifact DB, defer khi cần reuse ở nơi khác.
- Pagination cursor (`before` như history): không cần ở scope hiện tại (Assumption < 50 cuộc).

**Hệ quả Phase 1**:
- `ConversationSummaryRepository` viết native query (vì `LATERAL JOIN` không có trong JPQL chuẩn). Dùng `@Query(nativeQuery = true)` + JPA projection interface hoặc `EntityManager.createNativeQuery()`.
- Test IT MUST seed: (a) hội thoại có message → xuất hiện; (b) hội thoại được tạo nhưng không có message → KHÔNG xuất hiện; (c) thứ tự đúng theo `created_at` của last message.

---

## D3. Idempotency send DM — tái khẳng định cơ chế đã có

**Quyết định**: KHÔNG sửa code. Verify bằng test rằng:
- `DmService.persistDmMessage` đã check `messageRepo.findBySenderIdAndClientMessageId(...)` trước khi insert.
- IT mới `DmControllerIT.shouldReturnSameMessage_whenRetryWithSameClientMessageId` confirm 2 lần POST với cùng `clientMessageId` trả cùng `id` server-side.

**Lý do**: Hành vi đã đúng từ trước (chưa được test). FR-025 đã nhận diện, chỉ cần test guard.

**Alternatives considered**: Unique constraint `(sender_id, client_message_id)` ở DB — chưa thêm vì application-level check là đủ ở quy mô hiện tại, thêm constraint cần migration và xử lý race condition khác đi.

---

## D4. Validation query search ở phía server

**Quyết định**:
- `@RequestParam String q` bắt buộc (không có → 400 `validation_error`).
- Service tự trim trước khi check:
  - rỗng sau trim → 400 `validation_error` (FR-005).
  - dài > 64 ký tự (sau trim) → 400 `validation_error` (FR-005).
- Không dùng `@Valid` trên query param riêng lẻ — xử lý trực tiếp trong service vì logic nhỏ và đặc thù.

**Lý do**:
- Validation bằng annotation cho query param đòi hỏi `@Validated` ở controller class — tốn 1 dòng config cho 1 rule. Service-level check ngắn gọn hơn.
- ApiException đã có pattern `ApiException.badRequest(code, message)` từ feature 001, tái dùng.

**Alternatives considered**: `@Validated` + `@Size`: dùng được nhưng cần thêm cấu hình; không cần thiết cho 1 endpoint.

---

## D5. UI debounce ở user search

**Quyết định**:
- Frontend gọi API sau khi người dùng dừng gõ **300ms** (debounce).
- Bỏ qua request nếu query (sau trim) < 1 ký tự — không gọi server.
- Request bị huỷ (cancel) nếu user gõ tiếp trước khi response về (chống race-condition giữa các response cũ ghi đè kết quả mới).

**Lý do**:
- 300ms là default chuẩn trong UX search; cảm giác mượt mà nhưng đủ giảm tải.
- Hủy request cũ tránh "kết quả nhấp nháy" khi mạng chậm — implement bằng tăng monotonic `seq` đi kèm request, chỉ apply response có seq mới nhất.

**Alternatives considered**:
- 500ms: chậm, cảm giác lag.
- 100ms: server bị spam, không cần.
- Throttle thay debounce: kết quả nhảy giữa các keystroke, UX kém hơn.

---

## D6. Frontend mô hình state cho 2 screen mới

**Quyết định**:
- `conversations_screen`: dùng `FutureProvider.autoDispose<List<ConversationSummary>>` invalidate khi `pop` từ chat screen quay lại (`ref.invalidate(conversationsProvider)` trong `whenComplete` của `context.push('/chat/:peerId')`).
- `user_search_screen`: state cục bộ với `StateProvider<String> _query` + `FutureProvider.autoDispose.family<List<UserSummary>, String>` keyed theo query đã debounce.

**Lý do**:
- `FutureProvider.autoDispose` tự dọn khi screen pop, đúng pattern Riverpod.
- `family` với key là query đảm bảo cache theo từng từ khoá (khi user gõ lại "an" thì lấy cache 5s gần nhất nếu vẫn còn).
- KHÔNG cần state machine phức tạp cho UI 1 màn hình tìm kiếm.

**Alternatives considered**:
- `StreamProvider` + RxDart debounce: dependency mới + curve học cao hơn.
- `NotifierProvider` thủ công: nhiều boilerplate, không lợi gì hơn.

---

## D7. Backfill DmControllerIT — phạm vi

**Quyết định**: Một file `DmControllerIT` duy nhất, tổ chức `@Nested` theo 2 endpoint × các nhóm hành vi:

```
DmControllerIT
├── POST /api/chat/dm/{peerId}/messages (Send)
│   ├── Happy path
│   │   ├── Gửi tin hợp lệ → 200 + payload đúng + tin được lưu DB
│   │   └── Retry cùng clientMessageId → trả cùng message id (idempotent)
│   ├── Auth
│   │   ├── Thiếu Authorization header → 401
│   │   └── Token sai → 401
│   ├── Validation
│   │   ├── text rỗng → 400
│   │   └── text > 4000 ký tự → 400
│   └── Domain
│       ├── peerId = chính mình → 400 INVALID_PEER
│       └── peerId không tồn tại → 404
└── GET /api/chat/dm/{peerId}/messages (History)
    ├── Happy path
    │   ├── Lấy trang đầu — order desc, có hasMore=false khi ít hơn limit
    │   └── Paginate before — không trùng tin
    ├── Empty
    │   └── Chưa có hội thoại nào → list rỗng + hasMore=false
    └── Auth
        └── Thiếu token → 401
```

**Lý do**: Phù hợp quy ước test backend CLAUDE.md — `@Nested` + `@DisplayName` tiếng Việt, mỗi test verify một hành vi.

**Alternatives considered**: Tách 2 file `SendIT` / `HistoryIT` — over-split, mất context chung; quy ước hiện tại chấp nhận một file IT cho một controller.

---

## D8. Stub Centrifugo cho IT có gọi `centrifugo.publish`

**Quyết định**: Trong test IT của `DmController.send`, override `CentrifugoClient` bằng `@TestConfiguration` cung cấp bean trả `Mono.just(Map.of())` ngay, KHÔNG bắn HTTP request thật.

**Lý do**:
- Test IT chỉ kiểm tra controller ↔ service ↔ DB. Centrifugo HTTP API là dependency ngoài; gọi thật làm test flaky / chậm.
- Bean override giữ nguyên signature `publish(channel, data)` → service không cần biết là test.

**Alternatives considered**:
- WireMock Centrifugo: thêm dependency + chậm hơn.
- Profile-based switch: dùng `@Profile("test")` ở bean — phức tạp hơn so với `@TestConfiguration` cục bộ trong file IT.

---

## D9. Truy vấn hỗ trợ Postgres / Hibernate version

**Quyết định**: Dùng `@Query(value=..., nativeQuery=true)` cho query LATERAL JOIN ở `ConversationSummaryRepository`. Mapping kết quả qua interface projection (`ConversationSummaryRow`) để tránh entity dummy.

**Lý do**:
- `LATERAL` không phải JPQL standard. Native query là đường thẳng nhất.
- Interface projection tự động map bằng tên cột alias (`conversation_id` → `getConversationId()` theo camelCase) — gọn, không cần `@SqlResultSetMapping`.

**Alternatives considered**:
- Hibernate-specific HQL với window function `row_number() over (partition by conversation_id order by created_at desc)`: hoạt động nhưng tốn full scan messages khi không có index `(conversation_id, created_at desc)`.
- DTO projection với JPQL: không hỗ trợ subquery FROM, không làm được.

---

## D10. Index DB — có cần thêm không?

**Quyết định**: KHÔNG thêm index trong feature này. Verify rằng các index hiện có đủ cho perf goal:

| Truy vấn | Index hỗ trợ | Đánh giá |
|----------|--------------|----------|
| Search username prefix | B-tree UNIQUE đã có trên `users(username)` | Range scan từ prefix — OK |
| Search displayName substring | Không có | Seq scan 10k row ≈ 10-20ms — đạt mục tiêu |
| List conversations theo viewer | `conversation_members.user_id` đã có index PK composite | OK |
| Last message per conv | Cần `(conversation_id, created_at DESC)` | **Có thể chưa có** — kiểm tra ở Phase 2 tasks. Nếu chưa, thêm migration `V2__messages_conv_created_idx.sql`. |

**Lý do**: Thêm index là thay đổi schema → cần migration → tăng scope. Verify rồi quyết định ở task cụ thể, không pre-emptive.

**Alternatives considered**: Pre-emptive thêm tất cả index có thể — vi phạm "đừng over-engineer".

---

## D11. Frontend route mới + onboarding sau login

**Quyết định**:
- Thêm route `/search` map tới `UserSearchScreen` trong `core/router.dart`.
- `LoginScreen` thành công → push `/conversations` (đã là default sau login từ feature 001).
- `ConversationsScreen` FAB / nút app bar push `/search`.
- `UserSearchScreen` chọn user → push `/chat/:peerId`. Khi pop, quay về `/search`. User pop tiếp về `/conversations`. Theo Material guidelines.

**Lý do**: Tránh tạo bottom navigation phức tạp — feature này chỉ có 1 màn chính nên route stack đơn giản đủ.

**Alternatives considered**: ShellRoute với tab bar — over-engineer cho 2 màn hình.

---

## D12. Tài liệu thay đổi

**Quyết định**:
- `docs-app-chat/api.md`: thêm section "Conversations" và "User Search" với method/path/query/response/error đầy đủ. Cấu trúc theo các section đã có cho auth.
- `docs-app-chat/roadmap.md`: tick checkbox cho:
  - "GĐ 2 - Lưu lịch sử Postgres" (cập nhật trạng thái từ "Kế hoạch" → "Xong sườn") — đã làm từ trước nhưng chưa tick.
  - Bổ sung 2 dòng cho 2 endpoint mới ở GĐ 1 section Backend.
- Không sửa `architecture.md` (kiến trúc không đổi).
- KHÔNG tạo file docs riêng cho feature này — toàn bộ artifact thiết kế đã ở `specs/002-*`.

**Lý do**: FR-027 + FR-028 yêu cầu rõ. Giữ docs nguồn duy nhất ở `docs-app-chat/api.md` để dev sau đỡ phải tìm.

---

## Tóm tắt phụ thuộc Phase 1

Các quyết định trên ràng buộc:
- `data-model.md`: định nghĩa **read models / DTOs** (không phải bảng mới) — sẽ liệt kê `ConversationSummary`, `LastMessagePreview`, `PeerInfo`, `UserSummary`.
- `contracts/dm-discovery-api.yaml`: 2 endpoint với schema khớp DTOs trên.
- `quickstart.md`: ánh xạ 2 user story P1 thành kịch bản chạy thực sự.
- `tasks.md` (Phase 2): cần task verify index `(conversation_id, created_at)` trước khi viết IT để tránh false-positive perf.
