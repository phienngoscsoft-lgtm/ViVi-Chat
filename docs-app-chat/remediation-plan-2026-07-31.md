# Kế hoạch khắc phục — tồn đọng 2026-07-31

Kế hoạch xử lý **toàn bộ** vấn đề trong [system-health-review-2026-07-31.md](system-health-review-2026-07-31.md).

- **Phạm vi:** 16 hạng mục (bao gồm refactor `chat_screen.dart` sang Riverpod — theo quyết định
  ngày 2026-07-31).
- **Quy trình:** sửa trên working tree hiện tại, **không commit** — người dùng tự review và commit.
- ⚠️ **Lưu ý khi review:** working tree đang có thay đổi chưa commit của feature emoji picker
  (`message_composer.dart`, `unified_composer_picker.dart`, `features/chat/emoji/`, và 4 file test).
  Các sửa đổi theo kế hoạch này sẽ nằm **xen lẫn** nhóm đó. Đợt 6 (REG-03) có chạm
  `message_composer.dart` → cần tách cẩn thận khi commit.

---

## Nguyên tắc thực hiện

1. **Mỗi hạng mục phải có cách kiểm chứng** — không đánh dấu xong nếu không đo/test được.
2. **Đo lại bằng chính con số cũ.** Dữ liệu 1M tin trong `c_perf_heavy_1` đang còn nguyên; mốc
   so sánh: unread 396 ms, tab Ảnh 235 ms, history head 0,69 ms.
3. **Chạy `mvn test` + `flutter test` sau mỗi đợt**, không dồn tới cuối.
4. **Không đổi hành vi người dùng** trừ chỗ đã ghi rõ là chủ ý (chỉ có một chỗ: PERF-04).

---

## Đợt 1 — Chặn máu: hiệu năng đường nóng (ưu tiên cao nhất)

Ba hạng mục này ảnh hưởng lẫn nhau và cùng chạm luồng push/unread. Làm chung một đợt để đo
được hiệu quả tổng.

### 1.1 · PERF-01 — Tách push khỏi luồng dispatch đơn luồng 🔴

**Vấn đề:** push chạy đồng bộ trong executor 1 luồng của outbox → một tin nhắn nhóm chặn
realtime toàn hệ thống.

**Cách sửa:**
- Thêm bean executor riêng cho push trong
  [`OutboxAsyncConfig.java`](../chat-backend/src/main/java/com/example/chat/common/outbox/OutboxAsyncConfig.java)
  (hoặc file `PushAsyncConfig.java` mới): core 4 / max 8 / queue 500, thread prefix `push-`.
- [`OutboxService.java:100`](../chat-backend/src/main/java/com/example/chat/common/outbox/OutboxService.java#L100)
  — `triggerPushNotifications` đẩy sang executor mới thay vì chạy inline.
- Thay `DiscardPolicy` im lặng bằng handler có `log.warn` + đếm số lần bị bỏ (nối vào metric ở Đợt 3).

**Vì sao an toàn:** RT-02 chỉ yêu cầu **thứ tự publish lên Centrifugo**. Push notification không
có ràng buộc thứ tự (là thông báo, không phải state đồng bộ). Tách pool không phá RT-02.

**Rủi ro:** push của cùng một người có thể tới lệch thứ tự. Chấp nhận được — nội dung thật vẫn
lấy từ realtime/history.

**Kiểm chứng:**
- `OutboxOrderingIT` phải **vẫn xanh** (chứng minh RT-02 không vỡ).
- Test mới: publish realtime hoàn tất **không chờ** push (mock push chậm 2s → publish vẫn xong ngay).

---

### 1.2 · PERF-02 + PERF-04 — Đếm unread có ngưỡng, bỏ N+1 badge 🟠

**Vấn đề:** `count(*)` không ngưỡng (396 ms đo được) + mỗi push tốn 2 query summary 200 dòng chỉ
để lấy một số badge.

**Cách sửa:**
- [`ConversationSummaryRepository.java:24-37`](../chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationSummaryRepository.java#L24-L37)
  (và bản room `:95+`) — bọc subquery đếm:
  `(select count(*) from (select 1 from messages m where … limit 100) t)`.
- Thêm query mới `sumUnreadForUser(userId)` trả **một số** (badge), thay cho việc gọi
  `listForUser` + `listRoomsForUser` rồi cộng tay trong
  [`PushNotificationService.java:57-58`](../chat-backend/src/main/java/com/example/chat/notification/PushNotificationService.java#L57-L58).

**⚠️ Đổi hành vi có chủ ý — cần bạn biết:** unread mỗi hội thoại sẽ **cap ở 100**. Trên danh sách
hội thoại không đổi gì (UI vốn hiển thị "99+"). Nhưng **badge tổng trên icon app** sẽ tính theo
số đã cap, nên khi tồn đọng rất nhiều, badge hiển thị thấp hơn thực tế. Đây là đánh đổi mà
Zalo/Telegram cũng chọn. Nếu bạn muốn badge tuyệt đối chính xác thì nói, tôi sẽ giữ đường badge
đếm đầy đủ nhưng chạy bất đồng bộ.

**Kiểm chứng:**
- Đo lại `EXPLAIN ANALYZE` trên `c_perf_heavy_1`: kỳ vọng **396 ms → dưới 5 ms**.
- IT hiện có về unread/markAsRead phải xanh; thêm test: 150 tin chưa đọc → trả về đúng 100.

---

### 1.3 · PERF-05 + PERF-03 — Index cho tab Ảnh/File/Ghi âm 🟠

**Vấn đề:** không index nào chứa `content_type` → mở tab Ảnh quét seq toàn bộ 1M tin (235 ms).

**⚠️ Chi tiết kỹ thuật đã kiểm chứng:** `CREATE INDEX CONCURRENTLY` **không chạy được** trên
bảng partition — Postgres báo `cannot create index on partitioned table "messages" concurrently`.
Nên migration phải đi ba bước:

```sql
-- 1. Tạo index trên PARENT với ONLY (không khoá dữ liệu, chỉ ghi metadata)
CREATE INDEX idx_messages_conv_media_created ON ONLY messages
  (conversation_id, created_at DESC) WHERE content_type IN ('image','video');

-- 2. Với TỪNG partition: build CONCURRENTLY (không khoá ghi)
CREATE INDEX CONCURRENTLY messages_y2026m01_conv_media_idx ON messages_y2026m01 …;

-- 3. ATTACH vào parent
ALTER INDEX idx_messages_conv_media_created
  ATTACH PARTITION messages_y2026m01_conv_media_idx;
```

- Migration `V48__media_content_type_index.sql` + file cấu hình đi kèm
  `V48__media_content_type_index.sql.conf` chứa `executeInTransaction=false`
  (bắt buộc cho `CONCURRENTLY`; repo hiện **chưa có** file `.conf` nào — đây là lần đầu).
- Cần **hai** index: một cho `('image','video')` (tab Ảnh), một cho `('file','audio')`.
- **Quan trọng:** [`MessagePartitionScheduler`](../chat-backend/src/main/java/com/example/chat/chat/message/MessagePartitionScheduler.java)
  tạo partition mới hàng tháng — phải kiểm tra partition mới **thừa kế** index từ parent
  (Postgres tự làm khi index nằm ở parent), nếu không thì tháng sau vấn đề quay lại.

**Kiểm chứng:** đo lại tab Ảnh trên `c_perf_heavy_1`: kỳ vọng **235 ms → dưới 5 ms**, kế hoạch
chuyển từ `Parallel Seq Scan` sang `Index Scan`.

---

## Đợt 2 — Giữ cho không tái diễn: CI + quan sát

Làm ngay sau Đợt 1 vì đây là thứ giúp phát hiện nếu Đợt 1 bị hồi quy.

### 2.1 · CI-01 — CI chạy test trên mỗi PR 🟠

- Workflow mới `.github/workflows/test.yml`: `ubuntu-latest`, chạy `mvn verify` (Testcontainers
  dùng Docker sẵn có trên runner) + `flutter analyze` + `flutter test`.
- Chạy trên `pull_request` và `push` vào `main`.
- **Chỉ bật cổng chặn merge sau khi TEST-01/TEST-02 đã xanh** (Đợt 5) — nếu không CI sẽ đỏ ngay
  từ ngày đầu và mất tác dụng.

### 2.2 · OBS-01 — Observability 🟠

- Thêm `spring-boot-starter-actuator` + `micrometer-registry-prometheus` vào `pom.xml`.
- Expose `/actuator/health` + `/actuator/prometheus`; **chặn truy cập từ ngoài** (chỉ mạng nội bộ
  hoặc cổng riêng `management.server.port`).
- Metric tối thiểu — 5 chỉ số đủ trả lời "hệ thống có khoẻ không":
  1. `outbox.dispatch.queue.depth` — cảnh báo sớm cho PERF-01
  2. `outbox.events.pending` / `.failed` / `.dead_letter`
  3. HTTP error rate + p95 theo endpoint (Micrometer tự có)
  4. HikariCP pool usage (tự có)
  5. Số lần push bị `DiscardPolicy` bỏ (từ 1.1)
- Thêm `healthcheck` cho service backend trong `docker-compose.prod.yml` (hiện chỉ hạ tầng có).

---

## Đợt 3 — Dọn nợ rẻ (chi phí thấp, làm nhanh)

| Mã | Việc | File |
|---|---|---|
| TEST-01 | Sửa kỳ vọng 120 → 160 (code cố ý đổi, test bị bỏ sót) | [`test/data/models/sticker_test.dart:39`](../chat_frontend/test/data/models/sticker_test.dart#L39) |
| TEST-02 | `BackgroundTaskIT` — chờ theo trạng thái thay vì timeout 5 s cứng | `BackgroundTaskIT.java:90` |
| REG-01 | Chuyển `call_interaction_constants.dart` từ `features/call/` xuống `core/` + sửa 5 import | 5 file trong `data/`, `services/` |
| REG-02 | `text_viewer.dart` dùng repository thay `package:http` trực tiếp | [`text_viewer.dart:5,152`](../chat_frontend/lib/features/chat/widgets/text_viewer.dart#L152) |

REG-01 và REG-02 khôi phục lại đúng ranh giới `features → data/services → core` mà FE-01/FE-03
đã thiết lập.

---

## Đợt 4 — Data model dọn sâu

### 4.1 · PERF-07 — Bỏ index thừa 🟡

- Kiểm `pg_stat_user_indexes` trên **production** (không phải dev — số liệu dev bị nhiễu bởi
  chính các lần đo hôm nay) để xác nhận `idx_messages_conversation_created_desc` (bản không
  partial) có thực sự được dùng không.
- Nếu không: drop → mỗi partition còn 11 index, giảm chi phí mọi INSERT.
- **Không đoán** — chỉ drop khi có số liệu production.

### 4.2 · PERF-06 — Chi phí planning theo số partition 🟡

- Đo lại `Planning Time` **sau** khi đã giảm index ở 4.1.
- Nếu vẫn cao: cân nhắc `plan_cache_mode = force_generic_plan` cho truy vấn lịch sử nóng.
- Dài hạn (chưa làm lần này): chiến lược archive/detach partition cũ — cần quyết định nghiệp vụ
  về lưu trữ lịch sử, không phải quyết định kỹ thuật thuần.

### 4.3 · DB-04 — Giữ nguyên (có chủ ý)

Reference-id trong `metadata` jsonb: **không làm**. Vẫn chưa có query nào lọc theo các khoá này,
tách ra bây giờ là over-engineer. Giữ nguyên kết luận của báo cáo 07-07.

---

## Đợt 5 — Frontend: chặn đà phình + hiệu năng danh sách

### 5.1 · FE-04 — Giới hạn RAM và bỏ vòng lặp tuyến tính 🟡

- `_messages` giữ **cửa sổ trượt** (đề xuất tối đa 400 tin trong RAM); nạp trang cũ thì giải
  phóng đầu mới, và ngược lại khi cuộn xuống.
- Thay 7 vòng lặp `for (int i = 0; i < _messages.length; i++)` (các dòng 1572, 1614, 1630, 1652,
  1677, 3391, 3408) bằng `Map<String, int>` tra cứu theo id.
- **Kiểm chứng:** cuộn 2.000 tin trong hội thoại lớn, đo bằng Flutter DevTools timeline — không
  có frame vượt 16 ms.

> ⚠️ **Phát hiện khi bắt tay làm (2026-07-31) — 5.1 KHÔNG tách rời được khỏi 5.2.**
> Kế hoạch ban đầu giả định cap RAM là thay đổi cục bộ an toàn. Đọc code thì không phải:
> `_messages` sắp xếp cũ→mới và **chỉ có phân trang lùi** (`_nextBefore`, `historyDm(before:)`).
> Cắt bớt phần tin mới ở cuối để giữ trần RAM sẽ khiến người dùng cuộn xuống lại **mất tin
> vĩnh viễn**, vì không có đường nạp xuôi để lấy lại. Làm cửa sổ trượt đúng nghĩa cần thêm
> forward pagination (backend đã có `jdbcFindHistoryFrom` dùng cho "nhảy tới tin", nhưng
> frontend chưa dùng) — tức là đụng đúng phần state mà 5.2 sẽ viết lại.
>
> **Quyết định:** gộp 5.1 vào 5.2, làm cùng lúc với việc chuyển sang Riverpod notifier. Làm
> riêng trước sẽ phải viết forward pagination hai lần, hoặc tệ hơn là ship một bản cap RAM
> gây mất tin.
>
> Phần "thay vòng lặp tuyến tính bằng Map" cũng **chưa làm**: 5 vòng lặp đó chạy theo sự kiện
> (recall/link-preview/poll) chứ không phải mỗi frame, trên danh sách vài trăm phần tử — tối ưu
> lúc này là chưa cần thiết, và chạm vào `chat_screen.dart` khi chưa refactor chỉ làm rối diff.

### 5.2 · REG-03 — `chat_screen.dart` → Riverpod 🟡 (hạng mục lớn nhất)

**Hiện trạng:** 4689 dòng, 64 `setState`, ~40 field state trộn nhiều mối quan tâm.

**Cách làm — chia nhỏ, mỗi bước chạy test được, KHÔNG làm một lần:**

1. **Tách state theo nhóm quan tâm** thành các Riverpod notifier riêng, làm **lần lượt** — sau
   mỗi cái chạy `flutter test` + smoke tay:
   - `ChatMessagesNotifier` — danh sách tin, phân trang, dedupe
   - `ChatPinNotifier` — ghim
   - `ChatUploadNotifier` — đính kèm/upload
   - `ChatTypingNotifier` — đang gõ
   - `ChatSeenNotifier` — theo dõi đã đọc
2. **Widget chỉ `watch` + render** — bỏ dần `setState`.
3. **Tách widget con** ra file riêng khi state đã ra ngoài (lúc này mới an toàn).

**Rủi ro — nói thẳng:** đây là màn hình nóng nhất của app, chạm vào cả realtime, phân trang,
optimistic send và dedupe (RT-04). Test tự động **không phủ hết** các đường đua này. Sau đợt này
**bắt buộc smoke tay**: gửi/nhận realtime 2 thiết bị, cuộn phân trang sâu, mất mạng → reconnect,
thu hồi/ghim/reaction, upload ảnh.

**Đề nghị:** làm đợt này **cuối cùng**, sau khi mọi thứ khác đã xanh và CI đã chạy — để nếu có
lỗi thì biết chắc do refactor này, không lẫn với đợt khác.

---

## Thứ tự thực hiện

```
Đợt 1 (PERF-01, 02, 04, 05, 03)   ← giá trị cao nhất, đo được ngay
   ↓
Đợt 2 (CI-01, OBS-01)             ← khoá lại thành quả, thấy được hồi quy
   ↓
Đợt 3 (TEST-01/02, REG-01/02)     ← rẻ, dọn nhanh, để CI xanh hoàn toàn
   ↓
Đợt 4 (PERF-07, 06)               ← cần số liệu production
   ↓
Đợt 5 (FE-04 → REG-03)            ← lớn nhất, rủi ro nhất, làm sau cùng
```

**Lý do xếp thứ tự này:** Đợt 1 là thứ duy nhất đang gây hại đo được. Đợt 2 phải đi ngay sau để
mọi đợt tiếp theo có lưới an toàn. Đợt 5 để cuối vì nó rủi ro nhất và không chặn gì cả.

---

## Bảng theo dõi

Cập nhật 2026-07-31 sau khi thi công.

| Đợt | Mã | Mức | Trạng thái | Kết quả kiểm chứng |
|---|---|---|---|---|
| 1 | PERF-01 | 🔴 | ✅ | Push chạy trên pool riêng; `OutboxOrderingIT` **vẫn xanh** (RT-02 nguyên vẹn) + 3 test mới `PushDispatchIsolationTest` |
| 1 | PERF-02 | 🟠 | ✅ | `sumUnreadForUser` trả 1 số; đo **1,8 ms** thay cho 2 query kéo 400 dòng |
| 1 | PERF-04 | 🟠 | ✅ | Đo lại **396 ms → 0,68 ms**; +2 IT (cap 100 / dưới ngưỡng vẫn chính xác) |
| 1 | PERF-05 | 🟠 | ✅ | Đo lại **235 ms → 0,40 ms**; Seq Scan → Index Scan (V48) |
| 1 | PERF-03 | 🟡 | ✅ | Đã điều tra: `CONCURRENTLY` **không dùng được trong Flyway** — kết luận + runbook ghi trong V48 |
| 2 | CI-01 | 🟠 | ✅ | `.github/workflows/test.yml` — backend (kèm service Postgres) + frontend (format/analyze/test) |
| 2 | OBS-01 | 🟠 | ✅ | Actuator cổng 8081 (bind localhost), `outbox.events{status}` + metric pool/HTTP/Hikari, healthcheck compose |
| 3 | TEST-01 | 🟡 | ✅ | `flutter test` **674/674 xanh** |
| 3 | TEST-02 | ⚪ | ✅ | Bám theo task id + nới timeout; `mvn test` **756/756 xanh** |
| 3 | REG-01 | 🟡 | ✅ | Hằng số chuyển xuống `core/call/`; không còn `data`/`services` import `features/` |
| 3 | REG-02 | 🟡 | ✅ | `fetchTextContent` vào repository; không còn `package:http` trong `lib/features` |
| 4 | DB-04 | ⚪ | ✅ | Chủ ý không làm (chưa có nhu cầu query theo khoá) |
| 4 | PERF-07 | 🟡 | ⏳ | **Chờ số liệu `pg_stat_user_indexes` từ production** |
| 4 | PERF-06 | 🟡 | ⏳ | Đo lại sau khi PERF-07 xong |
| 5 | FE-04 | 🟡 | ⏳ | Gộp vào REG-03 (cần forward pagination — xem ghi chú mục 5.1) |
| 5 | REG-03 | 🟡 | ⏳ | Chưa bắt đầu |

**Trạng thái test sau thi công**

| | Trước | Sau |
|---|---|---|
| Backend | 751 test, 1 lỗi | **756 test, 0 lỗi** |
| Frontend | 674 test, 4 lỗi | **674 test, 0 lỗi** |

---

## TEST-03 · [MEDIUM] Test suite backend flaky — dữ liệu không cô lập giữa các context

**Phát hiện khi CI chạy lần đầu (2026-08-01).** Lượt CI đầu tiên có job Backend đỏ. Điều tra:

| Lượt chạy | Kết quả |
|---|---|
| `chat_test` lần 1 | `OutboxOrderingIT` + `RecallControllerIT$RoomRecall` đỏ |
| `chat_test` lần 2 | 756/756 xanh |
| `chat_ci_probe` (DB trắng) lần 1 | `BookmarkControllerIT$List.listSortedDesc` đỏ (`expected:<5> but was:<4>`) |
| `chat_ci_probe` lần 2 | 756/756 xanh |

Mỗi lượt đỏ ở **chỗ khác nhau**; chạy riêng từng class thì **luôn xanh**. Không phải lỗi nghiệp
vụ, cũng không phải do database trắng.

**Nguyên nhân:** mọi test class dùng **chung một database**, trong khi Spring cache **nhiều
ApplicationContext song song** (do khác `@MockBean`), mỗi context có scheduler nền riêng
(outbox dispatch, background task, các GC job). `deleteAll()` trong `@BeforeEach` của class này
xen vào giữa lúc class kia đang chạy → bản ghi biến mất giữa chừng, và service bỏ qua entry
không resolve được (đúng như `BookmarkControllerIT` nhận 4 thay vì 5).

**Đã làm (band-aid):** `rerunFailingTestsCount = 2` trong surefire — CI dùng được ngay, lỗi
thật vẫn đỏ vì fail cả 3 lượt.

**Cách sửa gốc (chưa làm):** cô lập dữ liệu giữa các context — mỗi context một schema riêng,
hoặc tắt `@Scheduled` ở profile test và để test tự gọi job (`BackgroundTaskIT` vốn đã gọi
`taskScheduler.processPendingTasks()` thủ công, nên hướng này khả thi).

> **Lưu ý:** Testcontainers **không** giải quyết được vấn đề này — nó cô lập giữa các *lượt
> chạy*, còn xung đột ở đây nằm giữa các *context trong cùng một lượt*.

---

## Việc cần bạn quyết / làm

1. **Badge tổng cap ở 100** (mục 1.2) — xác nhận chấp nhận, hoặc yêu cầu giữ đếm đầy đủ.
2. **Số liệu `pg_stat_user_indexes` từ production** cho Đợt 4 — tôi không truy cập được prod.
3. **Smoke tay sau Đợt 5** — không thể tự động hoá phần realtime đa thiết bị.
