# Roadmap — App Chat

> Lộ trình phát triển ứng dụng chat cá nhân với kiến trúc:
> **Flutter (client) ⇄ Spring Boot (REST API/auth) ⇄ Centrifugo (realtime) ⇄ Redis/Postgres**

Ngày khởi tạo: 2026-05-14
Cập nhật gần nhất: 2026-07-02 (đồng bộ với code thực tế — migration Flyway tới `V34`)

---

## Tổng quan các giai đoạn

| Giai đoạn | Mục tiêu | Trạng thái |
|-----------|----------|-----------|
| 0. Khởi tạo | Bootstrap repo, Centrifugo, Spring Boot skeleton, Flutter skeleton | ✅ Xong |
| 1. Auth & 1-1 chat | Đăng ký/đăng nhập, danh sách bạn, chat 1-1 realtime | ✅ Xong (auth + refresh token + DM send/history + user-search + list-conversations) |
| 2. Lịch sử & file | Lưu lịch sử tin nhắn + upload ảnh/file/sticker/contact/link preview | ✅ Xong (Postgres + MinIO + toàn bộ message actions) |
| 3. Nhóm chat | Tạo phòng nhóm, mời thành viên, role admin, transfer-ownership | ✅ Xong (spec 014 — code hoàn chỉnh; tasks.md chưa tick hết) |
| 4. UX nâng cao | Typing indicator, quick-like, format text, emoji, push notification | ✅ Phần lớn xong (còn read receipt đầy đủ + presence) |
| 5. Production-ready | Observability, deploy, CI/CD, security hardening | 🚧 Một phần (đã có prod compose + nginx + build web; còn CI/CD + metrics + subscribe-token) |
| 6. Mở rộng ngoài kế hoạch gốc | Avatar, Work (họp/việc), appointment, biệt danh, share-receiver | 🚧 Đang hoàn thiện (avatar 015 dở, còn lại đã chạy) |

> **Lưu ý về trạng thái tasks.md**: một số `specs/NNN/tasks.md` (đặc biệt 014, 015) có checkbox tụt lại so với code thực tế — code đã hiện thực nhưng chưa tick. Bảng trên phản ánh **trạng thái code thật** (đối chiếu package + migration + git log), không phải số checkbox.

---

## Giai đoạn 0 — Khởi tạo (xong)

- [x] Centrifugo chạy local với namespace `chat` (`centrifugo-config/config.json`)
- [x] Spring Boot `chat-backend` chạy port 8080, endpoint `/api/test/{ping,token,publish}`
- [x] JWT service phát hành token kết nối Centrifugo (HMAC SHA256)
- [x] Flutter project tạo bằng template
- [x] `lib/main.dart` sạch (template lỗi cú pháp đã được sửa từ commit bootstrap)
- [x] `docker-compose.dev.yml` cho centrifugo + redis + postgres + minio (`docker compose config` xanh)
- [x] Tài liệu `setup.md`, `architecture.md`

## Giai đoạn 1 — Auth & 1-1 chat

### Backend
- [x] Bảng `users` (Postgres, qua Flyway `V1__init.sql`)
- [x] Endpoint `POST /api/auth/register`, `POST /api/auth/login` trả JWT app (HS256, 7 ngày)
- [x] Filter xác thực JWT app cho mọi endpoint `/api/**` (trừ auth) — `AuthFilter` + `AuthEnforcementFilter`
- [x] Endpoint `GET /api/me` trả thông tin user
- [x] Endpoint `GET /api/centrifugo/token` thay cho `/api/test/token`, lấy `userId` từ JWT
- [x] Endpoint `POST /api/chat/dm/{peerId}/messages` → publish vào kênh `chat:dm:{a}_{b}` (a < b)
- [x] Endpoint `GET /api/chat/dm/{peerId}/messages` → lịch sử DM, phân trang theo `before`, lấy từ Postgres
- [x] Endpoint `GET /api/users/search?q=...` → tìm user theo prefix(username) / substring(displayName), loại trừ caller
- [x] Endpoint `GET /api/conversations` → list DM gần đây của user hiện tại với peer info + last message preview
- [x] Idempotency cho `send` qua `clientMessageId` (DB-level unique partial index)
- [x] Integration test (Testcontainers/local Postgres) phủ 4 endpoint DM với 65+ test cases

### Frontend (Flutter)
- [x] Thêm deps: `centrifuge`, `http`, `flutter_riverpod`, `go_router`, `flutter_secure_storage`
- [x] Screen Login / Register (có client-side validation)
- [x] Lưu JWT app vào secure storage (`flutter_secure_storage`)
- [x] `SplashScreen` bootstrap `/api/me` để tự auto-login hoặc đẩy về `/login`
- [x] `ApiClient` interceptor 401 → clear token + notify router refresh
- [x] Service `CentrifugoService`: connect bằng token, subscribe kênh DM
- [x] Screen danh sách hội thoại đọc list thật từ `/api/conversations` (empty state + last message preview + tiền tố "Bạn:")
- [x] Screen `UserSearchScreen` (route `/search`) — debounce 300ms, hủy response cũ, tap mở chat
- [x] Screen chat với history load khi mở + banner trạng thái realtime
- [x] Gửi tin nhắn qua REST (backend publish hộ)

### Centrifugo
- [x] Khoá `allow_publish_for_client: false` cho namespace `chat`, chỉ cho subscribe (backend chịu trách nhiệm publish)
- [ ] Bật `proxy.connect` (tuỳ chọn) để xác thực qua backend

## Giai đoạn 2 — Lịch sử & file

- [x] Postgres: bảng `messages`, `conversations`
- [x] Backend lưu mỗi tin nhắn vào Postgres trước khi publish
- [x] Endpoint phân trang lịch sử `GET /api/chat/dm/{peerId}/messages?before=...`
- [x] Endpoint `GET /api/users/search` — tìm user theo prefix(username) / substring(displayName)
- [x] Endpoint `GET /api/conversations` — list DM gần đây của user hiện tại với last message preview
- [x] **Message Actions UX (feature 003 — Zalo-aligned)**:
  - [x] Reply có quote (snippet ≤ 80 ký tự) + cấm reply tin đã thu hồi
  - [x] Recall không giới hạn thời gian: cascade xoá reactions + auto-unpin
  - [x] Forward multi-recipient atomic + idempotent theo `clientBatchId`
  - [x] Bookmark cá nhân ("Tin nhắn quan trọng") + màn list xuyên DM
  - [x] Delete-for-me persist (single + batch ≤ 50) + cascade bookmark
  - [x] Multi-select batch (Copy / Forward / Hide)
  - [x] Submenu "Tuỳ chọn khác" (stub: Lưu cloud / Đọc thành tiếng)
- [x] **Attachment Media (feature 008)** — gửi ảnh/video qua DM:
  - Backend: `POST /api/attachments` multipart, validate magic-byte (Tika) + size theo kind (10MB ảnh / 25MB video) + allowlist mime; upload MinIO qua AWS SDK S3 (path-style). Migration V11 thêm cột attachment_mime/size/name/width/height/duration_ms; `MessageContentType` constants (text/image/video).
  - `DmService.send` accept `attachment` ref, verify URL prefix khớp `app.storage.public-base-url` chống fake URL; payload realtime + history thêm field optional `attachment` + `contentType`.
  - Frontend: `image_picker` multi-select ≤10 ảnh, `AttachmentRepository` upload multipart, `MessageBubbleImage` render inline (cached_network_image) với aspect ratio từ metadata, `MediaViewer` fullscreen InteractiveViewer pinch-zoom. Video render placeholder play icon (thumbnail extract để feature sau).
- [x] **Attachment File (feature 009)** — gửi file generic qua DM:
  - Backend: reuse infra 008. `MessageContentType.FILE`, mở rộng `allowed-mimes` (pdf/docx/xlsx/pptx/zip/rar/7z/tar/gz/txt/csv); `max-file-mb=50`; `objectKey` prefix `file/YYYY/MM/uuid.ext`. Multipart limit nâng 30→55MB. Cấm executable (mime ngoài allowlist → 400 INVALID_MIME). DmService derive contentType qua mime: image/* → image; video/* → video; còn lại → file.
  - Frontend: `file_picker` (web `withData=true`), `url_launcher` mở file. `MessageBubbleFile` card icon-theo-extension + tên + size human-readable (B/KB/MB) + nút download icon, tap → mở qua launchUrl.
- [x] **Search-in-Conversation (feature 018)** — tìm tin nhắn / file trong DM hiện hành, panel bên phải toggle exclusive với Info panel:
  - Backend: package mới `chat/conversation/search/`. Endpoint `GET /api/chat/dm/{peerId}/search?q=&senderId=&from=&to=&scope=text|file&limit=&before=`. Native SQL `ILIKE` case-insensitive, escape `%`/`_` chống bypass filter. Loại tin recall + deleted + hide-for-me. Date range inclusive boundaries (UTC 00:00..23:59). Pagination cursor `before=createdAt`. 14 IT pass (TextScope/Filters/FileScope/Guard).
  - Frontend: thư mục `lib/features/chat/search/`. `ChatSearchPane` với header X + search input debounce 300ms + filter row (SenderFilterChip + DateFilterChip) + 2 tab Tin nhắn / File + result list infinite scroll. `SenderFilterChip` dropdown DM 1-1 = 2 option (Bạn + peer). `DateFilterChip` dialog: preset (Hôm nay / 7 / 30 / 90 ngày qua) + 2 date input custom. Click result → set `highlightedMessageIdProvider` → `ChatScreen._applyHighlight` scroll tới + bật `_highlightedId` 2s → `MessageBubble` render border vàng + background highlight. `ChatHeader` icon Search wire vào `chatSearchOpenProvider`; `ChatShell` toggle exclusive với info panel cùng cột 4. Reuse `HighlightText` từ feature 010. 157 FE test pass.
- [x] **Rich Link Preview (feature 017)** — render rich card OG metadata cho tin text có URL, giống Zalo:
  - Backend: migration V16 thêm 4 cột `link_title / link_description / link_image_url / link_site_name` vào `messages`. Package mới `chat/linkpreview/`: `LinkPreviewFetcher` (JDK HttpClient + JSoup parse OG/og:* + fallback `<title>` / `<meta name=description>`; SSRF guard chặn loopback/private/link-local 169.254.x; connect 3s, request 5s, body cap 1MB) + `LinkPreviewService` (@Async, persist + publish event `message.link_preview.updated` qua Centrifugo). Wire vào `DmService.send` sau khi save (non-blocking). Forward copy nguyên 4 cột link_* + has_url + first_url (không re-fetch). `MessagePayload.of()` thêm field `linkPreview` — propagate qua mọi response (history/pin/bookmark/forward). 12 unit test fetcher + SSRF guard test (264 BE test pass).
  - Frontend: model `LinkPreview` + field trên `ChatMessage`. Widget `LinkPreviewCard` (URL trên cùng + image og:image 16:10 + title bold + site name + domain rút www. prefix; tap toàn card → `url_launcher` mở browser). `MessageBubble` text branch render conditional rich card khi `linkPreview != null && contentType=='text' && !isRecalled` (fallback markdown auto-link nếu chưa fetch). `CentrifugoService._parseEvent` xử lý type mới + `ChatLinkPreviewUpdatedEvent` → `ChatScreen._applyLinkPreview` copyWith vào tin tương ứng. 3 widget test card (157 FE test pass).
- [x] **Conversation Info Panel (feature 013)** — panel "Thông tin hội thoại" cho DM 1-1, lấy cảm hứng từ Zalo:
  - Backend: 2 migration V14 (per-user `pinned_at` + `muted_until` trên `conversation_members`) + V15 (`has_url` + `first_url` trên `messages`, partial index). 3 package mới `chat/conversation/{info,media,preferences}`. 6 endpoint mới: `GET /api/conversations/{id}/info`, `/media?type&limit&before`, `/files`, `/links`; `PUT /api/conversations/{id}/{pin|mute}`. Mở rộng `GET /api/conversations` trả `isPinned` + `mutedUntil` + sort `pinned_at DESC NULLS LAST, last_message_at DESC`. `UrlExtractor` (regex `https?://...`) wired vào `DmService.sendDm` set `has_url`/`first_url` write-time (không backfill). Mọi endpoint verify membership (403 nếu non-member). 252 BE test pass — bao gồm 21 IT cover Info/Pin/Mute/Media/Files/Links + 18 unit UrlExtractor + per-user invariant (user A pin/mute không ảnh hưởng user B).
  - Frontend: thư mục mới `lib/features/chat/info/` với 11 file (panel + 8 widget + 3 screen fullscreen + state). Responsive: width ≥1024px → cột 4 side-by-side trong `chat_shell.dart`; <1024px → push route `/chat/:peerId/info`. `ChatHeader` icon `info_outline` toggle panel/route theo width. `ConversationTile` hiển thị icon mute (chuông gạch) + grey-out badge unread khi đang mute (FR-012). `ConversationsScreen` sort theo `isPinned` từ server. Bottom sheet mute 4 thời lượng + "Bỏ tắt thông báo" conditional. Section "Tạo nhóm" disabled với toast "Sắp ra mắt" (chuẩn bị feature 014). 154 FE test pass.
  - Out of scope (feature riêng): đổi tên gợi nhớ (016), nhắc hẹn (015), tạo nhóm thực sự (014), thiết lập bảo mật.
- [x] **Contact Card & More Menu (feature 012)** — gửi danh thiếp + menu "..." gom stub:
  - Backend: 4 cột nullable `messages.contact_*` (V13, soft FK — admin xoá user không cascade phá tin cũ). `MessageContentType.CONTACT`; `POST /messages` extend với field optional `contact` (mutually exclusive — derive content-type ở service). Validate `INVALID_CONTACT` khi userId không tồn tại hoặc username/displayName rỗng; `CONFLICTING_FIELDS`/`EMPTY_MESSAGE` cho mọi vi phạm. Forward preserve content_type=CONTACT + copy 4 cột. Snapshot tại send-time, không re-fetch (privacy: tránh leak khi user đổi tên).
  - Frontend: route `/pick-contact` (modal fullscreen) reuse `UserSearchPane` (tách từ `UserSearchScreen` — refactor cross-cutting). `MessageBubbleContact` card avatar + displayName + @username + button "Mở chat" → callback router `/chat/<userId>`. Defense-in-depth: tap "Mở chat" trên card chính mình → snackbar. `MoreActionsSheet` bottom sheet 4 action (Gửi danh thiếp active + Tin nhắn thoại / Vị trí / Bình chọn stub). Composer thay nút mic stub bằng nút "..." mở sheet. Privacy: chỉ gửi public info (id/username/displayName/avatarUrl), KHÔNG share email/phone.
- [x] **Sticker Pack (feature 011)** — gửi sticker preset qua DM:
  - Backend: 2 bảng mới `sticker_packs` + `stickers` (V12); cột `messages.sticker_id` soft FK (admin hard-delete sticker không cascade phá tin cũ). Endpoint `GET /api/stickers/packs` + `/packs/{packId}` chỉ trả pack/sticker active. `MessageContentType.STICKER`; `POST /messages` extend với field optional `stickerId` (mutually exclusive — derive content-type ở service); validation `INVALID_STICKER`/`CONFLICTING_FIELDS`/`EMPTY_MESSAGE`. JOIN sticker lúc serialize payload → realtime/history return full metadata. Forward sticker copy `sticker_id` sang tin mới.
  - Frontend: `StickerPickerSheet` bottom sheet (tab pack + tab "Gần đây") qua `flutter_riverpod`; lazy load sticker per pack, cache in-memory. `MessageBubbleSticker` cap cạnh dài 120 logical pixel giữ aspect (square/landscape/portrait); fallback "Sticker không khả dụng" khi sticker bị hard-delete. `RecentStickerRepository` shared_preferences key `sticker_recent_<userId>` (≤20, FIFO, scoped userId chống cross-user). Wire nút sticker trong composer. Seed: script `make seed-stickers` idempotent (mc cp + SQL INSERT ON CONFLICT).

## Giai đoạn 3 — Nhóm chat (feature 014 — ✅ xong)

> Code đã hiện thực đầy đủ (backend package `chat/room` + frontend `features/chat/room` 15 file). Checkbox trong `specs/014-group-chat/tasks.md` chưa được tick hết nhưng chức năng đã chạy (git log có `fix(group-creation)`, `feat`… về nhóm).

- [x] Nhóm dùng chung bảng `conversations` + `conversation_members` (type=ROOM); migration `V17__room_metadata` (tên/avatar nhóm) + `V24__room_event_outbox`
- [x] Kênh Centrifugo `chat:room:{roomId}`
- [x] Tạo nhóm (`POST /api/rooms`, idempotent theo `clientRoomId`), gửi/nhận tin trong nhóm (`RoomMessageController`), render sender info theo cụm
- [x] Quản lý thành viên: thêm/kick (`POST|DELETE /api/rooms/{id}/members/...`), đổi role (`PUT .../role`), rời nhóm (`POST .../leave`), **chuyển quyền chủ nhóm** (`PUT .../transfer-ownership`)
- [x] Phân quyền admin/member (admin-only cho thao tác đặc quyền, bảo vệ "admin cuối cùng", auto-promote khi admin rời)
- [x] Cập nhật/xoá nhóm (`PUT|DELETE /api/rooms/{id}` — soft-delete), info panel + members screen + manage sheet bên FE
- [x] Subscribe-token verify membership per-channel — **đã enforce** (config chạy `centrifugo-config/config.json` đặt `allow_subscribe_for_client: false` cho namespace `chat`/`typing`/`system`; backend cấp token qua `CentrifugoTokenController` chỉ khi `verifyMembership` pass; khoá bằng `CentrifugoTokenControllerIT` — 10 test). App-level verify vẫn giữ ở mọi endpoint room như lớp phòng thủ thứ hai.
- [x] Realtime event quản lý nhóm ở FE (`room.member_added/removed/role_changed`, `room.updated/deleted/owner_transferred`) — trước đây rơi vào `ChatMessage.fromJson` gây `TypeError`; nay parse thành `RoomManagementEvent`, invalidate `roomInfo/roomMembers` + đẩy user ra khi bị kick/nhóm giải tán
- [x] **Ghim tin nhắn trong nhóm (feature 025 — code xong, chờ smoke tay)**: trước đây `PinService` chặn cứng mọi hội thoại không phải DM nên bấm ghim trong nhóm báo `400 UNSUPPORTED`, dù menu vẫn hiện nút. Backend: pin phát lên kênh `chat:room:{id}`, thêm `GET /api/rooms/{roomId}/pins` (items ≤ 50 mới nhất + `events` theo cửa sổ `from`/`before`), rate limit 30 thao tác/phút/user cho `PUT /api/chat/messages/{id}/pin`. Mọi thành viên đều ghim/bỏ ghim được; danh sách ghim giống nhau với mọi thành viên (không lọc theo `history_cleared_at`). Đường dựng payload của pin list gộp về `MessageService.buildPayload` nên nay đủ sticker/poll/lịch hẹn/vị trí/mentions/senderName. Frontend: `RoomRepository.listPinsRoom`, bootstrap + reconnect nhóm nạp pins/dấu vết, phân trang lấy dấu vết theo cửa sổ, banner và chip resolve tên **thành viên** (không phải tên nhóm), toast khi tin ghim đã bị ẩn khỏi lịch sử riêng. Realtime không phải sửa gì — parse và render pin vốn đã trung lập với loại hội thoại. 672 test backend xanh (26 `PinControllerIT`). **Còn lại**: smoke test tay 2 thiết bị theo `specs/025-room-message-pin/quickstart.md`
- [x] **Màn chi tiết bình chọn (feature 026 — code xong, chờ smoke tay)**: bình chọn đã có từ feature 012 nhưng không trả lời được câu hỏi "ai chọn phương án nào" — dưới mỗi phương án chỉ là hàng hình người chung chung, không tên, không chạm được. Backend chỉ sửa một chỗ: `PollVoteRepository` đổi sang `findByPollIdOrderByCreatedAtAscUserIdAsc` — trước đó truy vấn không có `ORDER BY` nên thứ tự `voterIds` đổi ngẫu nhiên sau mỗi lần UPDATE, khiến danh sách người bỏ phiếu nhảy chỗ giữa hai lần mở. Thứ tự này nay là **hợp đồng** (xem `docs-app-chat/api.md` mục Bình chọn). Frontend: `poll_detail_sheet.dart` mới — hàm thuần `buildPollDetailGroups` gom người theo phương án, sắp giảm dần theo phiếu (khoá phụ là thứ tự gốc vì `List.sort` của Dart không ổn định), ẩn phương án 0 phiếu, nhóm "Chưa bình chọn" xếp cuối; lớp phủ dạng bottom sheet (màn hẹp) / hộp thoại (màn rộng), lưới 2 cột ảnh đại diện **thật** + tên, chỉ đọc, cập nhật realtime qua `ValueNotifier` vì lớp phủ nằm ngoài cây widget của danh sách tin. Hàng ảnh đại diện trên bong bóng được tách hẳn khỏi vùng chạm bỏ phiếu — trước khi tách, chạm để xem chi tiết sẽ đổi luôn phiếu của chính mình. Danh tính tra từ `_roomMembers` đã nạp sẵn nên không phát sinh truy vấn (lo ngại N+1 ghi trong code cũ đã lỗi thời từ feature 014). 26 test frontend mới + 2 IT backend. **Còn lại**: smoke test tay theo `specs/026-room-poll/quickstart.md` (15 bước, có sẵn SQL tạo 200 phiếu để đo tải)

## Giai đoạn 4 — UX nâng cao

- [x] Typing: publish event `typing` vào kênh phụ (feature 004, namespace `typing` riêng, debounce 2s)
  - [x] Mở rộng: chỉ báo "đang gõ" trên item của conversations list khi user không đang mở DM (qua kênh `system:<myId>`)
- [x] **Quick Like (feature 005, Zalo-style)**: nút 👍 thay vị trí Send khi composer rỗng — tap gửi 1 tin nhắn `👍` vào hội thoại (reuse `_send`), throttle 2s. Render emoji bằng Fluent UI Emoji 3D image để consistency cross-platform trên Flutter Web
- [x] **Text formatting inline (feature 006)**: markdown light style Zalo/WhatsApp `*bold*`, `_italic_`, `~strike~`, `` `code` ``, auto-link `https://...`. Parser FE-only (raw text vẫn lưu nguyên), render bằng `Text.rich`. Toolbar mini 4 nút (B/I/S/code) hiện trong composer khi user select text → tap wrap quanh selection
- [x] **Emoji picker (feature 007)**: nút emoji trong hàng action composer → toggle inline panel `EmojiPicker` (8 category, search, recent — qua package `emoji_picker_flutter`). Chọn emoji → chèn tại cursor. Refactor `ComposerActionRail` 1 lần (cross-cutting): tách hàng 5 nút thành widget riêng + class `ComposerAction`
- [~] Read status: đồng bộ trạng thái đã đọc giữa các thiết bị (git `feat(notification): ... sync read status across devices`). Read receipt hiển thị đầy đủ (đánh dấu "đã xem" trên bubble) — còn hoàn thiện.
- [ ] Presence: dùng tính năng `presence` của Centrifugo (đã bật) — chưa wire UI online/offline đầy đủ
- [x] **Push notification (FCM) — đã triển khai**: package `notification/` + `DeviceTokenController`, migration `V29__create_device_tokens_table`, tích hợp Firebase (`firebase-service-account.json`), gửi qua **Outbox pattern** (`common/outbox/OutboxService`) đảm bảo phát tin cậy. Đã fix nhiều vấn đề Android (notification channel v3, data-only payload chống grouping, background presentation, iOS). Web Push: chưa.

## Giai đoạn 5 — Production-ready (🚧 một phần)

- [x] Deploy infra: `docker-compose.prod.yml` + `nginx.conf` + build web (`frontend-dist/`) — có bước release thủ công (`chore(release): build web and initialize firebase`)
- [x] Rate limit ở biên (package `common/ratelimit`)
- [x] Tối ưu hiệu năng dữ liệu: **partition bảng `messages`** (`V27`), messages metadata JSONB (`V25`), search index (`V23`), nhiều index tối ưu (`V28`, `V32`, `V34`), background task runner (`V26`, `common/task`)
- [ ] Logging có cấu trúc (Logback JSON) + trace ID
- [ ] Prometheus metrics cho Spring Boot và Centrifugo + Dashboard Grafana
- [ ] CI: GitHub Actions chạy `mvn test`, `flutter test`, build image
- [ ] Hardening: CORS chuẩn production, rotate JWT secret
- [x] **Secure attachment access (feature 016)** — khoá quyền truy cập file đính kèm + dọn file mồ côi (spec `specs/016-secure-attachment-access/`):
  - Bucket `chat-attachments` tắt anonymous download (`mc anonymous set none`; avatars giữ public). Mọi link tải là presigned GET TTL 15' ký tại `MessagePayload`/`AttachmentPayloadBuilder` — đính sẵn trong mọi response chứa tin nhắn; endpoint mới `GET /api/attachments/{id}/url` refresh link có kiểm tra membership (member/recall/rời nhóm → 403), rate limit 120/60s.
  - Bảng `attachments` (V40) quản lý vòng đời PENDING→ATTACHED→DELETED; gửi tin chuyển sang `attachment.attachmentId`, verify nội dung thật sau presigned upload (HEAD size + Tika 16KB đầu; khai gian → 400 + xoá object). Backfill một lần V41 cho tin cũ (idempotent, forward chia sẻ row).
  - `AttachmentGcJob` dọn PENDING quá 24h (`app.attachment.orphan-hours`); `MessageGcJob` chỉ xoá object khi tin sống cuối cùng tham chiếu bị purge.
  - FE: `cacheKey = attachment.id` (URL đổi chữ ký không vỡ cache), tự refresh link hết hạn khi render lại / trước khi tải file. Test: 17 IT + 5 unit BE, 3 widget test FE.
- [x] **Subscribe-token cho mọi kênh `chat:*` + `typing:*` + `system:*`** (xem feature 004 research.md R7, feature 014 T015/T017) — chống user A nghe lén kênh của user B/C khi có JWT Centrifugo hợp lệ. Đã enforce ở config đang chạy (`allow_subscribe_for_client: false`) + verify membership backend + test `CentrifugoTokenControllerIT`. Còn tuỳ chọn: siết `without_namespace.allow_subscribe_for_client` (hiện `true`, nhưng app không dùng kênh không-namespace) và đảm bảo config prod giữ nguyên thiết lập này.

## Giai đoạn 6 — Mở rộng ngoài kế hoạch gốc

Các tính năng đã hiện thực trong code nhưng không nằm trong lộ trình 0–5 ban đầu.

- [x] **Xem nhanh tài liệu (feature 019)** — chạm tài liệu trong khung chat mở xem nhanh in-app thay vì tải thẳng về máy (lấy Zalo làm chuẩn). Giai đoạn 1: **PDF** render bằng `pdfrx` (đa nền tảng, `DocumentViewer` cuộn/zoom + nút "Tải về máy"); **ảnh/video** tái dùng viewer in-app sẵn có, bổ sung nút tải về nhất quán. **Office (docx/xlsx/pptx) & định dạng khác chưa preview** — giữ tải về / mở app ngoài. Phân loại qua `Attachment.previewKind` (mime chính, đuôi phụ). Thuần FE, backend không đổi (tái dùng presigned `refreshUrl`). Web cần bật CORS bucket, nếu không thì suy biến về tải-về. Test: 9 unit + 4 widget FE. Spec: `specs/019-document-quick-preview/`.
- [x] **Xem nhanh tài liệu Office (feature 020)** — nối tiếp 019 cho docx/xlsx/pptx. **Thuần frontend, KHÔNG convert ở backend**: chạm Office → mở **Microsoft Office Online viewer** (`view.officeapps.live.com/op/embed.aspx`) — mobile/web nhúng in-app (webview_flutter / iframe), desktop mở trình duyệt ngoài (url_launcher). Backend không đổi (dùng lại presigned `refreshUrl`). `PreviewKind.office`. **Ràng buộc**: viewer của Microsoft tự tải file từ Internet nên chỉ chạy ở **production** (domain công khai); link local/dev → suy biến tải-về (guard `isLocalUrl`). Quyết định: chấp nhận file đi qua Microsoft đổi lấy render đúng (đặc biệt Excel — bảng tương tác, tránh cắt trang như convert PDF). Test: FE unit `previewKind` + widget affordance. Spec: `specs/020-office-pdf-preview/` (đã pivot từ hướng convert-PDF/Gotenberg sang viewer online).
- [x] **My Documents — kho cá nhân (feature 030 + 031)** — hội thoại `type='self'` làm kho riêng của mỗi người: gửi thẳng, "Lưu vào My Documents" một chạm từ hội thoại bất kỳ (sao chép, dùng chung file với tin gốc — không nhân bản byte), duyệt theo tab Ảnh/Tệp/Liên kết/Văn bản. Kho không xoá được, không sinh push, luôn `unreadCount = 0`. **Đợt 2 (031)**: hạn mức **5GB/người** qua `APP_MY_DOCUMENTS_QUOTA_MB` (nâng từ 100MB ngày 2026-08-10 — trần này tính **mỗi người**, phải hạ lại nếu đĩa máy chủ chật), thẻ dung lượng + phân rã theo loại + cảnh báo 80%, màn dọn dẹp (sắp theo kích thước, chọn nhiều, xoá thật, nhảy về tin gốc), và nội dung **lưu tạm 30 ngày** khi vượt trần — lưu không bao giờ bị chặn. Diện lưu trữ thuộc **mục trong kho** (`my_document_items`, `V52`) chứ không thuộc file: `V53` gỡ hai cột `storage_class`/`expires_at` mà đợt 1 đặt nhầm lên `attachments`, vì file dùng chung với tin ngoài kho. Test: 31 IT BE + 13 widget FE. Spec: `specs/030-my-documents/`, `specs/031-my-documents-storage/`.
- [x] **Quản lý thẻ phân loại (feature 028)** — thẻ "Phân loại" từ 6 chuỗi hard-code ở frontend trở thành thực thể riêng của từng user (`user_tags`, migration `V47`): thêm / sửa tên–màu / xoá / kéo-thả sắp thứ tự, và gán hội thoại từ **cả hai phía** (từ hội thoại chọn thẻ, hoặc từ thẻ chọn nhiều hội thoại). `conversation_members.assigned_tag` (tên thẻ) đổi thành `assigned_tag_id`, API trả `assignedTagId` — đổi tên thẻ không còn làm mất phân loại đã gán. Xoá thẻ hỏi xác nhận kèm số hội thoại bị ảnh hưởng. FE: `features/chat/tags/` (hộp thoại một khung hai trang kiểu Zalo) + `tagsProvider` là nguồn sự thật duy nhất, gỡ 5 chỗ lặp danh sách thẻ. Test: 19 IT BE + 5 widget FE.
- [~] **Avatar user & nhóm (feature 015)** — upload/crop/xoá avatar cho user và nhóm, đa kích thước lưu MinIO, publish realtime `avatar.updated`. Migration `V18__avatar`, package `avatar/`. Đang hoàn thiện (còn UI đổi ảnh nhóm cho admin, GC job dọn ảnh trashed, một số test — xem `specs/015-avatar-user-group/tasks.md`).
- [x] **Work — Họp & Công việc** (`work/`): quản lý cuộc họp (Meeting + participant) và công việc (Task), migration `V30__create_meetings_tasks_tables` + `V32` index. FE: `features/work/` (lịch, tạo họp, tạo task). Mở rộng app sang mảng cộng tác.
- [x] **Appointment / đặt lịch hẹn trong chat** (`chat/appointment`, `V21__appointment`).
- [ ] ~~**Stranger chat**~~ — **đã bỏ**. Logic (kết bạn/chặn, hàng chờ duyệt tin người lạ) vào ở commit `4ce01fd` (2026-06-02) rồi bị gỡ ngay ở `a182004`. Phần schema sót lại (`V19`) và mục lọc "Tin nhắn từ người lạ" trên danh sách hội thoại được dọn ở `V75` (2026-09-27).
- [x] **Biệt danh per-conversation** (`V33__add_conversation_nicknames`) + **profile mở rộng** (`V31__add_profile_fields`, `features/profile`).
- [x] **Share receiver** — nhận nội dung (hình ảnh) chia sẻ từ app khác vào chat (`features/share_receiver`, commit mới nhất `feat: nhận chia sẻ hình ảnh`).
- [x] **Refresh token** cho phiên đăng nhập dài (`V22__add_refresh_tokens`, `V28` index).
- [x] **@mention trong nhóm (lưu theo userId)** — nhắc `@thành viên` / `@All` trong tin nhóm.
  - Frontend (Nhóm A — làm sạch): tách module `features/chat/text/mention_matcher.dart` (`textMentionsName` khớp theo **ranh giới từ**, hết false-positive `@An`/`@Ana`, email `a@b`, `@allen`≠`@all`); parser chỉ highlight thành viên THẬT + preset, không còn highlight mọi `@từ`.
  - Full-stack (Nhóm B): request `mentionedUserIds` + `mentionsAll`; backend lưu vào `messages.metadata` JSONB (không cần migration mới — tái dùng cột V25), **lọc** (bỏ trùng/sender/id không tồn tại, cắt 100 — `MessageService.applyMentions`). Payload (`MessagePayload.withMentions`) mang `mentionedUserIds`/`mentionsAll` → client quyết định "được nhắc" **authoritative theo userId** thay cho so text (`global_chat_listener`). Push nhắm đúng người ("… đã nhắc đến bạn: …" trong `OutboxService`). Composer được cấp `roomMembers` (fix bug chưa wire), suy userId khi gửi. Test: 4 IT nhóm + test model/matcher/parser FE.
- [x] **Gọi thoại/video 1-1 & nhóm — giai đoạn foreground (feature 017)** — LiveKit SFU self-host (compose dev/prod + nginx `/livekit/`), backend làm chủ vòng đời cuộc gọi (`chat/call/` + `livekit/`, migration `V43__call`), signaling `call.invite`/`call.ring.stop`/`call.status` qua Centrifugo, đổ chuông đa thiết bị, mute/loa/reconnect (grace 30s), video + đổi camera, gọi nhóm ≤8 người + banner tham gia, kick khỏi phòng → văng khỏi cuộc gọi, tin nhắn lịch sử `contentType=call`. FE: `features/call/`. Test: 21 IT backend + 19 test FE. Spec: `specs/017-livekit-call/`.
  - **Giai đoạn 2 — Android (feature 018, đã code xong):** đổ chuông khi app kill/background qua FCM data push (`CallPushHandler` tiêu thụ sự kiện outbox `call.invite`/`call.ring.stop`) + UI cuộc gọi native `flutter_callkit_incoming`; guard chống chuông ma 2 lớp (timestamp + `GET /api/calls/{id}`); dedupe với overlay foreground. Còn lại: smoke test trên máy Android thật (quickstart 018). Việc để sau: hướng dẫn bật lại quyền thông báo/full-screen intent sau cuộc gọi nhỡ vì thiếu quyền (FR-009 vế SHOULD). Spec: `specs/018-call-background-ring/`.
  - **Giai đoạn 2 — iOS (code xong 2026-10-05, chờ smoke máy thật):** push VoIP gửi thẳng tới APNs (`notification/voip/`, token lưu ở `device_tokens.voip_token` V81) → `VoipPushHandler.swift` báo CallKit kể cả khi app đã tắt → sự kiện CallKit (nghe / từ chối / cúp / tắt tiếng) nối vào luồng cuộc gọi sẵn có qua `features/call/native_call_ui_session.dart`. Server phải có `APNS_KEY_BASE64` / `APNS_KEY_ID` / `APNS_TEAM_ID` (xem `handover-macos-ios.md` mục 3.3). Hợp đồng: `specs/018-call-background-ring/contracts/call-push.md` mục 5.
  - **Tương tác trong cuộc gọi (feature 021 — GĐ0+1+2 của call-upgrade-plan) — code+test xong, chờ smoke máy thật:** thuần frontend, không chạm backend/DB, giữ giới hạn 8 người. (0) Hạ tầng kênh sự kiện tức thời qua LiveKit data channel (`services/call_data_channel.dart` — envelope versioned `{v,type,from,ts,payload}`, codec phòng thủ, lossy/reliable) + gỡ log chẩn đoán `[CALLPUSH]`. (1) Reactions emoji bay ~2s + giơ tay (badge ✋ + panel danh sách theo thứ tự). (2) Active speaker (viền sáng tất cả người đang nói) + chế độ xem lưới (mặc định) ⇄ người nói + phân trang (`kTilesPerPage`, chuẩn bị nền tảng; selective subscription để sẵn chỗ cắm, chưa bật). FE: `services/call_data_channel.dart`, `features/call/*`. Test: unit codec + controller (hand ordering/cap/TTL/prune/publish) + widget tile (badge/reaction/viền). Spec: `specs/021-call-in-call-interactions/`.
  - **Bình chọn & Hỏi–Đáp trong cuộc gọi (feature 022 — GĐ3 của call-upgrade-plan) — code+test xong, chờ smoke máy thật:** backend-nhẹ, lưu bền để giữ toàn vẹn kết quả (D2). Domain riêng `chat/call/interaction` (không tái dùng poll-hội-thoại `chat/poll` vì khác vòng đời). Chốt theo Zoom: host = `calls.initiator_id`; poll single **và** multiple choice; **khoá phiếu sau submit**; Q&A **có upvote** (idempotent, rút lại được); tối đa 1 poll mở/lúc; poll tự đóng khi cuộc gọi kết thúc. Realtime qua Outbox → `system:{userId}` mọi participant (khách mời vẫn nhận). BE: 5 bảng `V44__call_poll_qa.sql`, 7 endpoint `/api/calls/{id}/polls|questions`, 5 sự kiện `call.poll.*`/`call.qa.*`. FE: `data/call_interaction_repository.dart` + `features/call/widgets/{poll_create_sheet,poll_sheet,qa_sheet}.dart`. Test: 19 IT backend (Poll + Q&A) + widget test FE. Spec: `specs/022-call-polls-qa/`.
  - **Chia sẻ màn hình trong cuộc gọi (feature 023 — GĐ4 của call-upgrade-plan) — code+test xong, chờ smoke đa thiết bị:** thuần frontend + entitlement macOS, không chạm backend/DB, giữ giới hạn 8 người. Chia sẻ từ **Web + desktop native (Windows/macOS)** qua `TrackSource.screenShareVideo`; **mọi thiết bị kể cả điện thoại đều xem được**, nút chia sẻ ẩn trên iOS/Android (FR-004). Bố cục "trình bày": track chia sẻ lên ô lớn (tái dùng `_SpeakerLayout` của 021), người xem override cục bộ về lưới/người-nói (theo Zoom). Desktop tự dựng UI chọn nguồn qua `desktopCapturer.getSources()` (thumbnail); macOS chưa cấp quyền Ghi màn hình → hướng dẫn thay vì thất bại im lặng. **Một người trình bày tại một thời điểm**: người mới xác nhận thay thế → gửi `screen_share_takeover` (reliable) qua data channel 021 cho người cũ tự dừng. Chỉ hình, không audio hệ thống (đợt này). FE: `services/{call_media_service,screen_source_picker_service,call_data_channel}.dart`, `features/call/{call_screen,call_controller,call_state}.dart` + `widgets/{call_controls,screen_source_picker,participant_tile}.dart`. Test: unit codec takeover + controller (start/stop/takeover/reconcile/auto-switch) + widget (guard nền tảng, picker, render ô share). Spec: `specs/023-call-screen-share/`.
  - **Ngoài phạm vi (GĐ4 đã xong):** ghi âm cuộc gọi, blur nền (GĐ5), Web Push cho cuộc gọi, chia sẻ audio hệ thống, chia sẻ từ mobile.

---

## Quy ước kênh Centrifugo

| Loại | Tên kênh | Ghi chú |
|------|----------|---------|
| DM | `chat:dm:{minUserId}_{maxUserId}` | Sắp xếp ID để đảm bảo duy nhất |
| Room | `chat:room:{roomId}` | UUID v4 |
| Presence user | `chat:presence#{userId}` | Tham khảo, có thể bỏ |
| System | `system:{userId}` | Thông báo riêng tới user |

---

## Tham khảo

- [architecture.md](architecture.md) — Kiến trúc tổng thể
- [setup.md](setup.md) — Hướng dẫn cài đặt và chạy
- [api.md](api.md) — Tài liệu API
- [centrifugo-integration.md](centrifugo-integration.md) — Tích hợp Centrifugo
- [dev-guide.md](dev-guide.md) — Quy ước phát triển
- [data-model.md](data-model.md) — Mô hình dữ liệu
