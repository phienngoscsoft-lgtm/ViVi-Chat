# Research — Feature 014 Group Chat

**Date**: 2026-05-20 | **Status**: Đã chốt — không còn unknown.

> Không có NEEDS CLARIFICATION trong spec. Phase 0 này ghi nhận **decision + rationale + alternatives** cho các điểm thiết kế quan trọng.

---

## R1. Mô hình lưu nhóm — bảng riêng hay reuse `conversations`?

**Decision**: Reuse bảng `conversations` đã có với enum `type='ROOM'`. Mở rộng bằng 4 cột mới: `name`, `avatar_url`, `created_by`, `deleted_at`.

**Rationale**:
- Schema hiện đã có enum `type` (DM/ROOM) từ phase đầu — chứng tỏ ý định kiến trúc từ ban đầu là cả DM và group dùng chung mô hình conversation.
- Bảng `messages` đã trỏ tới `conversation_id` — KHÔNG cần tách bảng `room_messages`. Mọi feature đã có cho DM (reply/recall/forward/bookmark/hide-for-me/sticker/contact/link-preview) sẽ tự động hoạt động cho ROOM mà không cần code mới.
- 4 cột mới đều `NULL` cho DM (DM không cần name/avatar/creator), `NOT NULL` cho ROOM (constraint app-level vì SQL constraint sẽ phá DM cũ).

**Alternatives considered**:
- *(A)* Bảng riêng `rooms(id, name, avatar_url, created_by, deleted_at)` + view `conversations` UNION: phức tạp, query join nhiều, mất tính uniform của `messages.conversation_id`. Bác.
- *(B)* JSONB column `metadata` trên `conversations`: index khó, query khó. Bác.
- *(C)* Giữ nguyên schema, thêm bảng `room_metadata(conversation_id PK FK)`: thêm join 1-1 vô nghĩa. Bác.

---

## R2. Lưu vai trò ADMIN/MEMBER

**Decision**: Thêm cột `role VARCHAR(16) NOT NULL DEFAULT 'MEMBER'` và `joined_at TIMESTAMPTZ NOT NULL DEFAULT now()` vào `conversation_members`.

**Rationale**:
- `conversation_members` đã là nơi tự nhiên: per-user-per-conversation. Role là thuộc tính của tư cách thành viên trong conversation cụ thể.
- VARCHAR(16) đủ cho 2 giá trị 'ADMIN'/'MEMBER' và để mở rộng future (vd 'MODERATOR') mà không cần migration nữa.
- DEFAULT 'MEMBER' → tất cả member DM cũ tự backfill thành MEMBER (DM không dùng role nên không sao).
- `joined_at` cần thiết cho FR-014 "auto-promote thành viên cũ nhất" — sort theo `joined_at ASC` chọn người đầu.

**Alternatives considered**:
- *(A)* Enum Postgres `room_role`: cần migration để mở rộng. VARCHAR thoáng hơn. Bác.
- *(B)* BOOLEAN `is_admin`: mất khả năng mở rộng vai trò. Bác.
- *(C)* Bảng riêng `room_roles(room_id, user_id, role)`: thêm bảng + join thừa khi đã có `conversation_members`. Bác.

---

## R3. Cấu trúc package backend — tách `room/` riêng hay merge vào `conversation/`?

**Decision**: Package riêng `com.example.chat.chat.room/`. Trong đó có `RoomController` (CRUD nhóm), `RoomMemberController` (quản lý thành viên), `RoomMessageController` (gửi/lấy lịch sử tin trong nhóm), service + DTO record tương ứng.

**Rationale**:
- Theo nguyên tắc 2 trong CLAUDE.md: "package theo nghiệp vụ". Nhóm chat là một nghiệp vụ riêng — đủ phức tạp để có package độc lập.
- Pattern này nhất quán với cách feature 013 đặt 3 sub-package `chat/conversation/{info,media,preferences}/`. Room thuộc cùng concept "conversation" nhưng tách rõ để code search nhanh.
- Tách `RoomMessageController` riêng (không gộp vào `RoomController`) vì messages là sub-resource, có pagination & idempotency của riêng nó.

**Alternatives considered**:
- *(A)* Gộp tất cả vào `RoomController` 1 file: file quá lớn, vi phạm SRP. Bác.
- *(B)* Để dưới `chat/conversation/room/`: tăng độ sâu thư mục không cần thiết — room đã đủ độc lập. Bác.
- *(C)* Đặt cùng `chat/dm/`: DM và Room khác biệt rõ về quản lý member. Bác.

---

## R4. Refactor `DmService.sendDm` để reuse cho Room

**Decision**: Tách lớp `MessageService` (mới) chịu trách nhiệm lõi "lưu message + publish realtime + extract URL + trigger link preview". `DmService.sendDm` và `RoomService.sendMessage` đều gọi `MessageService.send(conversationId, senderId, request)`.

**Rationale**:
- Logic gửi tin DM hiện đã phức tạp: validate content, idempotency theo `clientMessageId`, attachment URL prefix check, URL extraction, link preview async, publish Centrifugo. Toàn bộ logic này KHÔNG phụ thuộc DM/ROOM — chỉ phụ thuộc `conversation_id`.
- Việc tách `MessageService` lõi để Room reuse là OCP đúng nghĩa (Open/Closed thực dụng — không sửa code cũ đang chạy đúng, chỉ thêm facade).
- Refactor không thay đổi behavior DM, chỉ di chuyển code. Có integration test DM hiện có (đã pass) để verify regression.

**Alternatives considered**:
- *(A)* Duplicate logic gửi tin ở `RoomService`: vi phạm DRY nghiêm trọng. Bác.
- *(B)* Inheritance `RoomService extends DmService`: misuse — Room không IS-A DM. Bác.
- *(C)* Static utility `MessageUtils.send(...)`: mất constructor injection của Spring (publisher, repository, …). Bác.

---

## R5. Centrifugo channel & subscribe token cho Room

**Decision**: Kênh `chat:room:{roomId}` (đã quy ước trong roadmap). Subscribe token cấp qua `CentrifugoTokenService` mở rộng: trước khi cấp token, verify caller có trong `conversation_members` của roomId đó (giữ tương đồng với pattern subscribe-token plan tương lai trong Giai đoạn 5).

**Rationale**:
- Token-per-channel chứ không phải connect-token-mở-mọi-kênh: chống caller hợp lệ nghe lén kênh của user khác.
- Verify membership ở backend (DB query) — đây là single source of truth, không tin client claim.
- Kênh format `chat:room:{roomId}` đồng nhất với DM `chat:dm:{a}_{b}` về namespace `chat:*` đã có Centrifugo allow_subscribe=true cho member-only.

**Alternatives considered**:
- *(A)* Sử dụng connect-token Centrifugo (broad scope) + dựa channel allow_publish_for_client=false: hoạt động nhưng không chống nghe lén. Khi feature 5 hardening sẽ cần subscribe-token anyway → làm ngay từ đầu cho Room. Bác phương án "tạm thời connect-token".
- *(B)* Đặt channel theo `room:{id}` (không prefix `chat:`): phải config namespace Centrifugo mới. Bác — reuse namespace `chat:*` đã có.

---

## R6. UX — Bottom sheet bottom-right "Tạo nhóm" hay route fullscreen?

**Decision**: Route fullscreen `/rooms/new`. Mobile dùng MaterialPageRoute, web wide-screen dùng Dialog hoặc fullscreen tuỳ chọn (phase 1 chỉ fullscreen route để đơn giản).

**Rationale**:
- Quy trình tạo nhóm cần đủ chỗ cho: input name + search/select members + scrollable list + multi-select chips. Bottom sheet < 50% màn không đủ.
- Pattern Zalo dùng fullscreen flow cho tạo nhóm — match expectation user.
- Route đơn giản đường đi: button → `context.push('/rooms/new')`. Khi tạo xong: `context.go('/chat/$roomId')` để vào nhóm vừa tạo.

**Alternatives considered**:
- *(A)* Dialog with member picker: cảm giác "chật" trên mobile, không UX tốt. Bác.
- *(B)* Wizard 2 bước (1: chọn member, 2: đặt tên): thừa, 1 màn đủ. Bác.

---

## R7. Hiển thị tin nhắn nhóm — cluster theo sender

**Decision**: MessageBubble nhóm: chỉ tin **đầu cụm** của mỗi sender hiển thị avatar + tên. Cụm = chuỗi tin liên tiếp của cùng sender trong cùng phiên thời gian (vd ≤ 5 phút giữa 2 tin).

**Rationale**:
- Nếu mọi tin hiển thị avatar+tên → repeat info, gây nhiễu. Pattern chuẩn của Messenger/Telegram/Zalo: cluster bubbles.
- Cluster theo time-gap 5 phút (heuristic) — hai tin trong vòng 5 phút coi như cùng "lượt phát biểu". Quá 5 phút → tin mới được coi đầu cụm mới (vẫn cùng sender).
- Logic thực hiện ở Flutter render time, không lưu DB — đơn giản, không thay đổi schema.

**Alternatives considered**:
- *(A)* Mọi tin đều có avatar+tên: rối UI. Bác.
- *(B)* Không hiển thị avatar/tên gì (như DM): user không phân biệt được sender. Bác — nhóm cần avatar/tên.
- *(C)* Cluster strict theo "không có tin của người khác xen vào": phức tạp khi xen video call notification, system message. Time-gap 5 phút đơn giản hơn. Chấp nhận.

---

## R8. Avatar nhóm — placeholder sinh runtime hay lưu URL?

**Decision**: Phase 1 KHÔNG lưu URL avatar custom. Cột `avatar_url TEXT NULL` trong schema để chuẩn bị, nhưng hiện chỉ chấp nhận `null`. Frontend render placeholder: vòng tròn nền màu deterministic theo `roomId % palette.length` + icon group hoặc chữ cái đầu tiên của room name.

**Rationale**:
- Upload avatar đòi hỏi infra picker + crop + upload to MinIO + verify mime + serve URL — nhiều việc ngoài scope nhóm chat MVP.
- Placeholder generated client-side: rẻ, deterministic, không cần network.
- Lưu sẵn cột để feature riêng sau (upload custom) không cần migration.

**Alternatives considered**:
- *(A)* Bắt buộc upload avatar khi tạo nhóm: cản trở UX, làm phiền user. Bác.
- *(B)* Server-side generate SVG/PNG: thừa, client-side đủ. Bác.

---

## R9. Soft-delete vs hard-delete nhóm

**Decision**: Soft-delete bằng cột `deleted_at TIMESTAMPTZ NULL` trên `conversations`. Sau soft-delete: nhóm không xuất hiện trong `GET /api/conversations`, không cho phép subscribe Centrifugo, không cho gửi tin. Lịch sử tin nhắn KHÔNG xoá vật lý.

**Rationale**:
- Recovery: admin support có thể rollback nếu xoá nhầm.
- Audit: giữ lịch sử tin nhắn cho điều tra nếu cần.
- Đơn giản: 1 cột flag, query thêm `WHERE deleted_at IS NULL` ở mọi list.

**Alternatives considered**:
- *(A)* Hard-delete cascade: mất data, không recoverable. Bác.
- *(B)* Archive table riêng: thừa với scope hiện tại. Bác.

---

## R10. Auto-promote admin cuối khi rời nhóm

**Decision**: Trong cùng giao dịch DB của thao tác "leave room": (1) check role caller; (2) nếu caller là admin VÀ là admin DUY NHẤT VÀ còn ≥ 2 thành viên → SELECT thành viên có `joined_at ASC` LIMIT 1 (không phải caller) → UPDATE role='ADMIN'; (3) DELETE caller khỏi `conversation_members`; (4) nếu sau delete còn 0 thành viên → soft-delete nhóm.

**Rationale**:
- Cùng giao dịch → atomic, không có khoảnh khắc nhóm không có admin (FR-014, SC-005).
- Sort `joined_at ASC` = thâm niên nhất → ưu tiên người có hiểu biết nhất về nhóm.
- Edge case "1 admin còn lại = creator + 0 thành viên khác" → step 4 soft-delete (không có ai để promote).

**Alternatives considered**:
- *(A)* Yêu cầu admin chỉ định người kế nhiệm: cản trở UX, nhiều click. Bác.
- *(B)* Promote ngẫu nhiên: không deterministic, khó debug. Bác.
- *(C)* Chạy job background: có khoảnh khắc nhóm vô chủ → vi phạm SC-005. Bác.

---

## R11. Realtime event cho thay đổi member/metadata

**Decision**: Publish lên kênh `chat:room:{roomId}` với 3 loại event mới:
- `room.member_added` — payload `{userId, role, joinedAt}`.
- `room.member_removed` — payload `{userId, reason: "kicked"|"left"}`.
- `room.member_role_changed` — payload `{userId, newRole}`.
- `room.updated` — payload `{name?, avatarUrl?}` (đổi metadata).
- `room.deleted` — payload `{}` (soft-delete).

Khi thêm member mới: publish riêng `system:<newUserId>` event `room.joined` để conversations list của user đó tự cập nhật.

**Rationale**:
- Sử dụng Centrifugo `Publish` HTTP API từ backend (đã có pattern).
- Phân loại event đủ thông tin để client decide refresh full vs patch state.
- Kênh `system:<userId>` đã có (typing-indicator feature 004) — reuse cho personal notification.

**Alternatives considered**:
- *(A)* Single event "room.changed" với delta JSON: client phải parse delta, tăng complexity. Bác — split event cụ thể.
- *(B)* Không publish realtime, client poll `GET /api/conversations`: trễ, không real-time. Bác.

---

## R12. Idempotent createRoom

**Decision**: `POST /api/rooms` chấp nhận optional field `clientRoomId` (UUID do FE sinh). Backend lưu vào `conversations.client_room_id` (cột tạm — chỉ cho ROOM type, NULL cho DM). UNIQUE INDEX partial `(client_room_id) WHERE client_room_id IS NOT NULL`. Khi POST trùng id → trả về room đã tạo, không tạo mới.

**Rationale**:
- User bấm "Tạo nhóm" → mạng chậm → bấm lại → tạo nhóm trùng. Idempotency tránh hành vi xấu này.
- Pattern đã có cho messages (`client_message_id`). Áp dụng tương tự cho rooms.

**Alternatives considered**:
- *(A)* Không cần idempotency, user tự xoá nhóm duplicate: UX kém. Bác.
- *(B)* Idempotency middleware chung dựa header Idempotency-Key: chuẩn hơn nhưng over-engineer cho 1 endpoint. Bác (nếu mở rộng nhiều endpoint sau thì refactor).

---

## R13. Hiển thị nhóm trong conversations list

**Decision**: Mở rộng `ConversationSummary` (đã có) thêm field `name`, `avatarUrl`, `memberCount` (NULL cho DM). Frontend `ConversationTile` branch theo `type`:
- DM: avatar peer + displayName + "Bạn: …" preview.
- ROOM: placeholder avatar nhóm + room name + "<sender displayName>: …" preview.

Preview tin cuối: backend lookup sender `displayName` join với users, trả kèm `lastMessageSenderDisplayName` (NULL nếu DM).

**Rationale**:
- ConversationsService.list đã trả mọi conversation user là member — chỉ cần thêm metadata.
- Sender name của tin cuối: query join sẽ ảnh hưởng perf không đáng kể vì đã JOIN messages cho preview rồi.

**Alternatives considered**:
- *(A)* Client tự fetch user info từng row: N+1 query trên FE. Bác.
- *(B)* Cache sender_display_name vào `messages.sender_name_cached`: schema rộng cho ít lợi ích. Bác.

---

Tóm tắt: 13 quyết định kỹ thuật, không có NEEDS CLARIFICATION nào còn lại. Sẵn sàng cho Phase 1 (data-model + contracts + quickstart).
