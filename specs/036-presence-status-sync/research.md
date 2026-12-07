# Research: Trạng thái hoạt động đồng nhất trên mọi thiết bị

**Feature**: 036-presence-status-sync · **Ngày**: 2026-09-22

Mọi kết luận dưới đây đã được kiểm chứng trực tiếp trên mã nguồn trong repo, không suy đoán.

---

## R1 — Lấy danh sách người đang online bằng một thao tác duy nhất

**Quyết định**: Gọi Centrifugo HTTP API `POST /api/channels` với body `{"pattern": "system:*"}`, mỗi chu kỳ một lần.

**Bằng chứng trong mã**:
- `ChannelsRequest` có trường `Pattern` — [centrifugo/internal/apiproto/api.pb.go:3663](../../centrifugo/internal/apiproto/api.pb.go).
- Executor: [centrifugo/internal/api/api.go:883](../../centrifugo/internal/api/api.go) → uỷ quyền cho `surveyCaller.Channels`.
- Cài đặt thật: [centrifugo/internal/survey/survey.go:79](../../centrifugo/internal/survey/survey.go) `respondChannelsSurvey` — biên dịch `pattern` thành glob (`gobwas/glob`), duyệt `node.Hub().Channels()`, giữ kênh có `NumSubscribers > 0`.

**Vì sao kênh `system:<userId>` là chỉ báo online đáng tin**:
- Mỗi client luôn đưa `system:$myId` vào tập kênh đăng ký ngay khi kết nối — [chat_frontend/lib/features/chat/global_chat_listener.dart:517](../../chat_frontend/lib/features/chat/global_chat_listener.dart). Không phụ thuộc danh sách hội thoại (vốn bị cắt `limit 100` tại [ConversationSummaryRepository.java:83](../../chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationSummaryRepository.java)).
- Namespace `system` đã bật `presence: true` ở **cả** [centrifugo/config.json](../../centrifugo/config.json) (dev) lẫn [centrifugo-config/config.json](../../centrifugo-config/config.json) (bản lên prod) → **không phải đổi cấu hình, không phải deploy lại Centrifugo**.
- `join_leave: false` trên namespace `system` → không phát sinh gói fanout phụ.

**Hoạt động với Redis engine**: có. Survey đọc `Hub()` cục bộ của từng node rồi gộp lại; prod chỉ có một node Centrifugo (`container_name: app_chat_centrifugo_prod`) nên survey là thao tác cục bộ, không đi qua Redis.

**Chi phí**: O(tổng số kênh đang có subscriber) cho một lần glob-match trong bộ nhớ Go. Ước lượng xấu nhất ở quy mô hiện tại (200 người online × ~100 kênh hội thoại) ≈ 20.000 lần match mỗi 20 giây — vài mili-giây CPU của tiến trình Centrifugo. Chấp nhận được. Nếu quy mô tăng 10 lần, đổi sang API `connections` có bộ lọc, hoặc giảm chu kỳ quét.

**Phương án loại bỏ**:
- *Hỏi `presence` từng kênh `system:<id>`*: N lệnh thay vì 1 — vi phạm FR-023.
- *Bật Centrifugo connect/disconnect proxy*: chính xác hơn (biết ngay lúc ngắt) nhưng là hạ tầng mới, phải đổi config và deploy lại Centrifugo — nằm ngoài phạm vi đã chốt.
- *Client tự gửi nhịp tim lên backend*: tốn băng thông của mọi client, trùng lặp với thứ Centrifugo đã biết sẵn.

---

## R2 — Lưu mốc "lần cuối còn hoạt động" ở đâu

**Quyết định**: Giữ **trong bộ nhớ tiến trình backend** (`ConcurrentHashMap<String, Instant>`), **không dùng Redis**.

**Phát hiện quyết định hướng đi**: backend **hiện không có bất kỳ phụ thuộc Redis nào**.
- `chat-backend/pom.xml` không có `spring-boot-starter-data-redis` hay client Redis nào khác (grep `redis` → 0 kết quả).
- Không file Java nào dùng `RedisTemplate` / `Jedis` / `Lettuce` (grep → 0 kết quả).
- `application*.yml` không có khoá `redis` nào.

Redis trong `docker-compose.prod.yml` là của **Centrifugo**, không phải của backend.

**Vì sao in-memory là lựa chọn đúng ở đây**:
1. **Spec cho phép**: giả định đã ghi rõ "Mốc truy cập KHÔNG cần sống qua lần khởi động lại của kho lưu tạm". Mất mốc chỉ làm hiển thị lùi về trạng thái chung chung (FR-009), không gây lỗi.
2. **Chỉ có một tiến trình backend**: `container_name: app_chat_backend_prod`, không có `replicas`, không có bộ cân bằng tải phía sau. Mọi client hỏi **cùng một tiến trình** → FR-002 (đồng nhất) vẫn đúng tuyệt đối.
3. **Nguyên tắc IV (không over-engineer)**: thêm một phụ thuộc hạ tầng, một khối cấu hình, một chế độ hỏng mới (Redis không phản hồi → endpoint chết) để lưu một bảng băm vài chục KB là cái giá không đáng.
4. **Redis prod đang bị siết chặt có chủ ý**: `maxmemory 256mb`, tắt RDB, giới hạn buffer pubsub (gia cố 2026-08-11). Nhét dữ liệu của backend vào đó là cạnh tranh bộ nhớ với chính Centrifugo.
5. **Tốt hơn cho FR-024**: đọc/ghi bảng băm là thao tác nano giây, không có round-trip mạng nào có thể chạm vào luồng đẩy thông báo.

**Chặn bộ nhớ**: một mục ≈ 100 byte (userId 40 ký tự + `Instant`). 10.000 người dùng ≈ 1 MB, so với `mem_limit: 1280m` của backend là không đáng kể. Mỗi chu kỳ quét dọn các mục cũ hơn ngưỡng cấu hình (mặc định 30 ngày) để bảng không phình vô hạn.

**Ràng buộc phải ghi lại**: nếu sau này backend chạy nhiều tiến trình, trạng thái sẽ phân kỳ giữa các tiến trình. Lúc đó tách một interface và cắm impl dùng kho chia sẻ. **Chưa làm bây giờ** — Nguyên tắc IV cấm dựng abstraction cho nhu cầu chưa tồn tại.

**Phương án loại bỏ**:
- *Redis*: phân tích ở trên.
- *Postgres*: FR-025 cấm thẳng; ghi 200 dòng mỗi 20 giây là lãng phí cho dữ liệu vứt đi được.

---

## R3 — Chặn dò trạng thái người lạ mà không làm nặng Postgres

**Quyết định**: Lọc bằng `ConversationMemberRepository.findPeerUserIds(userId)` **đã có sẵn**, bọc thêm một lớp nhớ tạm ngắn hạn trong tiến trình.

**Bằng chứng**: truy vấn đã tồn tại từ Feature 015 — [ConversationMemberRepository.java:28](../../chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationMemberRepository.java):

```sql
select distinct other.id.userId
from ConversationMemberEntity me, ConversationMemberEntity other
where me.id.userId = :userId and other.id.conversationId = me.id.conversationId
```

Trả về đúng tập cần: mọi người có ít nhất một hội thoại chung (DM lẫn nhóm đều là dòng trong `conversation_members`).

**Vì sao cần nhớ tạm**: mỗi client hỏi 20 giây một lần. Không nhớ tạm thì 200 người online = 10 truy vấn/giây thường trực vào Postgres chỉ để kiểm tra quyền. Nhớ tạm 60 giây cho mỗi người hỏi kéo xuống ~3,3 truy vấn/giây, và phần lớn là trúng cache.

**Vì sao thời gian sống ngắn là đủ**: hệ quả duy nhất của cache cũ là người vừa được thêm vào hội thoại phải chờ tối đa 60 giây mới thấy trạng thái của nhau — không phải lỗ hổng bảo mật, chỉ là chậm một nhịp.

**FR-022 (không phân biệt được)**: người dùng không có quan hệ trả về **đúng hình dạng dữ liệu** như người chưa từng hoạt động — `online: false`, `lastActiveAt: null`. Không trả 403, không trả mã lỗi riêng; nếu khác biệt được thì chính sự khác biệt đó đã là kênh rò rỉ.

---

## R4 — Ranh giới đồng bộ/bất đồng bộ trong backend (PERF-01)

**Bối cảnh**: rà soát sức khoẻ 2026-07-31 ghi nhận PERF-01 — luồng đẩy thông báo là đơn luồng và đang chặn đồng bộ. FR-024 cấm tính năng này chạm vào đó.

**Quyết định**:
- Tác vụ quét chạy trên **scheduler riêng của nó** (`ThreadPoolTaskScheduler` một luồng dành riêng cho presence), không dùng scheduler mặc định dùng chung.
- Lời gọi Centrifugo giữ nguyên kiểu `Mono` mà [CentrifugoClient.java](../../chat-backend/src/main/java/com/example/chat/centrifugo/CentrifugoClient.java) đã dùng (WebClient + `Retry.backoff` + circuit breaker Resilience4j). Chỉ `block()` **bên trong luồng riêng của tác vụ quét**, nơi việc chặn là vô hại và làm mã dễ đọc hơn hẳn.
- Endpoint đọc **không gọi Centrifugo lần nào** — chỉ đọc bảng băm trong bộ nhớ và cache quan hệ. Độ trễ ở mức micro giây, không có gì để chặn.

**FR-026 (Centrifugo chết thì đừng xoá trắng)**: một lần quét thất bại chỉ **không cập nhật** mốc, tuyệt đối không xoá mục nào. Người đang online giữ mốc cũ và trôi dần sang "truy cập X phút trước" — suy giảm mềm, đúng như SC-009 đòi hỏi. Circuit breaker sẵn có lo phần không dội bom Centrifugo đang ốm.

---

## R5 — Một nguồn phát duy nhất ở phía ứng dụng khách

**Quyết định**: `UserPresenceNotifier` giữ một sổ đăng ký (`Map<String userId, int refCount>`) và **một** `Timer.periodic`.

**Vì sao đếm tham chiếu**: cùng một người dùng xuất hiện ở nhiều chỗ một lúc (dòng danh sách trò chuyện, tiêu đề khung chat, danh sách thành viên nhóm, bảng thông tin). Đếm tham chiếu để widget cuối cùng rời đi mới thật sự ngừng theo dõi, trong khi mỗi chu kỳ vẫn chỉ có đúng một yêu cầu mạng cho toàn bộ tập id — đây chính là SC-006 (50 người hiển thị → 1 yêu cầu, không phải 50).

**Vòng đời ứng dụng**: `AppLifecycleListener` (có sẵn trong Flutter 3.13+, repo đang ở 3.x) — dừng timer khi xuống nền (FR-016), hỏi ngay khi trở lại tiền cảnh (FR-013).

**Vì sao vẫn giữ tín hiệu vào kênh**: `ChatJoinEvent` cho phép bật đang-hoạt-động tức thì mà không phải chờ hết chu kỳ, làm giao diện có cảm giác nhanh. Nó chỉ là **gợi ý lạc quan**: lần quét kế tiếp của máy chủ luôn ghi đè. Tín hiệu **rời** kênh thì bỏ hẳn — đó là nguồn sai chính (FR-014).

**Xử lý lỗi (FR-017)**: yêu cầu thất bại → giữ nguyên trạng thái đang hiển thị. Không bao giờ xoá về rỗng vì một lần mạng chập.

---

## R6 — Kiểu dữ liệu và định dạng chuỗi ở phía hiển thị

**Quyết định về kiểu**: `Map<String, UserPresence>` với `UserPresence { bool online, DateTime? lastActiveAt }`.

6 nơi tiêu thụ hiện đọc qua đúng một dạng `select((online) => online[id] ?? false)`:
[conversation_tile.dart:180](../../chat_frontend/lib/features/chat/widgets/conversation_tile.dart), [chat_screen.dart:3617](../../chat_frontend/lib/features/chat/chat_screen.dart), [conversation_info_panel.dart:411](../../chat_frontend/lib/features/chat/info/conversation_info_panel.dart), `room_members_list_view.dart`, `room_leaders_view.dart`, `room_deputies_dialog.dart`.

Thêm một extension `isOnline(userId)` trên `Map<String, UserPresence>` để 6 chỗ này chỉ đổi một lời gọi, giữ nguyên `select()` (quan trọng: `select()` là thứ chặn cả danh sách rebuild theo mỗi thay đổi trạng thái — đã có chú thích cố ý tại `conversation_tile.dart:185`).

**Quyết định về chuỗi**: hàm định dạng đặt cạnh chính state presence (`user_presence_state.dart` hoặc file kề bên trong cùng feature), **không** tạo `utils.dart` chung chung — Nguyên tắc II cấm. Hàm nhận `UserPresence` + `AppLocalizations` và trả chuỗi hiển thị.

**Bậc thời gian**: < 60 giây → "Đang hoạt động"; < 60 phút → "Truy cập N phút trước"; < 24 giờ → "Truy cập N giờ trước"; còn lại → "Truy cập N ngày trước". `lastActiveAt` null → "Không hoạt động" (chuỗi `inactive` đã có sẵn ở [app_vi.arb:436](../../chat_frontend/lib/l10n/app_vi.arb)).

**Đồng hồ lệch (FR-010)**: khoảng thời gian tính bằng đồng hồ thiết bị trừ mốc của máy chủ, nên đồng hồ thiết bị chạy chậm sẽ ra số âm. Kẹp mọi khoảng âm về "Đang hoạt động" — cách đọc an toàn nhất và không bao giờ hiện số vô lý.

---

## R7 — Các giá trị cấu hình

Tất cả qua `@ConfigurationProperties` (Nguyên tắc III cấm hard-code):

| Giá trị | Mặc định | Lý do |
|---|---|---|
| Chu kỳ quét (backend) | 20s | SC-002 đòi ≤ 20 giây để thấy người vừa mở app |
| Khoảng ân hạn "đang hoạt động" | 60s | Phải lớn hơn chu kỳ quét, nếu không sẽ nhấp nháy giữa hai lần quét; 60s cũng chính là khoảng ân hạn bấm-home của FR-007 |
| Thời gian giữ mốc | 30 ngày | Đủ để "Truy cập N ngày trước" có nghĩa, đủ ngắn để bảng không phình |
| Số id tối đa mỗi yêu cầu | 200 | Nhóm đông nhất cộng danh sách trò chuyện vẫn lọt; chặn client hỏi càn |
| Thời gian sống của cache quan hệ | 60s | Cân giữa tải Postgres và độ trễ khi quan hệ mới hình thành |
| Chu kỳ hỏi (frontend) | 20s | Khớp chu kỳ quét của backend; hỏi dày hơn không cho dữ liệu mới hơn |

**Ràng buộc bất biến giữa hai giá trị**: khoảng ân hạn PHẢI ≥ 2 × chu kỳ quét. Nếu không, một lần quét trượt sẽ đẩy người đang online sang trạng thái đã rời. Ghi rõ điều này thành kiểm tra lúc khởi động.
