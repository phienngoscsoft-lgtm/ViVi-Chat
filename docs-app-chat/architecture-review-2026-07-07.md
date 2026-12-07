# Báo cáo đánh giá kiến trúc & bảo mật — app-chat

- **Ngày đánh giá:** 2026-07-07
- **Phạm vi:** `chat-backend` (Spring Boot), `chat_frontend` (Flutter), `centrifugo`, schema/migrations, luồng realtime, bảo mật.
- **Người đánh giá:** Rà soát kiến trúc (backend / frontend / realtime / data-model / security).
- **Mục đích:** Danh sách vấn đề để phân công các bên liên quan xử lý.

## Cách đọc báo cáo

- **Mức độ:** 🔴 CRITICAL (khai thác được ngay, xử lý trong ngày) · 🟠 HIGH · 🟡 MEDIUM · ⚪ LOW.
- **Owner đề xuất:** `DevOps/Sec`, `Backend`, `Frontend`, `DBA`.
- Mỗi vấn đề có mã `SEC-`, `RT-` (realtime), `BE-`, `FE-`, `DB-` để tiện tham chiếu khi giao việc/commit.
- Mọi tham chiếu code ghi kèm `đường-dẫn:dòng` để đối chiếu nhanh.

> Ghi chú: Đây là snapshot tại 2026-07-07. Số dòng có thể lệch nếu code đã thay đổi; đối chiếu lại theo tên hàm khi sửa.

---

## 0. Tóm tắt điều hành

Nền tảng kiến trúc **tốt**: package theo feature, DTO tách entity, outbox pattern cho message, authorization membership chặt ở REST, JWT verify chuẩn, batch query tránh N+1, test backend khá đầy đủ.

Tuy nhiên tồn tại **4 lỗ hổng bảo mật nghiêm trọng cần xử lý ngay**, sự **không nhất quán** giữa đường xử lý chính (đã đúng) và các đường phụ (làm tắt), cùng một số **God-class/God-file** đang tích nợ kỹ thuật.

### Bảng tổng hợp

| Mã | Mức | Owner | Vấn đề |
|----|-----|-------|--------|
| SEC-01 | 🔴 CRITICAL | DevOps/Sec | Private key Firebase bị commit vào repo |
| SEC-02 | 🔴 CRITICAL | DevOps/Sec + Backend | Centrifugo cho client tự subscribe mọi kênh → bypass authz realtime (IDOR) |
| SEC-03 | 🟠 HIGH | Backend | SSRF trong Link Preview (redirect không được validate lại) |
| SEC-04 | 🟠 HIGH | Backend | Bypass rate-limit login/register bằng header `X-Forwarded-For` giả |
| SEC-05 | 🟡 MEDIUM | DevOps/Sec | Secret dev commit làm fallback; không fail-fast khi thiếu env |
| SEC-06 | 🟡 MEDIUM | Backend | Log lộ nội dung tin nhắn (PII) |
| RT-01 | 🟠 HIGH | Backend | Forward (và các message-event) không qua outbox → mất realtime âm thầm; publish trong transaction |
| RT-02 | 🟡 MEDIUM | Backend | Đường publish hỗn hợp (outbox async vs direct sync) → không đảm bảo thứ tự |
| RT-03 | 🟡 MEDIUM | Backend | `OutboxService.processEvent` giữ lock DB + transaction suốt lời gọi mạng (Centrifugo + FCM) |
| RT-04 | 🟡 MEDIUM | Backend/Frontend | Không có idempotency-key; dedupe chỉ ở widget (ephemeral) |
| DB-01 | 🟠 HIGH | DBA/Backend | Unread count quét mọi partition (correlated theo từng hội thoại) |
| DB-02 | 🟠 HIGH | DBA/Backend | Mất toàn vẹn FK tới `messages` sau partition → dọn con thủ công, nguy cơ orphan — ✅ ĐÃ FIX (2026-07-08) |
| DB-03 | 🟡 MEDIUM | DBA/Backend | Thiếu GC cho `outbox_events`, `background_tasks`, `device_tokens` |
| DB-04 | ⚪ LOW | DBA/Backend | `metadata` jsonb nuốt các reference-id → chặn khả năng index/query theo khoá này về sau (rủi ro tiềm ẩn, chưa có query nào dùng) |
| DB-05 | 🟡 MEDIUM | Backend | Hai đường search trùng chức năng; bản `ILIKE` không dùng được GIN index |
| DB-06 | ⚪ LOW | DBA | `device_tokens.last_seen_at` dùng `TIMESTAMP` không timezone; varchar id độ dài lệch chuẩn |
| BE-01 | 🟡 MEDIUM | Backend | God-class `RoomService` (770 dòng, 13 dependency) — ✅ ĐÃ FIX (2026-07-08) |
| BE-02 | 🟡 MEDIUM | Backend | `OutboxService` (common) hard-code nghiệp vụ feature → vi phạm hướng phụ thuộc + Open/Closed — ✅ ĐÃ FIX (2026-07-08) |
| BE-03 | 🟡 MEDIUM | Backend | Business logic trong `UserController` (thiếu `UserAdminService`) — ✅ ĐÃ FIX |
| BE-04 | 🟡 MEDIUM | Backend | Trùng lặp build payload / `getOrCreateDm` giữa Forward và DM/Message service — ✅ ĐÃ FIX (2026-07-08) |
| FE-01 | 🟠 HIGH | Frontend | Phụ thuộc NGƯỢC chiều: `data/`, `services/` import `features/` |
| FE-02 | 🟠 HIGH | Frontend | God-file: `chat_screen.dart` (3596), `chat_repository.dart` (1546), `mobile_storage_panel.dart` (2890) |
| FE-03 | 🟡 MEDIUM | Frontend | Widget gọi API/http trực tiếp thay vì qua repository (admin, avatar) — ✅ ĐÃ FIX |

---

## 1. 🔴 Bảo mật — xử lý NGAY

### SEC-01 · [CRITICAL] Private key Firebase bị commit vào repo — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** DevOps/Sec
- **Bằng chứng:** `chat-backend/src/main/resources/firebase-service-account.json` (và một bản ở root repo) đang được **git track**, chứa `-----BEGIN PRIVATE KEY-----` thật (project `talko-chat-app-37480`). **Không** nằm trong `.gitignore`.
- **Tác động:** Bất kỳ ai truy cập repo/lịch sử git đều khởi tạo được Firebase Admin SDK → gửi push notification tới toàn bộ user, truy cập tài nguyên Firebase theo scope service account.
- **Khai thác:** `git clone` → nạp key → toàn quyền admin messaging.
- **Khắc phục (đã áp dụng):**
  1. **Đã revoke key cũ** trong GCP Console + tạo key mới.
  2. Đã gỡ file khỏi git tracking (commit `697ee71`) và làm sạch **lịch sử git** — quét toàn bộ blob mọi ref không còn chuỗi `BEGIN PRIVATE KEY`.
  3. `FirebaseConfig` đọc credentials qua env `FIREBASE_CREDENTIALS` (`FirebaseConfig.java:22-24`), chỉ fallback classpath cho dev — không nhúng key trong `resources` khi commit.
  4. Đã thêm pattern vào `.gitignore` (`firebase-service-account.json` + `**/firebase-service-account.json`).

### SEC-02 · [CRITICAL] Centrifugo cho client tự subscribe mọi kênh → bypass toàn bộ authz realtime (IDOR) — ✅ ĐÃ FIX (2026-07-07)
- **Owner:** DevOps/Sec + Backend
- **Bằng chứng:** `centrifugo/config.json:32` namespace `chat` đặt `"allow_subscribe_for_client": true`; root cũng bật `allow_publish_for_client: true` (`:18-19`).
- **Tác động:** Backend kiểm tra membership rất kỹ khi cấp subscription-token (`CentrifugoTokenController`), nhưng cấu hình này khiến client chỉ cần connection-token là subscribe được **bất kỳ** kênh `chat:dm:*` / `chat:room:*` mà không cần token của backend → toàn bộ kiểm tra membership ở realtime trở nên vô nghĩa.
- **Khai thác:** User A lấy connection-token hợp lệ của mình, subscribe thẳng `chat:dm:<idB>_<idC>` (DM người khác) và đọc mọi tin realtime.
- **Lưu ý (bổ sung khi fix):** Có **hai** file config. Bản chạy từ source `centrifugo/config.json` (qua `make centrifugo`) dính lỗ hổng đầy đủ. Bản mount vào Docker cho **dev + prod** là `centrifugo-config/config.json` (xem `docker-compose.dev.yml:9`, `docker-compose.prod.yml:84`) — trước đó đã khóa `chat/typing/system` nhưng `without_namespace` vẫn mở `subscribe + publish`.
- **Khắc phục (đã áp dụng):** Đặt `allow_subscribe_for_client: false` cho namespace `chat` và định nghĩa/khóa cả `typing`, `system`; đặt `allow_subscribe_for_client: false` + `allow_publish_for_client: false` cho `without_namespace` ở **cả hai** file. Frontend đã đính subscription-token qua callback `getToken` (`centrifugo_service.dart:550-565`) nên mọi subscribe nay buộc qua token backend ký (`CentrifugoJwtService.generateSubscriptionToken` — có claim `channel`). App chỉ dùng kênh có namespace nên khóa kênh trần không ảnh hưởng chức năng.

### SEC-03 · [HIGH] SSRF trong Link Preview — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** Backend
- **Bằng chứng:** `chat-backend/.../linkpreview/LinkPreviewFetcher.java:52` cấu hình `HttpClient` `followRedirects(Redirect.NORMAL)`; `isSafePublicHost()` (`:169`) chỉ validate URL **ban đầu**, không validate lại sau redirect. URL do người gửi tin kiểm soát (`LinkPreviewService.java:43`). Còn lộ trực tiếp qua `GET /api/debug/link-preview?url=...`.
- **Tác động:** Server tự request tới `169.254.169.254` (metadata) / `localhost` / service nội bộ; nội dung có thể lộ qua OG meta/title.
- **Khai thác:** Gửi tin chứa URL của attacker → server attacker trả `302 Location: http://169.254.169.254/...`.
- **Khắc phục (đã áp dụng):**
  - `HttpClient` chuyển sang `Redirect.NEVER`; redirect được xử lý **thủ công** trong `sendFollowingRedirectsSafely`, chạy lại `isSafePublicHost` cho **từng** hop `Location`, ràng buộc scheme http/https, giới hạn `MAX_REDIRECTS = 3`.
  - `/api/debug/link-preview` gate bằng `@ConditionalOnProperty("app.link-preview.debug-enabled")` — mặc định **false** (không đăng ký bean ở production), chỉ bật ở `application-dev.yml`.
  - Test hồi quy: `LinkPreviewFetcherTest$RedirectSsrfGuard` (redirect → metadata/loopback/scheme-lạ/quá-hop đều bị chặn; redirect tới host công khai vẫn theo).
  - **Residual:** DNS-rebinding (TOCTOU giữa `isSafePublicHost` và lần resolve của `HttpClient`) chưa đóng triệt để — validate **mọi** IP resolve được ở mỗi hop để thu hẹp cửa sổ; pin IP tuyệt đối cần custom resolver JDK 18+ hoặc phá verify TLS HTTPS nên hoãn.

### SEC-04 · [HIGH] Bypass rate-limit login/register bằng `X-Forwarded-For` giả  ✅ ĐÃ XỬ LÝ (2026-07-08)
- **Owner:** Backend
- **Bằng chứng:** `chat-backend/.../ratelimit/RateLimitInterceptor.java:87` lấy khoá rate-limit từ header `X-Forwarded-For` do client tự đặt (fallback `getRemoteAddr()` ở `:91`).
- **Tác động:** Mỗi request đổi XFF là một bucket khác → giới hạn 5 req/60s cho login/register mất tác dụng → brute-force mật khẩu không giới hạn.
- **Khắc phục:** Chỉ tin XFF khi request đến từ trusted proxy đã cấu hình (hoặc `ForwardedHeaderFilter` đúng); mặc định dùng `request.getRemoteAddr()`. Không lấy phần tử đầu XFF do client kiểm soát.

### SEC-05 · [MEDIUM] Secret dev commit làm fallback; không fail-fast — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** DevOps/Sec
- **Bằng chứng:** `application.yml:36-50` có default placeholder cho `APP_JWT_SECRET`, `CENTRIFUGO_HMAC_SECRET`, `CENTRIFUGO_API_KEY`, `admin-password: admin123`. `centrifugo/config.json` ghi thẳng `hmac_secret_key`, `http_api.key`, `admin.password: admin123`.
- **Tác động:** Nếu deploy quên set env → dùng JWT secret công khai giả mạo JWT app (đăng nhập bất kỳ user), HMAC secret tự cấp Centrifugo token, login admin Centrifugo bằng `admin123`.
- **Khắc phục (đã áp dụng):**
  1. **Fail-fast backend:** thêm `config/SecretsGuard.java` (`@Profile("prod")`) — chặn khởi động nếu `APP_JWT_SECRET`, `CENTRIFUGO_HMAC_SECRET`, `CENTRIFUGO_API_KEY`, `APP_ADMIN_PASSWORD`, `APP_AUTH_REGISTRATION_SECRET` còn rỗng hoặc trùng placeholder dev đã commit. Profile `prod` bật qua `SPRING_PROFILES_ACTIVE=prod` trong `docker-compose.prod.yml`. Có `SecretsGuardTest` (9 case).
  2. **Loại secret khỏi config.json committed:** gỡ `hmac_secret_key`/`http_api.key`/`admin.password`/`admin.secret` khỏi cả `centrifugo/config.json` và `centrifugo-config/config.json`. Prod nạp qua `CENTRIFUGO_*` env (`docker-compose.prod.yml:79-82`, không default → thiếu env là fail-closed). Dev nạp giá trị dev-local cố định qua env trong `docker-compose.dev.yml` + `Makefile` (`centrifugo-run`) nên không đọc secret prod trong `.env`.
  3. `.env.example` bổ sung `APP_ADMIN_PASSWORD`, `APP_AUTH_REGISTRATION_SECRET`.
- **Còn lại (chủ ý):** `make backend` chạy profile mặc định vẫn cho phép placeholder để tiện dev; guard chỉ siết ở `prod`.

### SEC-06 · [MEDIUM] Log lộ nội dung tin nhắn (PII)
- **Owner:** Backend
- **Bằng chứng:** `chat-backend/.../notification/PushNotificationService.java:68-73` (nhánh mock) log `INFO` in cả tiêu đề + **nội dung tin nhắn**. Kết hợp `logging.level.com.example.chat: DEBUG` (`application.yml:140`).
- **Khắc phục:** Bỏ `body` khỏi log hoặc hạ TRACE/che bớt; log level production về INFO/WARN.

---

## 2. 🟠 Tính nhất quán & độ tin cậy realtime

> **Bối cảnh:** DM/Room message đi qua **outbox** (atomic, at-least-once, publish sau `AFTER_COMMIT`) — đúng chuẩn. Trước đây forward/reaction/recall/pin/appointment/markAsRead publish **trực tiếp** `centrifugo.publish(...).subscribe()` fire-and-forget → không nhất quán guarantee. **Đã xử lý ở RT-01 (2026-07-08):** toàn bộ các đường này nay đi qua outbox.

### RT-01 · [HIGH] Forward và các message-event không qua outbox — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** Backend
- **Bằng chứng:** `ForwardService.java:292` `centrifugo.publish(channel, payload).subscribe()`, lại nằm **bên trong** `@Transactional` (`:76`). Tương tự `ConversationsService` publish + gọi FCM ngay trong transaction `markAsRead`/`markAllAsRead`/`clearHistory`.
- **Tác động:** (a) Nếu Centrifugo down/timeout → tin forward đã lưu DB nhưng không realtime, phải reload mới thấy (khác hẳn DM/Room được đảm bảo). (b) Publish trong transaction → nếu rollback thì sự kiện đã bắn đi (tin "ma").
- **Khắc phục (đã áp dụng):** Đưa **toàn bộ** message-event của `ForwardService`, `ConversationsService` (markAsRead/markAllAsRead/clearHistory), `ReactionService`, `PinService`, `RecallService`, `AppointmentService` qua `outboxService.saveEvent` như DM/Room → at-least-once + chỉ bắn sau `AFTER_COMMIT` (không còn "tin ma" khi rollback), không giữ I/O mạng trong transaction.
  - **Push đồng bộ đọc:** silent push `read`/`read_all` (đồng bộ trạng thái đã-đọc/reset badge đa thiết bị) chuyển từ trong transaction sang `OutboxService.triggerPushNotifications` (phát sinh từ event `message.read`/`read_all_sync`), không còn gọi FCM trong transaction.
  - **Giữ nguyên hành vi push:** thẻ nhắc hẹn (`contentType=appointment`) được bỏ qua ở nhánh push kiểu message (như `system`) nên tạo lịch vẫn không phát push; nhắc hẹn dùng đường `appointment.reminder` riêng.
  - **Cải thiện phụ (chủ ý):** tin **forward** nay cũng đẩy push cho người nhận (đồng nhất với DM/Room send) — trước đây forward không phát push.
  - **Test:** IT các luồng (Forward/Reaction/Pin/Recall/Conversations) đổi `verify(...).publish(...)` sang `verify(..., timeout(...))` vì realtime nay bất đồng bộ; matcher recall kiểm tra payload dạng Map (JSON trên dây). Thêm 3 unit test `OutboxServiceTest` (read/read_all silent push + appointment skip). Toàn bộ 489 test backend xanh.
- **Đã xử lý tiếp ở RT-02/RT-03:** thứ tự publish per-channel (executor đơn luồng — RT-02) và việc `processEvent` giữ row-lock suốt lời gọi mạng (claim/publish tách transaction — RT-03).

### RT-02 · [MEDIUM] Đường publish hỗn hợp → không đảm bảo thứ tự — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** Backend
- **Bằng chứng (ban đầu):** Message qua outbox chạy `@Async` (`OutboxEventListener.java:25-27`, `AFTER_COMMIT`), `@EnableAsync` không cấu hình executor riêng (`ChatApplication.java:12`) → pool mặc định đa luồng. Reaction/recall/pin publish **đồng bộ tức thì**.
- **Tác động:** Hai message commit sát nhau publish trên 2 thread khác nhau → tới Centrifugo sai thứ tự; recall/reaction có thể tới **trước** message nó tham chiếu.
- **Khắc phục (đã áp dụng):**
  1. **Thống nhất một đường publish (đi kèm RT-01):** reaction/pin/recall/forward/conversations/appointment nay đều qua `outboxService.saveEvent` (đã xoá `centrifugo.publish(...).subscribe()` trực tiếp). Các publish trực tiếp còn lại chỉ là loại ephemeral/không cần thứ tự (typing, link-preview enrichment, avatar broadcast, health).
  2. **Xử lý tuần tự ở server:** thêm `common/outbox/OutboxAsyncConfig.java` — executor **đơn luồng** (`outboxDispatchExecutor`) cho `OutboxEventListener`; mọi event publish theo đúng thứ tự commit (FIFO) thay vì pool `@Async` đa luồng. Đồng thời chỉ 1 `processEvent` chạy cùng lúc nên giảm áp lực connection/row-lock (liên quan RT-03). Hàng đợi đầy → discard (event vẫn PENDING, scheduler xử lý lại theo `created_at ASC`).
  3. **Thống nhất luôn đường phục hồi:** `OutboxEventScheduler` không còn tự chạy `processEvent` trên thread scheduler (sẽ song song với đường dispatch tức thì và đảo thứ tự) — nay đẩy các event PENDING/FAILED vào **đúng** `outboxDispatchExecutor` đơn luồng. Nhờ vậy *mọi* đường dispatch (tức thì lẫn phục hồi) dùng chung một làn FIFO, không bao giờ có hai `processEvent` chạy đồng thời; submit lại là idempotent vì `processEvent` bắt đầu bằng `claim()`.
  4. **Client sort theo `ts`:** đã có sẵn — `chat_screen.dart` sort `_messages`/`_pinEvents` theo `ts` ở mọi lần chèn → backstop hiển thị đúng thứ tự.
  - Test hồi quy: `OutboxOrderingIT` — (a) 50 event cùng channel commit lần lượt → publish đúng thứ tự 0..N-1 qua đường tức thì; (b) event FAILED phục hồi qua scheduler cũng publish đúng thứ tự commit, không đảo.

### RT-03 · [MEDIUM] `processEvent` giữ lock DB suốt lời gọi mạng — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** Backend
- **Bằng chứng (trước fix):** `OutboxService.processEvent` `@Transactional(REQUIRES_NEW)` + `findByIdForUpdateSkipLocked` (giữ row lock) rồi `centrifugoClient.publish(...).block(3s)` **bên trong** transaction, sau đó còn `triggerPushNotifications` (FCM) trước khi commit.
- **Tác động:** Một DB connection + row lock bị giữ suốt I/O mạng (~3s publish + FCM). Dưới tải (đường `@Async` AFTER_COMMIT + scheduler chạy song song) → cạn connection pool.
- **Khắc phục (đã áp dụng):**
  1. **Tách `common/outbox/OutboxEventStore.java`** — gom mọi thao tác DB của outbox vào **transaction ngắn**: `insert` (join tx caller, giữ atomic outbox), `claim`/`markProcessed`/`markFailed` (`REQUIRES_NEW`). `processEvent` **bỏ** `@Transactional`, chỉ điều phối 3 pha: `claim` (đổi trạng thái + nhả connection/row-lock ngay) → `publish` + FCM **ngoài** transaction → `markProcessed`/`markFailed` (transaction ngắn khác).
  2. **Push tách khỏi đường publish realtime:** `triggerPushNotifications` chạy sau `markProcessed`, ngoài transaction; lỗi push không rollback trạng thái đã publish.
  3. **Chống mất tin & publish/push trùng khi worker chết giữa I/O:** thêm trạng thái `PROCESSING`; `claim` bỏ qua event `PROCESSING` còn "tươi" (chống async + scheduler xử lý trùng), scheduler `findProcessableEvents` thu hồi event `PROCESSING` treo quá `PROCESSING_STALE_AFTER = 60s`.
  4. **Test:** `OutboxServiceTest` (8 case: publish OK→markProcessed+push; publish lỗi→markFailed, không push; claim null→no-op; các nhánh routing push). `OutboxOrderingIT` (giữ thứ tự publish — RT-02) và `OutboxEventIT` (happy path + FAILED→scheduler retry→PROCESSED) vẫn xanh.

### RT-04 · [MEDIUM] Thiếu idempotency-key; dedupe chỉ ở widget — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** Backend + Frontend
- **Bằng chứng (trước fix):** Backend persist idempotent theo `clientMessageId` (`MessageService.java:75-83`) — tốt — nhưng publish sang Centrifugo **không kèm idempotency key**; outbox là at-least-once → client có thể nhận trùng. Client dedupe bằng `_seenIds` (`chat_screen.dart:88,907`) là **ephemeral**, `clear()` mỗi lần reload (`:486,547,1009`). Tệ hơn: cache tầng data (`LocalCacheService.addMessage`) chỉ dedupe theo `id` → khi bản realtime (id server thật) tới lúc bản optimistic tạm (id = `clientMessageId`) còn trong cache thì **append trùng** (đua giữa response HTTP và event outbox).
- **Khắc phục (đã áp dụng):** Đưa dedupe xuống tầng data làm nguồn sự thật bền vững, không chỉ `_seenIds` ephemeral ở widget:
  - `LocalCacheService.addMessage` + `replaceTempMessageInCache` nay upsert theo **cả `id` lẫn `clientMessageId`** (helper `_isSameLogicalMessage`/`_upsertMessage`): bản optimistic tạm và bản realtime cùng `clientMessageId` gộp làm một; outbox at-least-once giao lại cùng `id` chỉ cập nhật tại chỗ, giữ nguyên vị trí.
  - Test hồi quy: `local_cache_service_test.dart` nhóm "dedupe tin nhắn khi cache (RT-04)" (trùng id; gộp temp↔real theo clientMessageId; đua realtime-trước-HTTP không nhân đôi; giữ vị trí khi cập nhật).
- **Còn lại (chủ ý):** `_seenIds` ở `chat_screen` giữ nguyên làm lớp chống trùng khi render trong phiên; backend không thêm idempotency-key vào payload publish (không cần — client đã dedupe bền vững theo `id`).

### (đi kèm) GC outbox
- `outbox_events` không có job dọn row `PROCESSED`/`DEAD_LETTER` → xem **DB-03**.

---

## 3. 🟡 Backend — separation of concerns

### BE-01 · [MEDIUM] God-class `RoomService` — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** Backend
- **Bằng chứng (trước fix):** `RoomService.java` 770 dòng, 13 dependency; gánh create + info + list member (resolve nickname/avatar/lastRead) + sendMessage + history + toàn bộ admin actions (add/kick/changeRole/updateRoom/deleteRoom/transferOwnership/leaveRoom).
- **Khắc phục (đã áp dụng):** Tách theo trách nhiệm, giữ hành vi y hệt:
  - `RoomAccessGuard` (component): `loadActiveRoom` + `verifyMembership` + `verifyAdmin` — một nguồn authz duy nhất cho mọi đường vào room (kể cả `CentrifugoTokenController`).
  - `RoomDtoMapper` (component): `toDto` + `buildUserAvatar` — tách serialize khỏi business logic.
  - `RoomService` (còn ~230 dòng): chỉ vòng đời nhóm — `createRoom`/`getRoom`/`updateRoom`/`deleteRoom`.
  - `RoomMembershipService`: `addMembers`/`kickMember`/`changeRole`/`transferOwnership`/`leaveRoom`/`listMembers`.
  - `RoomMessageService`: `sendMessage`/`history`.
  - `RoomController` inject `RoomService` + `RoomMembershipService`; `RoomMessageController` → `RoomMessageService`; `CentrifugoTokenController` → `RoomAccessGuard.verifyMembership`.
- **Phụ (đã sẵn có):** `listMembers` đã batch `userRepo.findAllById` (không còn N+1).
- **Test:** toàn bộ IT room (`RoomControllerIT`, `RoomMessageControllerIT`, `RoomMemberManagementIT`, `MessageNotifyIT`, `CentrifugoTokenControllerIT`) xanh — 523/523 test backend xanh.

### BE-02 · [MEDIUM] `OutboxService` (common) hard-code nghiệp vụ feature — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** Backend
- **Bằng chứng:** `OutboxService.triggerPushNotifications` (`:123-262`) chứa logic DM/Room/@mention/room.joined/appointment.reminder, hard-code chuỗi kênh, phụ thuộc nhiều repository của feature.
- **Tác động:** Hạ tầng chung `common/outbox` biết chi tiết nghiệp vụ chat → vi phạm hướng phụ thuộc; thêm event type mới phải sửa `if/else` khổng lồ (vi phạm Open/Closed).
- **Khắc phục (đã áp dụng):** Đảo chiều phụ thuộc bằng strategy pattern:
  - Định nghĩa interface `common/outbox/PushNotificationHandler` (`supports(eventType)` + `handle(channel, payload)`). `OutboxService` giờ chỉ inject `List<PushNotificationHandler>`, parse `type` rồi dispatch — **bỏ hết** import lên `user`/`chat.conversation`/`chat.message`/`notification`.
  - Mỗi feature tự sở hữu handler của mình: `chat/message/MessagePushHandler` (DM/nhóm/@mention), `chat/room/RoomJoinedPushHandler` (`room.joined`), `chat/appointment/AppointmentReminderPushHandler` (`appointment.reminder`), `chat/conversation/ReadSyncPushHandler` (`message.read` + `read_all_sync`). Chuỗi kênh (`chat:dm:`, `chat:room:`, `system:`) và fallback string được đẩy lên constant có tên.
  - Thêm event type mới = thêm một `@Component` handler mới, không sửa `OutboxService` (đúng Open/Closed).
  - **Test:** `OutboxServiceTest` chỉ còn test điều phối + dispatch (publish OK/lỗi, claim null, handler ném exception không rollback PROCESSED); kịch bản nghiệp vụ chuyển về unit test từng handler (`MessagePushHandlerTest`, `RoomJoinedPushHandlerTest`, `AppointmentReminderPushHandlerTest`, `ReadSyncPushHandlerTest`). 25 test xanh.

### BE-03 · [MEDIUM] Business logic trong `UserController` — ✅ ĐÃ FIX
- **Owner:** Backend
- **Bằng chứng (trước fix):** `UserController` tự orchestration "khoá tài khoản" + check trùng + hash password + lặp check `"admin".equals(callerUsername)`.
- **Khắc phục (đã áp dụng):** `UserAdminService` gói `listAll`/`createUser`/`updateUser`/`deactivateUser` + `requireAdmin` (một chỗ); `UserController` (~100 dòng) chỉ delegate. *(Đã hoàn thành từ trước; checklist trước đó ghi nhầm là chưa làm — kiểm chứng code 2026-07-08 xác nhận đã xong.)*

### BE-04 · [MEDIUM] Trùng lặp giữa Forward và DM/Message service — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** Backend
- **Bằng chứng:** `ForwardService.forwardMessageTo` tự build `MessagePayload` lặp gần y hệt `MessageService.buildPayload`; `getOrCreateDm` bị nhân bản **3 nơi** với constructor member lệch tham số → dễ lệch hành vi.
- **Khắc phục (đã áp dụng):**
  - Gom `getOrCreateDm` về `DmProvisioningService` (`chat/dm`) — nguồn DUY NHẤT find-or-create DM. Cả 3 service inject và gọi `dmProvisioning.getOrCreate(a, b)`. Test: `DmProvisioningServiceTest`.
  - **Reuse `buildPayload` (phần trước đây hoãn):** `forwardMessageTo` nay lưu `newMsg` với ĐẦY ĐỦ field của tin gốc — `content_type = src.getContentType()` + copy attachment (url/mime/size/name/width/height/duration) + giữ sticker/contact/link như cũ — rồi build payload realtime bằng `messageService.buildPayload(newMsg, …)`. `ForwardService` bỏ `StickerService`, inject `MessageService`.
  - **Sửa bug tiềm ẩn:** trước đây forward mọi loại ngoài sticker/contact bị hạ về `content_type="text"` + rớt field attachment → tin forward ảnh/file khi tải lại history thành tin rỗng (chỉ realtime mới thấy). Nay realtime == history reload.
  - **Test:** `ForwardControllerIT$ContentFidelity` (forward ảnh → tin mới giữ content_type "image" + đủ field attachment). Các IT forward khác (text/room/idempotent…) vẫn xanh.

---

## 4. 🟡 Frontend — hướng phụ thuộc & God-file

### FE-01 · [HIGH] Phụ thuộc NGƯỢC chiều: `data/`, `services/` import `features/` — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** Frontend
- **Bằng chứng (trước fix):**
  - `data/chat_repository.dart:19` → `features/chat/state/active_peer_state.dart` (import chết, không dùng)
  - `data/chat_repository.dart:22` → `features/chat/room/room_state.dart` (`roomMembersProvider`)
  - `data/chat_repository.dart:25` → `features/profile/profile_state.dart` (`meProvider`)
  - `services/global_chat_listener.dart:7,11,19-24` → import 8 file trong `features/`
- **Tác động:** Phá vỡ quy tắc `features → data/services → core`; data/service không test/tái dùng độc lập được; tạo vòng phụ thuộc data ⇄ features.
- **Khắc phục (đã áp dụng — hướng surgical, không đổi hành vi):**
  1. **`chat_repository.dart` bỏ cả 3 import ngược:** xoá import chết `active_peer_state`; `ConversationsNotifier.handleNewMessage` nhận thêm tham số `{String? roomSenderName}` do caller (feature) resolve từ cache room members thay vì tự đọc `roomMembersProvider`; prefetch `meProvider` chuyển lên tầng feature.
  2. **`global_chat_listener.dart` chuyển `services/` → `features/chat/`** (là orchestrator realtime xuyên feature, không phải IO wrapper). Tại caller của `handleNewMessage`, resolve `roomSenderName` từ `roomMembersProvider` rồi truyền xuống; prefetch `meProvider` khi init. Cập nhật 2 importer (`app.dart`, `chat_screen.dart`).
  3. **Kết quả:** không còn file nào trong `lib/data`/`lib/services` import `features/`; `flutter analyze` không phát sinh lỗi mới; 221 test frontend xanh.
- **Còn lại:** `ConversationsNotifier`/`BookmarksNotifier` vẫn nằm trong file tầng data (thuộc phạm vi **FE-02** — tách notifier ra `features/chat/state/`), không thuộc FE-01.

### FE-02 · [HIGH] God-file
- **Owner:** Frontend
- **Bằng chứng:**
  - `features/chat/chat_screen.dart` — 3596 dòng, `_ChatScreenState` ~3335 dòng, **52 `setState`**, ~40 field state trộn nhiều mối quan tâm (message list, pin, phân trang, seen-tracking, upload, room, typing…).
  - `data/chat_repository.dart` — 1546 dòng, ~50 method mọi domain, **còn nhét `ConversationsNotifier`/`BookmarksNotifier` vào tầng data**.
  - `features/chat/info/widgets/mobile_storage_panel.dart` — 2890 dòng, 45 `setState`.
  - `features/chat/widgets/message_composer.dart` — 1497 dòng, 30 `setState`.
- **Khắc phục:** Tách repository theo domain (`MessageRepository`, `ConversationRepository`, `RoomRepository`, `MediaRepository`…); đưa notifier ra `features/chat/state/`; chuyển state của `chat_screen` sang Riverpod notifier, widget chỉ `watch` + render; tách panel theo tab.
- **Tiến độ (2026-07-08 — tầng data đã xong):**
  - ✅ **Tách `ConversationsNotifier`/`BookmarksNotifier` ra `features/chat/state/`** (`conversations_notifier.dart`, `bookmarks_notifier.dart`) — không còn notifier UI trong tầng `data/`; hết vi phạm "data không chứa state của feature". Cập nhật import ở 24 call site (đúng chiều `features → data`).
  - ✅ **Tách `ChatRepository` (god-object ~50 method) thành 7 repository theo domain**, mỗi cái có provider riêng: `MessageRepository`, `ConversationRepository`, `MediaRepository`, `RoomRepository`, `BookmarkRepository`, `AppointmentRepository`, `CentrifugoRepository`; `fetchUserProfile` chuyển về `UserRepository`. Helper query dùng chung `encodeQuery` đưa lên tầng HTTP (`api_client.dart`). Xoá hẳn `data/chat_repository.dart`. Migrate toàn bộ ~29 call site (kể cả `chat_screen`, `global_chat_listener`) sang provider domain; `chat_screen._sendChatMessage`/`_retrySend` đọc `message`/`room` repo trực tiếp thay vì nhận `ChatRepository`.
  - ✅ `flutter analyze` = 0 error; `flutter test` = 221/221 pass; test fake `implements ChatRepository` đã chuyển sang fake theo domain repo.
  - ⏳ **Còn lại (chưa làm):** chuyển `_ChatScreenState` (3596 dòng, 52 `setState`) sang Riverpod notifier; tách `mobile_storage_panel.dart` (2890 dòng) theo tab; `message_composer.dart` (1497 dòng).

### FE-03 · [MEDIUM] Widget gọi API/http trực tiếp — ✅ ĐÃ FIX
- **Owner:** Frontend
- **Bằng chứng (trước fix):** `admin_user_management_pane.dart` gọi thẳng `apiClientProvider` + parse model trong widget; `avatar_edit_flow.dart` dùng `package:http` trực tiếp.
- **Khắc phục (đã áp dụng):** `admin_user_management_pane.dart` dùng `adminUserRepositoryProvider` (`data/admin_user_repository.dart`); `avatar_edit_flow.dart` dùng `avatarRepositoryProvider`, không còn `http`/`apiClientProvider` trực tiếp trong widget. *(Đã hoàn thành từ trước; checklist trước đó ghi nhầm là chưa làm — kiểm chứng code 2026-07-08 xác nhận đã xong.)*

### (phụ) Coupling chéo giữa feature
- Nhiều import 2 chiều `chat ⇄ profile`, `chat ⇄ forward`, `chat ⇄ admin`. Nên chuyển widget/dialog dùng chung xuyên feature xuống `core/widgets/`.

---

## 5. 🟡 Data model & migrations

### DB-01 · [HIGH] Unread count quét mọi partition — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** DBA/Backend
- **Bằng chứng:** `ConversationSummaryRepository.java:45-52` (và bản room `:108-115`) subquery đếm unread lồng thêm lookup `messages` chỉ theo id để lấy `created_at` của `last_read_message_id`. `messages` đã partition theo `created_at` → lookup theo-id **không prune được partition**, chạy correlated cho tới 200 hội thoại ở đúng luồng nóng nhất (list hội thoại).
- **Khắc phục (đã áp dụng):**
  - Denormalize cột `last_read_at timestamptz` vào `conversation_members` (`V36__conversation_member_last_read_at.sql`, kèm backfill từ `last_read_message_id` hiện có). Hai query summary đổi điều kiện unread sang `me.last_read_at is null or m.created_at > me.last_read_at` → predicate trên khóa phân vùng, prune partition + dùng index `(conversation_id, created_at DESC)`. Bỏ hẳn subquery lookup-by-id.
  - **Write-path đồng bộ:** mọi đường đặt `last_read_message_id` nay ghi kèm `last_read_at`: `ConversationsService.markAsRead` (đồng thời bỏ luôn lookup `messages` theo id để so sánh mốc đọc), `ConversationMemberRepository.markAllAsRead` (native update set cả hai cột qua `cross join lateral`), `DmService`/`RoomService` (mark-read khi load history head).
  - **Test:** thêm regression IT `markAsRead_middleMessage_unreadCountsRemaining` (đọc tin ở giữa → unread đếm đúng phần còn lại). Toàn bộ IT unread/markAsRead/markAllAsRead + DM/Room xanh.

### DB-02 · [HIGH] Mất toàn vẹn FK tới `messages` sau partition — ✅ ĐÃ FIX (2026-07-08)
- **Owner:** DBA/Backend
- **Bằng chứng (trước fix):** `V27__partition_messages.sql:4-9` DROP các FK từ `message_reactions/message_pins/message_pin_events/message_bookmarks/user_message_hidden` và `messages.reply_to_message_id`, **không tái tạo** → `MessageGcJob` phải xoá thủ công 6 loại con để tránh orphan.
- **Khắc phục (đã áp dụng):**
  - **Dọn con về một điểm duy nhất:** `MessagePurgeService.purge()` xoá reactions/bookmarks/hidden/pins/pin_events + null-hoá reply (mỗi message một transaction riêng); `MessageGcJob` gọi qua service này. Mọi đường xoá message đi chung một chỗ đã dọn đủ con.
  - **Chiến lược xoá user — chốt SOFT-DELETE:** repo KHÔNG có luồng hard-delete user; `deactivateUser` chỉ vô hiệu hoá (đổi password ngẫu nhiên + prefix displayName + xoá refresh token), giữ nguyên hàng `users`. FK `messages.sender_id` giữ `NO ACTION` là **cố ý** — chặn xoá cứng user còn tin nhắn, bảo toàn lịch sử. `V39__db02_document_sender_fk_soft_delete.sql` thêm `COMMENT ON CONSTRAINT` ghi rõ intent (tránh người sau tự ý đổi CASCADE/SET NULL). Không chuyển SET NULL vì chưa có nhu cầu hard-delete (tránh over-engineer + đổi hành vi read-path lớn).
  - **Test:** `AdminUserManagementIT` — deactivate user giữ nguyên tin nhắn; hard-delete user còn tin nhắn bị FK chặn (`DataIntegrityViolationException`).

### DB-03 · [MEDIUM] Thiếu GC cho bảng tăng trưởng vô hạn
- **Owner:** DBA/Backend
- **Bằng chứng:** `outbox_events` (`OutboxEventScheduler` không xoá `PROCESSED`/`DEAD_LETTER`), `background_tasks` (V26, chỉ có findPending), `device_tokens` (V29, không dọn token stale). `refresh_tokens` thì đã có `RefreshTokenGcJob` + index (V28) — dùng làm mẫu.
- **Khắc phục:** Job GC xoá event/task terminal cũ hơn N ngày + alert cho `DEAD_LETTER`; GC device_token theo `last_seen_at`.

### DB-04 · [LOW] `metadata` jsonb nuốt các reference-id
- **Owner:** DBA/Backend
- **Bằng chứng:** `V25__messages_metadata_jsonb.sql:8-50` gộp 17 field vào `metadata jsonb`, gồm cả khoá tham chiếu: `appointment_id` (trước là cột), `sticker_id`, `contact_user_id`, `mentioned_user_ids` (`MessageEntity.java:180`). Toàn bảng chỉ có 1 index trên jsonb là `metadata->>'attachment_name'` (`V27:96`); không có index cho các khoá còn lại.
- **Tác động:** Rủi ro **tiềm ẩn**, chưa gây lỗi runtime. Hiện code **không có** query nào lọc across-table theo các khoá này: `mentioned_user_ids` chỉ được đọc lại theo primary key khi serialize DTO (`MessageService.java:245`), quan hệ appointment đã tra ngược qua bảng `appointments` + `AppointmentAssigneeEntity`. Nếu sau này cần tính năng "tin nhắc tôi" / lọc theo sticker·contact thì sẽ vướng: không index được → seq scan, và không có FK.
- **Khắc phục:** Chưa cần làm ngay (tránh over-engineer khi chưa có nhu cầu thứ hai). Khi phát sinh nhu cầu query theo một khoá cụ thể → tách field đó thành cột riêng, hoặc tạo GIN index cho path tương ứng. Snapshot hiển thị thì giữ trong jsonb là hợp lý.

### DB-05 · [MEDIUM] Hai đường search trùng chức năng; bản `ILIKE` không dùng GIN index
- **Owner:** Backend
- **Bằng chứng:** Index trigram là biểu thức `lower(text) gin_trgm_ops` (`V27:103`). `search/MessageSearchRepository.java:54` dùng `lower(m.text) like` (khớp index ✅) nhưng `chat/conversation/search/MessageSearchService.java:115` dùng `m.text ILIKE` (**không khớp** expression index → seq scan).
- **Khắc phục:** Hợp nhất hai đường search; đổi bản `ILIKE` sang `lower(text) LIKE`.

### DB-06 · [LOW] Kiểu dữ liệu lệch chuẩn & keyset index
- **Owner:** DBA
- **Bằng chứng:**
  - `device_tokens.last_seen_at` = `TIMESTAMP` không timezone (`V29:5`) — mọi bảng khác dùng `timestamptz`.
  - varchar id lệch: `appointments.*` = `VARCHAR(64)` (V21), `device_tokens.user_id` = `VARCHAR(128)` (V29) vs `users.id`/`conversations.id` = `varchar(40)`.
  - Keyset pagination `ORDER BY created_at DESC, id DESC` (`MessageRepositoryImpl.java:197`) nhưng index chỉ `(conversation_id, created_at DESC)` (`V27:98`) — thiếu `id` để tie-break.
- **Khắc phục:** Chuẩn hoá `timestamptz` + độ dài id = 40; index `(conversation_id, created_at DESC, id DESC)`.
- **Phụ:** Các `CREATE INDEX` GIN (`V23:5-11`) — và index partial btree `idx_messages_active` (`V34:5`) — không `CONCURRENTLY` → khóa bảng khi build trên dữ liệu lớn. Cân nhắc tách migration `executeInTransaction=false` + `CONCURRENTLY` cho index nặng ở tương lai.

---

## 6. ✅ Điểm mạnh hiện có (giữ nguyên, không sửa)

- **Authorization/IDOR ở REST đã chặt:** react/pin/bookmark/recall/forward/hide/search/room-member đều verify membership (hoặc `sender == caller`) ở service; caller id luôn lấy từ JWT attribute, **không** tin `senderId`/`userId` từ body.
- **JWT** (`AppJwtService`/`CentrifugoJwtService`) verify chữ ký + expiry đúng (JJWT 0.12.x), không alg-confusion.
- **Upload attachment:** detect mime bằng magic-byte (Tika), allowlist + giới hạn size, `sanitizeName` chặn path traversal, bắt buộc URL bắt đầu bằng `publicBaseUrl`.
- **SQL injection:** repository/search dùng named parameter; không nối chuỗi input.
- **Outbox nền tảng đúng:** persist + saveEvent atomic cùng transaction, publish sau `AFTER_COMMIT`, `FOR UPDATE SKIP LOCKED` chống double-process, circuit breaker + retry backoff ở `CentrifugoClient`, dedupe optimistic phía gửi.
- **Đọc timeline batch tốt** (reactions/parents/bookmarks bằng query `IN`) — không N+1 nghiêm trọng.
- **Test backend khá đầy đủ:** 49 file IT/unit trên 198 file nguồn.

---

## 7. Thứ tự đề xuất xử lý

| Giai đoạn | Hạng mục |
|-----------|----------|
| **Ngay hôm nay** | SEC-01 (revoke + xoá key), SEC-02 (tắt `allow_subscribe_for_client`) |
| **Tuần này** | SEC-03 (SSRF), SEC-04 (XFF), SEC-05 (secret fail-fast), SEC-06 (log PII) |
| **Sprint tới** | RT-01/02/03/04 (thống nhất outbox + publish ngoài transaction + dedupe), DB-01 (last_read_at), DB-03 (GC) |
| **Refactor dần** | FE-01/02 (hướng phụ thuộc + tách file), BE-01/02/03 (tách service), DB-02/05 |
| **Hoãn (khi có nhu cầu)** | DB-04 (tách reference-id / GIN index — chưa có query nào dùng) |

---

## 8. Checklist theo dõi

### Bảo mật (chặn ngay)
- [x] SEC-01 — Đã revoke Firebase key + gỡ khỏi repo & làm sạch lịch sử git + nạp qua env `FIREBASE_CREDENTIALS` + `.gitignore`
- [x] SEC-02 — `allow_subscribe_for_client: false` cho `chat`/`typing`/`system`; khóa `subscribe`+`publish` cho `without_namespace` (cả `centrifugo/config.json` và `centrifugo-config/config.json`)
- [x] SEC-03 — Xử lý redirect thủ công + validate host mỗi hop + giới hạn hop; gate `/api/debug/link-preview` (default off prod). Residual: DNS-rebinding pin IP hoãn
- [x] SEC-04 — Bỏ đọc `X-Forwarded-For` thủ công trong `RateLimitInterceptor`; bật Tomcat `RemoteIpValve` (`server.forward-headers-strategy=NATIVE` + `internal-proxies`) để chỉ tin XFF từ proxy nội bộ, rate-limit theo `getRemoteAddr`. Có IT chứng minh XFF giả không bypass được
- [x] SEC-05 — Fail-fast khi thiếu secret env (`SecretsGuard` @Profile prod + `SPRING_PROFILES_ACTIVE=prod`); gỡ secret khỏi `centrifugo/config.json` + `centrifugo-config/config.json` (nạp qua `CENTRIFUGO_*` env)
- [x] SEC-06 — Bỏ title/body/data khỏi log INFO nhánh mock (chỉ còn userId + số thiết bị + badge; nội dung hạ về TRACE); `com.example.chat` mặc định INFO qua `${APP_LOG_LEVEL:INFO}`, dev profile vẫn DEBUG riêng

### Realtime
- [x] RT-01 — Forward + toàn bộ message-event (Forward/Conversations/Reaction/Pin/Recall/Appointment) đi qua outbox; không publish/FCM trong transaction; silent read-push chuyển vào outbox; 489 test xanh
- [x] RT-02 — Thống nhất publish qua outbox + executor đơn luồng (`OutboxAsyncConfig`) publish tuần tự theo thứ tự commit; scheduler phục hồi cũng đẩy qua chính executor đơn luồng đó (đóng khe reorder giữa đường tức thì và scheduler); client đã sort theo `ts`. Test `OutboxOrderingIT` (đường tức thì + đường phục hồi)
- [x] RT-03 — Tách `OutboxEventStore` (transaction ngắn); `processEvent` claim→publish/FCM ngoài transaction→markProcessed/markFailed; trạng thái `PROCESSING` + thu hồi event treo (>60s) ở scheduler
- [x] RT-04 — Dedupe ở tầng data (`LocalCacheService`) theo `id` + `clientMessageId`; upsert chống trùng temp↔real và outbox at-least-once; có test hồi quy

### Data
- [x] DB-01 — Denormalize `last_read_at` vào `conversation_members` (V36 + backfill); bỏ subquery lookup-by-id ở 2 query summary; đồng bộ write-path (markAsRead/markAllAsRead/DM/Room history); regression IT xanh
- [x] DB-02 — Dọn con đưa về một điểm duy nhất: `MessagePurgeService.purge()` (xoá reactions/bookmarks/hidden/pins/pin_events + null-hoá reply, mỗi message một transaction riêng); `MessageGcJob` gọi qua service này. **Chốt chiến lược soft-delete (2026-07-08):** user chỉ vô hiệu hoá (`deactivateUser`), KHÔNG hard-delete → FK `messages.sender_id` giữ `NO ACTION` là cố ý (chặn xoá cứng user còn tin nhắn, bảo toàn lịch sử); `V39` `COMMENT ON CONSTRAINT` tài liệu hoá intent. Test: deactivate giữ nguyên tin nhắn + hard-delete user còn tin bị FK chặn (`AdminUserManagementIT`)
- [x] DB-03 — GC outbox_events / background_tasks / device_tokens: 3 job `@Scheduled` xoá row PROCESSED cũ hơn grace-period (outbox/task 7 ngày, device_token nguội 90 ngày theo `last_seen_at`); DEAD_LETTER giữ lại + cảnh báo WARN; index `last_seen_at` (V37); config `app.{outbox,background-tasks,device-tokens}.gc.*`
- [ ] DB-04 — (Hoãn — LOW) Tách reference-id khỏi jsonb hoặc thêm GIN index; chỉ làm khi phát sinh nhu cầu query theo khoá
- [x] DB-05 — `MessageSearchService` đổi `ILIKE` → `lower(col) LIKE` (cả nhánh TEXT `lower(m.text)` và FILE `lower(m.metadata->>'attachment_name')`) + hạ chữ thường pattern, để khớp expression index `idx_messages_text_trgm` / `idx_messages_attachment_name_trgm`. Không hợp nhất hai đường (global-DM vs in-conversation là hai tính năng khác scope). `MessageSearchControllerIT` xanh
- [x] DB-06 — `V38`: `device_tokens.last_seen_at` → `timestamptz` (diễn giải giá trị cũ `AT TIME ZONE 'UTC'` khớp `hibernate.jdbc.time_zone=UTC`); chuẩn hoá id về `VARCHAR(40)` cho `appointments.*` + `device_tokens.user_id` (đồng bộ `@Column(length=40)` ở entity); index keyset `idx_messages_active` thêm tie-break `(conversation_id, created_at DESC, id DESC) WHERE deleted_at IS NULL` (khớp đúng `jdbcFindHistoryBefore`). Ghi chú: `CONCURRENTLY` cho GIN (`V23`) hoãn theo phần "Phụ"

### Kiến trúc code
- [x] BE-01 — Tách God-class `RoomService` (770 dòng) → `RoomService` (vòng đời: create/info/update/delete) + `RoomMembershipService` (add/kick/changeRole/transfer/leave/listMembers) + `RoomMessageService` (send/history), dùng chung helper `RoomAccessGuard` (loadActiveRoom/verifyMembership/verifyAdmin) & `RoomDtoMapper` (toDto/buildUserAvatar). Cập nhật `RoomController`/`RoomMessageController`/`CentrifugoTokenController`; N+1 `listMembers` đã dùng `findAllById`. Toàn bộ IT room xanh (2026-07-08)
- [x] BE-02 — OutboxService dùng handler theo eventType ✅ (2026-07-08)
- [x] BE-03 — `UserAdminService` (create/update/deactivate + `requireAdmin`) đã tồn tại; `UserController` chỉ delegate. (Đã fix trước đó — cập nhật lại checklist cho khớp code thực tế)
- [x] BE-04 — Gom `getOrCreateDm` (3 nơi → `DmProvisioningService`) ✅; forward nay reuse `MessageService.buildPayload` + lưu tin forward với ĐỦ field gốc (content_type + attachment/sticker/contact/link) → realtime == history reload. Sửa bug tiềm ẩn: trước đây forward ảnh/file lưu `content_type="text"` + rớt attachment nên reload mất nội dung. Test hồi quy `ForwardControllerIT$ContentFidelity` (2026-07-08)
- [x] FE-01 — Cắt phụ thuộc ngược data/services → features: bỏ 3 import ngược ở `chat_repository.dart` (tham số `roomSenderName`, prefetch `meProvider` lên feature); chuyển `global_chat_listener` sang `features/chat/`. Không còn `data`/`services` import `features`; 221 test xanh
- [~] FE-02 — ✅ tách chat_repository theo domain + đưa notifier ra state/ (2026-07-08); ⏳ còn chat_screen → Riverpod + mobile_storage_panel theo tab
- [x] FE-03 — admin dùng `adminUserRepositoryProvider`, avatar dùng `avatarRepositoryProvider`; không còn `http`/`apiClientProvider` trực tiếp trong widget. (Đã fix trước đó — cập nhật lại checklist cho khớp code thực tế)
