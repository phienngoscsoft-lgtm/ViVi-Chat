# Rà soát sức khoẻ hệ thống — app-chat

- **Ngày rà soát:** 2026-07-31
- **Phạm vi:** kiểm chứng lại [architecture-review-2026-07-07.md](architecture-review-2026-07-07.md) + rà các feature thêm mới từ 2026-07-09 (017→028)
- **Phương pháp:** đọc code + chạy thật `mvn test` / `flutter test` + đối chiếu config. **Phần hiệu năng là phân tích tĩnh, chưa đo thực nghiệm** (xem PERF-01).
- **Mã vấn đề mới:** `PERF-`, `OBS-`, `CI-`, `REG-` (hồi quy so với báo cáo cũ)

---

## 0. Tóm tắt điều hành

**Tin tốt — nền tảng giữ vững.** Toàn bộ 6 lỗ hổng bảo mật (SEC-01→06) và 4 vấn đề realtime
(RT-01→04) của báo cáo 07-07 vẫn đang đóng, không hồi quy. Các feature thêm mới trong 3 tuần
qua (call poll/Q&A, note, tag, pin, recall) đều tuân thủ đúng khuôn mẫu authz đã thiết lập —
mọi service đều gọi guard membership/host trước khi đọc-ghi.

**Tin xấu — có một điểm nghẽn kiến trúc chưa được phát hiện trước đây (PERF-01):** đường
dispatch realtime là **một luồng duy nhất**, và push notification chạy **đồng bộ bên trong**
luồng đó, lặp tuần tự qua từng thành viên nhóm. Một tin nhắn gửi vào nhóm đông người có thể
chiếm giữ luồng này hàng chục giây, **chặn realtime của toàn bộ hệ thống** trong thời gian đó.
Đây là hệ quả ngoài ý muốn của chính hai bản vá RT-02 và RT-03.

Ngoài ra hệ thống **không có khả năng quan sát** (không metrics, không actuator) nên nếu
PERF-01 xảy ra ở production thì hiện tại **không có cách nào phát hiện** ngoài việc người dùng
phàn nàn.

### Bảng tổng hợp

| Mã | Mức | Owner | Vấn đề |
|----|-----|-------|--------|
| PERF-01 | 🔴 CRITICAL | Backend | Push đồng bộ trong luồng dispatch đơn luồng → một tin nhắn nhóm chặn realtime toàn hệ thống |
| PERF-02 | 🟠 HIGH | Backend/DBA | N+1 badge: mỗi người nhận tốn 2 query summary (200 dòng) → nhóm 200 người = ~600 query cho 1 tin nhắn |
| OBS-01 | 🟠 HIGH | DevOps/Backend | Không có Actuator/Micrometer/metrics — mù hoàn toàn khi chạy production |
| CI-01 | 🟠 HIGH | DevOps | CI không chạy test; chỉ có workflow build Windows |
| PERF-03 | 🟡 MEDIUM | DBA | 0/35 migration tạo index dùng `CONCURRENTLY` → khoá bảng khi deploy trên `messages` 2M+ dòng |
| REG-01 | 🟡 MEDIUM | Frontend | Hồi quy FE-01: 5 file `data/`+`services/` import ngược lên `features/call/` |
| REG-02 | 🟡 MEDIUM | Frontend | Hồi quy FE-03: `text_viewer.dart` gọi `package:http` trực tiếp trong widget |
| REG-03 | 🟡 MEDIUM | Frontend | FE-02 xấu đi: `chat_screen.dart` 3596 → **4689 dòng**, setState 52 → 64 |
| TEST-01 | 🟡 MEDIUM | Frontend | 4 test đỏ thường trực (sticker `renderSize`: cap 120 vs code 160) |
| TEST-02 | ⚪ LOW | Backend | `BackgroundTaskIT` flaky khi chạy full suite (Awaitility 5s, pass khi chạy riêng) |
| PERF-04 | 🟠 HIGH | Backend | Đếm unread không có ngưỡng — **đo được 396 ms** với 1M tin chưa đọc, chỉ để hiển thị "99+" |
| PERF-05 | 🟠 HIGH | DBA/Backend | Tab Ảnh/File/Ghi âm không có index `content_type` — **đo được 235 ms** quét toàn bộ 1M tin, trả 0 kết quả |
| PERF-06 | 🟡 MEDIUM | DBA | Planning Time 1,9–32 ms (có lúc gấp nhiều lần execution) do 312 đối tượng partition |
| PERF-07 | 🟡 MEDIUM | DBA | 12 index/partition, có index gần trùng → chi phí thường trực trên đường ghi |
| FE-04 | 🟡 MEDIUM | Frontend | `_messages` không giới hạn trong RAM + vòng lặp tuyến tính trong luồng UI |

> **Mục 8 là phần đo thực nghiệm trên hội thoại 1 TRIỆU tin** — kết luận quan trọng: đường đọc
> lịch sử **hoàn toàn ổn** (0,69 ms, không suy giảm); vấn đề nằm ở các đường phụ.

### Trạng thái test (chạy thật hôm nay)

| | Kết quả |
|---|---|
| Backend `mvn test` | **751 test — 750 pass, 1 lỗi** (`BackgroundTaskIT`, flaky) |
| Frontend `flutter test` | **674 test — 670 pass, 4 fail** (sticker renderSize) |

---

## 1. 🔴 PERF-01 · Push đồng bộ trong luồng dispatch đơn luồng

- **Owner:** Backend
- **Mức:** CRITICAL (không phải lỗ hổng bảo mật, mà là điểm sập khi tải tăng)

### Bằng chứng — chuỗi gọi đầy đủ

1. [`OutboxEventListener.java:28`](../chat-backend/src/main/java/com/example/chat/common/outbox/OutboxEventListener.java#L28)
   — `@Async(outboxDispatchExecutor)` + `AFTER_COMMIT`.
2. [`OutboxAsyncConfig.java:44-53`](../chat-backend/src/main/java/com/example/chat/common/outbox/OutboxAsyncConfig.java#L44-L53)
   — `corePoolSize = maxPoolSize = 1` (**một luồng**), `queueCapacity = 1000`,
   `RejectedExecutionHandler = DiscardPolicy`.
3. [`OutboxService.java:100`](../chat-backend/src/main/java/com/example/chat/common/outbox/OutboxService.java#L100)
   — `triggerPushNotifications(...)` gọi **đồng bộ, cùng luồng**, ngay sau `markProcessed`.
4. [`MessagePushHandler.java:104-120`](../chat-backend/src/main/java/com/example/chat/chat/message/MessagePushHandler.java#L104-L120)
   — `for (var member : memberRepo.findByConversationId(roomId))` → gọi
   `sendPushNotification` **tuần tự cho từng thành viên**, không batch, không song song.
5. [`PushNotificationService.java:122`](../chat-backend/src/main/java/com/example/chat/notification/PushNotificationService.java#L122)
   — `sendEachForMulticastAsync(message).get()` → **block** chờ Firebase trả lời.

Log test xác nhận chuỗi này chạy trên luồng `outbox-dispatch-1`.

### Tác động

Với một tin nhắn gửi vào nhóm **N** thành viên, luồng dispatch **duy nhất** phải chạy tuần tự:

```
1 query (danh sách member)
+ N × [ 1 query device_tokens
      + 2 query summary (mỗi query fetch tới 200 dòng — xem PERF-02)
      + 1 round-trip HTTP chờ Firebase ]
```

Nhóm 200 người, giả định Firebase phản hồi 100ms: **~600 query + 199 lời gọi mạng tuần tự
≈ 20 giây**. Trong suốt 20 giây đó, **mọi** event realtime của **mọi** người dùng khác trong
hệ thống (DM, nhóm khác, reaction, pin, recall) phải xếp hàng phía sau — head-of-line blocking
toàn cục.

Tệ hơn: khi hàng đợi chạm 1000, `DiscardPolicy` **âm thầm bỏ** event. Event vẫn ở trạng thái
`PENDING` nên không mất dữ liệu, nhưng phải chờ `OutboxEventScheduler` quét lại — độ trễ
realtime nhảy từ mili-giây lên **hàng phút**, không có cảnh báo nào.

### Vì sao trước đây không phát hiện

Đây là tương tác giữa hai bản vá đúng đắn khi xét riêng lẻ:
- **RT-02** ép đơn luồng để **đảm bảo thứ tự** publish — đúng mục tiêu của nó.
- **RT-03** chuyển push ra **ngoài transaction** — cũng đúng, nhưng để lại push **trong cùng
  luồng dispatch**.

Không bản vá nào sai; sự kết hợp mới tạo ra điểm nghẽn. Báo cáo hiệu năng 07-10 cũng không
bắt được vì nó **chỉ đo đường đọc lịch sử**, không đo đường ghi/fan-out.

### Khắc phục đề xuất

1. **Tách push khỏi luồng dispatch** — đây là thay đổi nhỏ nhất, hiệu quả nhất. Cho
   `triggerPushNotifications` chạy trên executor riêng (đa luồng). Thứ tự publish realtime
   (mục tiêu của RT-02) chỉ ràng buộc đường Centrifugo, **không** ràng buộc push — đẩy push
   sang pool khác không phá vỡ RT-02.
2. **Batch push theo nhóm** — gom token của toàn bộ thành viên rồi gọi multicast một lần thay
   vì lặp N lần (Firebase multicast hỗ trợ tới 500 token/lần).
3. **Không dùng `DiscardPolicy` im lặng** — tối thiểu phải `log.warn` + đếm metric khi hàng
   đợi đầy (gắn với OBS-01).

> **Lưu ý về mức độ tin cậy:** phần này là **phân tích tĩnh trên code**, chưa chạy benchmark.
> Trước khi sửa nên dựng một test tải nhỏ (nhóm 200 thành viên, gửi liên tục) để đo con số
> thật và có mốc so sánh sau khi sửa.

---

## 2. 🟠 PERF-02 · N+1 badge query cho mỗi người nhận push

- **Owner:** Backend/DBA
- **Bằng chứng:** [`PushNotificationService.java:57-58`](../chat-backend/src/main/java/com/example/chat/notification/PushNotificationService.java#L57-L58)
  — với **mỗi** người nhận, gọi `conversationSummaryRepository.listForUser(recipientId)` +
  `listRoomsForUser(recipientId)` chỉ để **cộng tổng unread làm số badge**.
- Hai query này là loại nặng nhất trong hệ thống: mỗi query `fetch first 200 rows only` kèm
  subquery lateral lấy tin nhắn cuối
  ([`ConversationSummaryRepository.java:24-86`](../chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationSummaryRepository.java#L24-L86))
  — chính là query mà **DB-01 đã phải tối ưu** vì nằm trên luồng nóng.
- **Tác động:** lấy về tối đa 400 dòng dữ liệu đầy đủ (kèm text tin nhắn cuối, avatar…) chỉ để
  dùng **một số nguyên**. Nhóm 200 người → ~400 query nặng cho **một** tin nhắn.
- **Khắc phục:** thêm query chuyên dụng `sum(unread_count)` trả về đúng một số — hoặc
  denormalize tổng unread vào bảng user và cập nhật tăng/giảm. Không cần fetch cả danh sách
  hội thoại để đếm.

---

## 3. 🟠 OBS-01 · Không có khả năng quan sát

- **Owner:** DevOps/Backend
- **Bằng chứng:** `chat-backend/pom.xml` **không có** `spring-boot-starter-actuator`,
  `micrometer`, `prometheus`, hay bất kỳ thư viện tracing nào. `HealthController` chỉ có
  `/ping`, `/token`, `/publish` — dùng để debug thủ công, không phải health check chuẩn.
- **Tác động:** không trả lời được các câu hỏi cơ bản khi chạy thật:
  - tỉ lệ 5xx theo endpoint, p95/p99 latency thực tế;
  - độ sâu hàng đợi `outboxDispatchExecutor` (**chính là chỉ số cảnh báo sớm cho PERF-01**);
  - số event `PENDING`/`FAILED`/`DEAD_LETTER` tồn đọng;
  - tình trạng HikariCP pool, số kết nối Centrifugo.
- **Khắc phục:** thêm Actuator + Micrometer, expose `/actuator/health` + `/actuator/prometheus`
  (chặn ngoài internet), và dựng dashboard tối thiểu 5 chỉ số: error rate, p95, outbox queue
  depth, outbox lag, pool usage.
- **Ghi chú:** `docker-compose.prod.yml` đã có `healthcheck` cho hạ tầng (postgres, redis) —
  nhưng **không có** cho chính backend, vì chưa có endpoint health chuẩn.

---

## 4. 🟠 CI-01 · CI không chạy test

- **Owner:** DevOps
- **Bằng chứng:** `.github/workflows/` chỉ có **một** file `build-windows.yml` (đóng gói
  installer). Không có workflow nào chạy `mvn verify` hay `flutter test`.
- **Tác động:** 751 test backend + 674 test frontend — một tài sản lớn — nhưng **không có gì
  bắt buộc chúng phải xanh** trước khi merge. Bằng chứng là hiện đã có 4 test frontend đỏ tồn
  tại nhiều ngày (TEST-01) mà không bị chặn lại.
- **Khắc phục:** thêm workflow chạy trên mỗi PR: `mvn verify` (cần Docker cho Testcontainers,
  runner `ubuntu-latest` có sẵn) + `flutter test` + `flutter analyze`.

---

## 5. 🟡 Các vấn đề mức trung bình

### PERF-03 · Migration tạo index không dùng `CONCURRENTLY`
- 35/47 migration có `CREATE INDEX`, **0** dùng `CONCURRENTLY`.
- Trên `messages` đã có 2M+ dòng, một migration index mới sẽ **khoá bảng** suốt quá trình
  build → downtime khi deploy. Báo cáo 07-07 đã nêu ở phần "Phụ" của DB-06 nhưng chưa xử lý.
- **Khắc phục:** với index trên bảng lớn, tách migration riêng đặt
  `executeInTransaction=false` + `CREATE INDEX CONCURRENTLY`.

### REG-01 · Hồi quy hướng phụ thuộc (FE-01)
5 file tầng dưới import ngược lên `features/`:
```
data/models/call_interaction.dart:7
services/screen_source_picker_service.dart:5
services/call_media_service.dart:8
services/call_data_channel.dart:4
services/centrifugo_service.dart:15
```
Tất cả đều import `features/call/call_interaction_constants.dart` (82 dòng hằng số).
- **Khắc phục:** chuyển file hằng số này xuống `core/` — nó là contract dùng chung giữa
  service và feature, không thuộc riêng feature nào. Sửa 5 dòng import.

### REG-02 · Hồi quy widget gọi HTTP trực tiếp (FE-03)
[`features/chat/widgets/text_viewer.dart:5,152`](../chat_frontend/lib/features/chat/widgets/text_viewer.dart#L152)
— `import 'package:http/http.dart'` + `http.get(...)` thẳng trong widget, bỏ qua repository
(mất auth interceptor, mất xử lý lỗi thống nhất).

### REG-03 · God-file xấu đi (FE-02)
| File | 07-07 | Hôm nay |
|---|---|---|
| `chat_screen.dart` | 3596 dòng / 52 setState | **4689 dòng / 64 setState** |
| `mobile_storage_panel.dart` | 2890 dòng | 1607 dòng ✅ (đã cải thiện) |
| `message_composer.dart` | 1497 dòng | 1392 dòng |

`chat_screen.dart` phình thêm **30%**. Tầng data đã tách tốt (7 repository theo domain), nhưng
phần `_ChatScreenState` chuyển sang Riverpod vẫn chưa làm và đang tích nợ nhanh hơn tốc độ trả.

Backend ngược lại **rất gọn**: file dài nhất là `CallLifecycleService.java` 737 dòng, phần lớn
service dưới 400 dòng.

### TEST-01 · 4 test frontend đỏ thường trực
Nhóm test sticker `renderSize` kỳ vọng cap 120 trong khi code cap 160. Test đỏ tồn đọng làm
mất tác dụng cảnh báo của cả bộ test — cần hoặc sửa code, hoặc sửa kỳ vọng test, không để lửng.

### TEST-02 · `BackgroundTaskIT` flaky
`runnerThrowsException_transitionsToFailedThenToDeadLetter` lỗi khi chạy full suite
(kỳ vọng `DEAD_LETTER`, nhận `PROCESSED`, Awaitility timeout 5s) nhưng **pass khi chạy riêng**
→ test phụ thuộc timing, không phải lỗi nghiệp vụ. Nên nới timeout hoặc chờ theo điều kiện
trạng thái thay vì thời gian.

---

## 6. ✅ Đã kiểm chứng còn nguyên — không hồi quy

| Hạng mục | Kết quả kiểm chứng hôm nay |
|---|---|
| SEC-01 (Firebase key) | `git ls-files` không còn file key nào được track ✅ |
| SEC-02 (Centrifugo IDOR) | Cả 2 file config đều `allow_subscribe_for_client: false` + `allow_publish_for_client: false` ở mọi namespace ✅ |
| SEC-03 (SSRF) | `Redirect.NEVER` + validate từng hop còn nguyên ✅ |
| SEC-04 (XFF bypass) | `forward-headers-strategy=NATIVE` + `internal-proxies` + comment SEC-04 trong `RateLimitInterceptor` ✅ |
| SEC-05 (secret fail-fast) | `SecretsGuard.java` (96 dòng) còn nguyên, config không chứa secret ✅ |
| SEC-06 (log PII) | `PushNotificationService` chỉ log userId + số thiết bị + badge; nội dung hạ TRACE ✅ |
| RT-01/02 (outbox) | Chỉ còn 4 chỗ publish trực tiếp, đều là loại ephemeral đã được chấp nhận có chủ ý: typing, link-preview enrichment, avatar broadcast, health ✅ |
| Authz feature mới | `CallPollService`/`CallQuestionService` dùng `access.requireHost`/`requireParticipant`; `BookmarkService`/`HiddenMessageService` dùng `ensureMember`; `MessageSearchRepository` join `conversation_members` để lọc theo viewer ✅ |
| DB-03 (GC) | 14 job `@Scheduled`, đầy đủ GC cho outbox/task/device_token/attachment/avatar/refresh_token ✅ |

---

## 7. Thứ tự đề xuất xử lý

| Giai đoạn | Hạng mục | Lý do |
|---|---|---|
| **Trước khi tăng quy mô nhóm** | PERF-01, PERF-02 | Là điểm sập thật khi có nhóm đông; sửa PERF-01 chỉ cần tách executor |
| **Tuần này** | OBS-01, CI-01 | Không có hai thứ này thì không biết được PERF-01 có tái diễn hay không, và không giữ được test xanh |
| **Trước lần deploy có index mới** | PERF-03 | Tránh downtime khoá bảng trên `messages` |
| **Dọn ngay (rẻ)** | REG-01 (5 dòng import), REG-02, TEST-01, TEST-02 | Chi phí thấp, ngăn nợ tích thêm |
| **Refactor dần** | REG-03 (`chat_screen` → Riverpod) | Đang xấu đi 30%/3 tuần — cần chặn đà trước khi tách |

---

## 8. Đo thực nghiệm — một hội thoại 1 TRIỆU tin nhắn

Bổ sung 2026-07-31 (đo thật, không phải suy luận). Môi trường: Postgres 15 trong Docker dev,
bơm thêm 600k tin vào `c_perf_heavy_1` để đạt **đúng 1.000.000 tin trong một hội thoại**
(tổng bảng ~3,05M), `ANALYZE` trước khi đo.

### Kết quả

| Đường | Thời gian | Đánh giá |
|---|---|---|
| **Mở hội thoại (history head)** | **0,69 ms** | ✅ Xuất sắc — không suy giảm so với 400k |
| **Cuộn về quá khứ (keyset before)** | **0,69 ms** | ✅ Xuất sắc |
| **Đếm unread — đã đọc gần hết** | **0,42 ms** | ✅ Tốt |
| **Đếm unread — 1M tin chưa đọc** | **396 ms** | 🔴 Tăng tuyến tính theo số tin chưa đọc |
| **Tab "Ảnh" — hội thoại không có ảnh** | **235 ms** | 🔴 Parallel Seq Scan toàn bộ partition, trả 0 kết quả |
| **Ghi một tin (INSERT)** | **1,7–2,1 ms** | 🟡 Chấp nhận được, nhưng gánh 12 index/partition |

### Kết luận: đường đọc lịch sử KHÔNG phải vấn đề

Thiết kế keyset pagination + partition theo tháng hoạt động **rất tốt** ở quy mô triệu tin —
mở hội thoại và cuộn sâu đều dưới 1 ms, không suy giảm khi dữ liệu tăng 2,5 lần. Đây là phần
đã được làm đúng và không cần đụng tới.

Vấn đề nằm ở **các đường phụ** mà báo cáo hiệu năng 07-10 không đo.

### PERF-04 · [HIGH] Đếm unread không có ngưỡng dừng

- **Bằng chứng:** [`ConversationSummaryRepository.java:24-37`](../chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationSummaryRepository.java#L24-L37)
  — `select count(*)::int from messages m where ... and m.created_at > me.last_read_at`.
  Không có `LIMIT`, không có ngưỡng.
- **Đo được:** 1M tin chưa đọc → **396 ms** cho **một** hội thoại. Khi đã đọc gần hết → 0,42 ms.
  Chi phí tỉ lệ thuận với số tin chưa đọc.
- **Nghịch lý:** frontend hiển thị `unreadCount > 99 ? '99+'`
  ([`conversation_tile.dart:944`](../chat_frontend/lib/features/chat/widgets/conversation_tile.dart#L944),
  [`scroll_to_bottom_fab.dart:79`](../chat_frontend/lib/features/chat/widgets/scroll_to_bottom_fab.dart#L79)).
  **Backend đếm chính xác 1.000.000 để frontend hiển thị "99+".**
- **Khuếch đại:** query này chạy correlated cho tới 200 hội thoại mỗi lần mở danh sách, **và**
  2 lần cho mỗi người nhận ở mỗi push notification (PERF-02), **trên luồng dispatch đơn luồng**
  (PERF-01). Ba vấn đề nhân với nhau.
- **Khắc phục (rẻ, hiệu quả ngay):** dừng đếm ở 100 —
  `select count(*) from (select 1 from messages m where … limit 100) t`. Kết quả hiển thị không
  đổi (vẫn "99+"), chi phí từ O(số tin chưa đọc) về O(100).

### PERF-05 · [HIGH] Tab Ảnh/File/Ghi âm không có index — quét toàn bộ hội thoại

- **Bằng chứng:** [`ConversationMediaService.java:152-170`](../chat-backend/src/main/java/com/example/chat/chat/conversation/media/ConversationMediaService.java#L152-L170)
  lọc `m.content_type = 'image'` (tương tự `'video'`, `'file'`, `'audio'`) + `ORDER BY created_at DESC LIMIT 51`.
  **Không có index nào trên `messages` chứa `content_type`** — đã kiểm toàn bộ 47 migration.
- **Đo được:** hội thoại 1M tin toàn text → mở tab "Ảnh" mất **235 ms** với kế hoạch
  `Parallel Seq Scan` trên **mọi partition** + `Sort`, và **trả về 0 kết quả**. Tức là quét
  sạch 1 triệu dòng để kết luận "không có ảnh nào".
- **Trường hợp xấu hơn thực tế:** hội thoại nhiều tin, ảnh chỉ có ở giai đoạn cũ → vẫn phải
  quét ngược gần hết để gom đủ 51 ảnh.
- **Bằng chứng đây là thiếu sót, không phải chủ ý:** tab "Link" **đã có** index partial đúng
  kiểu này — `idx_messages_conv_has_url_created ... WHERE has_url = true`. Các tab còn lại bị bỏ quên.
- **Khắc phục:** thêm index partial tương tự cho media, ví dụ
  `(conversation_id, created_at DESC) WHERE content_type IN ('image','video')` và một cái cho
  `'file'`/`'audio'` — nhớ dùng `CONCURRENTLY` (PERF-03).

### PERF-06 · [MEDIUM] Chi phí planning tăng theo số partition

- **Đo được:** `Planning Time` dao động **1,9 – 32 ms**, có lúc **cao gấp nhiều lần** Execution
  Time (0,69 ms). Planner đọc tới ~7.000 buffer chỉ để lập kế hoạch.
- **Nguyên nhân:** hiện có **312 đối tượng** `messages_y*` (13 partition × 12 index + bảng).
  `jdbcFindHistoryHead` không có cận trên `created_at` nên **không prune được partition** —
  planner phải cân nhắc mọi partition.
- **Tác động:** chi phí này tăng theo **thời gian vận hành** (mỗi tháng +1 partition +12 index),
  không theo lượng dữ liệu. Sau vài năm, planning sẽ vượt xa execution.
- **Khắc phục:** cân nhắc `plan_cache_mode = force_generic_plan` cho các truy vấn nóng; giảm số
  index/partition (xem PERF-07); dài hạn là detach/archive partition cũ.

### PERF-07 · [MEDIUM] 12 index trên mỗi partition, có cái gần trùng

Mỗi partition mang **12 index**. Ba trong số đó chồng lấn trên cùng tiền tố cột:

```
..._conversation_id_created_at_idx1  (conversation_id, created_at DESC) WHERE has_url = true
..._conversation_id_created_at_idx2  (conversation_id, created_at DESC)
..._conversation_id_created_at_id_idx (conversation_id, created_at DESC, id DESC) WHERE deleted_at IS NULL
```

`idx2` gần như là tập con của cái thứ ba (khác ở chỗ phủ cả dòng đã xoá mềm). Mỗi INSERT phải
cập nhật cả 12 index — đo được **1,7–2,1 ms/tin**, chấp nhận được hiện tại nhưng là chi phí
thường trực trên đường ghi. Nên rà xem `idx2` còn truy vấn nào thực sự dùng không (`pg_stat_user_indexes`),
nếu không thì bỏ.

### FE-04 · [MEDIUM] Frontend không giới hạn số tin giữ trong RAM

- [`chat_screen.dart`](../chat_frontend/lib/features/chat/chat_screen.dart) — danh sách `_messages`
  **không có cap**: không thấy `removeRange`/`sublist`/giới hạn nào khi nạp thêm trang cũ.
  Cuộn sâu trong hội thoại triệu tin sẽ tích luỹ không giới hạn.
- Kèm theo là **nhiều vòng lặp tuyến tính** trên `_messages` (các dòng 1572, 1614, 1630, 1652,
  1677, 3391, 3408) chạy trong luồng UI, cộng với **64 `setState`** trên cùng một State
  (REG-03) → mỗi lần rebuild quét lại toàn danh sách.
- **Hệ quả dự kiến:** cuộn càng sâu càng giật, và có nguy cơ OOM trên thiết bị di động yếu.
  (Đây là phân tích tĩnh — chưa đo profile trên máy thật.)
- **Khắc phục:** giữ cửa sổ trượt (ví dụ tối đa 300–500 tin trong RAM, giải phóng đầu kia khi
  nạp trang mới); thay các vòng lặp tuyến tính bằng `Map` tra cứu theo id.
- **Ghi chú:** cache đĩa đã làm đúng — `LocalCacheService` chỉ giữ 50 tin gần nhất.

### Việc đã làm với dữ liệu dev

Để đo, tôi đã **bơm thêm 600.000 dòng** vào hội thoại `c_perf_heavy_1` trong Postgres dev
(container `app_chat_postgres`, db `chat`) — chỉ chạm dữ liệu test giả `c_perf_*`, không đụng
dữ liệu khác. Dữ liệu này **vẫn còn** để có thể đo lại sau khi sửa. Muốn dọn:

```bash
docker exec app_chat_postgres psql -U chat -d chat \
  -c "DELETE FROM messages WHERE id LIKE 'm_bulk_%' OR id LIKE 'm_probe_%';"
```

---

## 9. Khoảng trống chưa đánh giá được trong lần rà này

Nêu rõ để không hiểu nhầm là "đã phủ hết":

- **Chưa đo tải thật** cho đường ghi và fan-out realtime — PERF-01/02 là suy luận từ code.
- **Chưa kiểm thử restore backup**. `deployment.md:484` có lệnh `pg_dump`, nhưng không có bằng
  chứng nào cho thấy quy trình restore đã từng được chạy thử.
- **Chưa đánh giá hành vi khi phụ thuộc chết** (Centrifugo/Redis/MinIO/LiveKit/Gotenberg down).
- **Chưa smoke tay đa nền tảng** — nhiều feature gần đây còn ghi chú "chưa smoke tay"
  (026, 028, emoji picker mobile, call background).
- **Chưa rà bảo mật cho LiveKit/call** ở mức sâu (token scope, webhook signature đã có test
  nhưng chưa soi kỹ).
