# Rà soát bảo mật & hiệu năng — 2026-09-27

Ba lượt rà soát trong cùng ngày, trên nhánh `037-room-join-approval` (HEAD `a03c922` + working tree
chưa commit). Phần lớn đã được sửa cùng ngày — xem [mục 7](#7-kết-quả-sửa-2026-09-27); các mục
còn lại cần quyết định sản phẩm / vận hành.

Chỉ ghi vấn đề **mới**, không lặp lại các báo cáo trước:
[system-health-review-2026-07-31](system-health-review-2026-07-31.md),
[operations-risk-review-2026-08-04](operations-risk-review-2026-08-04.md),
đợt vá bảo mật 2026-09-23 và [db-review-2026-09-26](db-review-2026-09-26.md). Mã lỗi nối tiếp
các mã đã dùng (SEC-01…06, PERF-01…07).

**Cách kiểm chứng** — cột "Kiểm chứng" trong bảng dưới:
- **Tái hiện**: đã gọi thật vào backend dev (`localhost:8080`) hoặc đo thật. Mọi request thử đều chỉ đọc,
  hoặc gửi tới người nhận không tồn tại để không sinh dữ liệu (xem [mục 5](#5-phương-pháp--dữ-liệu-thử)).
- **Đọc code**: kết luận từ code, chưa gọi thử (thường vì gọi thử sẽ ghi dữ liệu).
- **Nguồn ngoài**: thông tin phiên bản/CVE, có dẫn nguồn.

## Mục lục

0. [Bảng tổng hợp](#0-bảng-tổng-hợp)
1. [Bảo mật — chi tiết](#1-bảo-mật--chi-tiết)
2. [Hiệu năng — chi tiết](#2-hiệu-năng--chi-tiết)
3. [Đã kiểm và ổn](#3-đã-kiểm-và-ổn)
4. [Chưa rà được](#4-chưa-rà-được)
5. [Phương pháp & dữ liệu thử](#5-phương-pháp--dữ-liệu-thử)
6. [Thứ tự sửa đề xuất](#6-thứ-tự-sửa-đề-xuất)
7. [Kết quả sửa (2026-09-27)](#7-kết-quả-sửa-2026-09-27)

---

## 0. Bảng tổng hợp

### Bảo mật

| Mã | Mức | Vấn đề | Kiểm chứng |
|----|-----|--------|-----------|
| SEC-07 | 🔴 | `/api/test/token` cấp token Centrifugo cho userId bất kỳ; `/api/test/publish` phát vào mọi kênh | Tái hiện (token) / Đọc code (publish) |
| SEC-08 | 🔴 | Upload ảnh/tệp làm backend hết bộ nhớ: ảnh "bom giải nén" + đọc cả tệp 210MB vào heap trước khi kiểm cỡ | Tái hiện (JVM riêng) / Đọc code |
| SEC-09 | 🔴 | Phó nhóm đá được trưởng nhóm, hạ trưởng nhóm xuống thành viên → nhóm mất chủ vĩnh viễn | Đọc code |
| SEC-10 | 🟠 | Token Centrifugo sống 24h, không `unsubscribe`: bị đá / bị thu hồi phiên vẫn nhận tin realtime (client sửa đổi) | Đọc code |
| SEC-11 | 🟠 | Các bản vá bảo mật đã làm nhưng chưa commit/deploy (Centrifugo history, thu hồi phiên…) | Tái hiện (`git status`) |
| SEC-12 | 🟠 | Người đã bị đá / đã rời vẫn sửa, huỷ nhắc hẹn và đóng bình chọn mình tạo | Đọc code |
| SEC-13 | 🟠 | Danh thiếp giả danh được người khác; `avatarUrl` tuỳ ý thành pixel theo dõi | Đọc code |
| SEC-14 | 🟡 | Thiếu `@Valid` lồng nhau: giới hạn độ dài của vị trí/danh thiếp/tệp không được kiểm | Tái hiện |
| SEC-15 | 🟡 | Spring Boot 3.3.5 hết hỗ trợ; Tomcat 10.1.31 dính 2 CVE DoS multipart | Nguồn ngoài |
| SEC-16 | 🟡 | Access token sống 7 ngày; đăng xuất không vô hiệu access token | Đọc code/config |
| SEC-17 | 🟡 | Đầu vào sai (JSON hỏng, sai method, đường dẫn lạ) trả 500 + stack trace ERROR | Tái hiện (dev + prod) |
| SEC-18 | 🟡 | "Bom chuông": mời vào cuộc gọi không giới hạn số người, không rate limit | Đọc code |
| SEC-19 | ⚪ | Dò tài khoản qua thời gian đăng nhập (12ms vs 77ms); rate limit login chỉ theo IP | Tái hiện |
| SEC-20 | ⚪ | nginx production thiếu HSTS / `nosniff` / `frame-ancestors`, lộ phiên bản | Tái hiện (prod) |
| SEC-21 | ⚪ | Bookmark bỏ qua mốc tham gia nhóm (029) → đọc được tin trước khi vào nhóm | Đọc code |
| SEC-22 | ⚪ | Link preview ghi nguyên URL trong tin nhắn vào log mức INFO | Đọc code |
| SEC-23 | ⚪ | Android bản release cho phép HTTP không mã hoá với mọi host | Đọc code |
| SEC-24 | ⚪ | `GET /api/notes?peerId=` tạo hội thoại DM (GET có tác dụng phụ); peer không tồn tại → 500 | Tái hiện |
| SEC-25 | ⚪ | Meeting/Task nhận `conversationId` và người tham gia tuỳ ý, không kiểm | Đọc code |
| SEC-26 | ⚪ | Mặc định, nội dung tin trong push đi qua máy chủ Google (FCM) | Đọc code |
| SEC-27 | ⚪ | (OPS-02 còn tồn) khoá Firebase nằm trong `src/main/resources` → bị đóng vào JAR | Tái hiện (file có mặt) |

### Hiệu năng

| Mã | Mức | Vấn đề | Kiểm chứng |
|----|-----|--------|-----------|
| PERF-08 | 🔴 | FE bắn thêm ~28 request prefetch mỗi lần đồng bộ danh sách — sau mỗi tin gửi, mỗi lần focus cửa sổ PC/web | Tái hiện (metrics + đo tải) |
| PERF-09 | 🟡 | `/info` không có transaction + N+1 → 13–15 lần mượn kết nối DB/request, p50 732ms khi đông | Tái hiện (đo tải) |
| PERF-10 | 🟡 | 19 job `@Scheduled` dùng chung 1 luồng — job đêm chặn job đổ chuông, nhắc hẹn, outbox | Tái hiện (metrics) |
| PERF-11 | 🟡 | Tìm kiếm toàn cục tỉ lệ với tổng số tin của người dùng: 2,47s ở 1 triệu tin | Tái hiện |
| PERF-12 | ⚪ | 26 partition `messages` (tạo sẵn tới 12/2027): planning 6–46ms khi kết nối mới | Tái hiện |
| PERF-13 | ⚪ | Index `sender_id_created_at` 56MB, 0 lượt dùng trên partition lớn nhất | Tái hiện |
| PERF-14 | ⚪ | `chat_screen.dart` phình 4.689 → 6.010 dòng, 56 `setState` (REG-03 xấu thêm) | Tái hiện |

---

## 1. Bảo mật — chi tiết

### SEC-07 · 🔴 `/api/test/*` còn sống trên production

[HealthController.java](../chat-backend/src/main/java/com/example/chat/health/HealthController.java)
có từ commit đầu tiên (`7cb1e13`), không có `@Profile`, nên chạy ở mọi môi trường. Mọi người đã đăng nhập:

- `GET /api/test/token?userId=X` ([dòng 31](../chat-backend/src/main/java/com/example/chat/health/HealthController.java:31))
  nhận **token kết nối Centrifugo mang danh người khác**. Đã gọi thử trên dev: 200 kèm token.
- `POST /api/test/publish?channel=…&text=…` ([dòng 36](../chat-backend/src/main/java/com/example/chat/health/HealthController.java:36))
  phát dữ liệu vào **bất kỳ kênh nào** (`chat:room:*`, `chat:dm:*`, `system:<userId>`) bằng API key
  server, vượt qua cấu hình `allow_publish_for_client: false`.

**Tác động:**
- FE coi publication không có `type` là tin nhắn (`centrifugo_service.dart` `_parseEvent`), rồi
  `ChatMessage.fromJson` ném `TypeError` vào stream của màn đang mở.
- 100 publication rác đẩy hết lịch sử khôi phục của kênh (`history_size: 100`), nên client nối lại
  sẽ mất khả năng khôi phục.
- Token mạo danh hiện chưa đọc được kênh nào, vì token kênh vẫn phải xin qua backend. Nhưng đây
  là bất biến bị phá: chỉ cần sau này bật tự đăng ký kênh cá nhân là thành lỗ đọc tin.

**Sửa:** xoá file (`/api/health` của `ServerHealthController` đã thay thế). Thêm IT: `/api/test/*` → 404.

### SEC-08 · 🔴 Upload làm backend hết bộ nhớ

**(a) Ảnh "bom giải nén" ở avatar** (người dùng + nhóm).
[AvatarImageProcessor.java:78](../chat-backend/src/main/java/com/example/chat/avatar/AvatarImageProcessor.java:78)
giải mã ảnh gốc đủ kích thước, không kiểm số điểm ảnh, và làm lại **4 lần** (4 cỡ).
- Kiểm chứng: PNG **746KB**, 16000×16000, cần 768MB để giải mã. Chạy đúng đoạn Thumbnailator đó trong
  JVM riêng: `-Xmx512m` → `OutOfMemoryError`; `-Xmx3g` → chạy qua, mất 2,2s.
- Heap backend production ≈ 70% × 1280MB ≈ 900MB. Một request chiếm gần hết heap, các request đồng
  thời khác nhận OOM. Ảnh 30000×30000 (vẫn < 5MB) thì chắc chắn vượt.

**(b) Đọc cả tệp vào heap trước khi kiểm cỡ.** `file.getBytes()` ở
[AvatarController.java:99](../chat-backend/src/main/java/com/example/chat/avatar/AvatarController.java:99)
và [AttachmentService.java:95](../chat-backend/src/main/java/com/example/chat/chat/attachment/AttachmentService.java:95),
trong khi multipart nhận tới 210MB (avatar chỉ cho 5MB nhưng kiểm *sau* khi đã đọc).
`RequestBody.fromBytes` ([MinioStorageClient.java:88](../chat-backend/src/main/java/com/example/chat/chat/attachment/MinioStorageClient.java:88))
chép thêm một bản nữa. Vài request 210MB song song là OOM. FE đã dùng presign nên
`POST /api/attachments` kiểu cũ không còn ai gọi.

**Sửa:**
- Đọc kích thước từ header ảnh (`ImageReader.getWidth/getHeight`) trước khi giải mã, từ chối nếu
  vượt khoảng 40 megapixel.
- Giải mã một lần rồi thu nhỏ dần.
- Kiểm `file.getSize()` trước `getBytes()`; đặt giới hạn multipart riêng cho avatar.
- Gỡ endpoint upload cũ.

### SEC-09 · 🔴 Phó nhóm đá / hạ quyền được trưởng nhóm

`blockMember` ([RoomMembershipService.java:495](../chat-backend/src/main/java/com/example/chat/chat/room/RoomMembershipService.java:495))
có hai luật: không chặn được trưởng nhóm, và phó nhóm không chặn được phó nhóm khác.
`kickMember` ([dòng 253](../chat-backend/src/main/java/com/example/chat/chat/room/RoomMembershipService.java:253))
và `changeRole` ([dòng 286](../chat-backend/src/main/java/com/example/chat/chat/room/RoomMembershipService.java:286))
**không có** hai luật đó — chỉ `verifyAdmin`.

**Tác động:**
- Phó nhóm đá được trưởng nhóm và các phó nhóm khác, hạ trưởng nhóm xuống thành viên.
- Đá trưởng nhóm xong, `conversations.created_by` vẫn trỏ tới người đã ra khỏi nhóm. Giải tán và
  chuyển quyền đều cần `verifyOwner`, nên **không ai làm được nữa**.
- `RoomOwnershipReassigner` chỉ chạy khi admin khoá tài khoản, không chạy lúc kick.

**Sửa:** áp đúng hai luật của `blockMember` cho `kickMember` và `changeRole`. Thêm IT cho cả hai.

### SEC-10 · 🟠 Token Centrifugo 24h và không có `unsubscribe`

- Token kết nối và token kênh đều sống `CENTRIFUGO_TOKEN_TTL_HOURS=24`. Centrifugo chỉ kiểm chữ ký
  và hạn, bản OSS không thu hồi được token.
- Cả backend **không có chỗ nào gọi `unsubscribe`**. Kick, chặn, giải tán nhóm chỉ publish sự kiện;
  app chính chủ tự huỷ đăng ký, còn client sửa đổi (hoặc web mở DevTools) thì tiếp tục nhận toàn bộ
  tin của nhóm, kể cả nối lại + khôi phục, tới khi token hết hạn.
- Khoá tài khoản / đổi mật khẩu ngắt bằng mã 3014
  ([CentrifugoClient.java:116](../chat-backend/src/main/java/com/example/chat/centrifugo/CentrifugoClient.java:116)).
  Mã này chỉ hiệu quả vì app `centrifuge-dart` tự bỏ token cache; client sửa đổi nối lại bằng token cũ.
- Không có `client.user_connection_limit`, và `/api/centrifugo/token` không rate limit: một người mở
  hàng nghìn kết nối là Centrifugo (192MB) hết bộ nhớ.

**Sửa:** hạ TTL cả hai loại token xuống 10–15 phút (client tự xin lại, backend kiểm quyền mỗi lần
cấp); gọi server API `unsubscribe` khi kick/chặn/giải tán; đặt `user_connection_limit`.

### SEC-11 · 🟠 Bản vá bảo mật chưa lên production

Working tree có 179 file sửa (+5.871 dòng) chưa commit, trong đó có các bản vá của đợt 2026-09-23 và
2026-09-26:
- Centrifugo `allow_history_for_client: false`: bản trong git vẫn là `true`, tức người ngoài đọc được
  lịch sử kênh riêng.
- Rò lịch sử 029, thu hồi phiên khi đổi mật khẩu, refresh token lưu dạng băm.

Nếu production build từ git thì các lỗ trên **vẫn đang mở**. Chưa kiểm được production đang chạy bản nào.

### SEC-12 · 🟠 Đã bị đá vẫn sửa nhắc hẹn, đóng bình chọn

`verifyCreatorOrRoomAdmin`
([RoomAccessGuard.java:147](../chat-backend/src/main/java/com/example/chat/chat/room/RoomAccessGuard.java:147))
thấy người gọi là người tạo thì cho qua **mà không kiểm còn là thành viên**. Các nơi gọi nó mà không kiểm
thành viên trước:
- [AppointmentService.java:175](../chat-backend/src/main/java/com/example/chat/chat/appointment/AppointmentService.java:175) (sửa) và dòng 263 (huỷ).
- [PollService.java:161](../chat-backend/src/main/java/com/example/chat/chat/poll/PollService.java:161) (đóng bình chọn).

(`NoteService` gọi `verifyMembership` trước nên không dính.)

**Tác động:** sửa nhắc hẹn ghi một **tin hệ thống vào nhóm** và đổi nội dung push nhắc hẹn tới cả
nhóm. Người đã bị đuổi vẫn còn một kênh ghi vào nhóm, không thời hạn.

**Sửa:** `verifyCreatorOrRoomAdmin` kiểm thành viên trước khi xét người tạo.

### SEC-13 · 🟠 Danh thiếp giả danh

[MessageService.java:179](../chat-backend/src/main/java/com/example/chat/chat/message/MessageService.java:179)
chỉ kiểm `contact.userId` tồn tại; `username`, `displayName`, `avatarUrl` lấy nguyên từ client, và
FE tải ảnh từ `avatarUrl` bất kỳ
([message_bubble_contact.dart:77](../chat_frontend/lib/features/chat/widgets/message_bubble_contact.dart:77)).

**Tác động:**
- Gửi được thẻ "Giám đốc X" với ảnh thật, nhưng bấm vào lại nhắn cho kẻ gian.
- `avatarUrl` trỏ về máy chủ ngoài → lộ IP và thời điểm online của mọi người xem tin.

**Sửa:** server tự điền snapshot từ bảng `users`, bỏ qua giá trị client gửi.

### SEC-14 · 🟡 Thiếu `@Valid` lồng nhau

`SendMessageRequest` ([DmDtos.java:27](../chat-backend/src/main/java/com/example/chat/chat/dm/DmDtos.java:27)):
ba trường `attachment`, `contact`, `location` không có `@Valid`, nên `@Size` bên trong `LocationRef`
(200/500), `ContactRef` (40/120/255/500), `AttachmentSendRef` (40) **không bao giờ chạy**.
Dữ liệu vào `metadata` jsonb không trần độ dài; nginx cho body tới 210MB.

**Tái hiện:** nhãn vị trí 300 ký tự → lọt qua kiểm tra, chỉ bị chặn ở bước "không tìm thấy người nhận"
(404). Đối chứng: tin chữ 4001 ký tự → 400 `VALIDATION_FAILED`. Quét mọi record DTO: chỉ
`SendMessageRequest` dính.

**Sửa:** thêm `@Valid` cho 3 trường; thêm IT.

### SEC-15 · 🟡 Nền tảng hết hỗ trợ và CVE

- Spring Boot 3.3 [hết hỗ trợ OSS từ 30/06/2025](https://spring.io/blog/2025/06/19/spring-boot-3-3-13-available-now/);
  dự án ở 3.3.5 (`chat-backend/pom.xml:10`).
- Tomcat 10.1.31 đi kèm dính [CVE-2025-48988](https://github.com/advisories/GHSA-h3gc-qfqq-6h8f) và
  [CVE-2025-52520](https://www.openwall.com/lists/oss-security/2025/07/10/12): DoS qua upload multipart,
  vá ở 10.1.43 ([danh sách lỗ Tomcat 10](https://tomcat.apache.org/security-10.html)).
  Multipart chỉ được parse sau filter xác thực, nên người đã đăng nhập khai thác được.

**Sửa:** ghim `tomcat.version` ≥ 10.1.43 ngay; lên kế hoạch nâng Spring Boot. Chưa có công cụ quét phụ
thuộc (osv-scanner/trivy) — nên thêm vào CI.

### SEC-16 · 🟡 Access token sống 7 ngày

`.env.example` đặt `APP_JWT_TTL_MINUTES=10080`. Đăng xuất chỉ xoá refresh token; access token vẫn gọi
API tới hết 7 ngày (filter thu hồi chỉ chặn khi khoá tài khoản / đổi mật khẩu). Đã có sẵn luồng refresh
nên hạ được xuống 15–60 phút. Cần kiểm giá trị trong `.env` thật trên máy chủ.

### SEC-17 · 🟡 Đầu vào sai → 500 + stack trace

`@ExceptionHandler(Exception.class)`
([GlobalExceptionHandler.java:53](../chat-backend/src/main/java/com/example/chat/common/GlobalExceptionHandler.java:53))
bắt cả `NoResourceFoundException`, `HttpMessageNotReadableException`,
`HttpRequestMethodNotSupportedException`, `HttpMediaTypeNotSupportedException`… → 500 kèm log ERROR
đầy stack trace.

**Tái hiện:**
- Dev: JSON hỏng vào `/api/auth/refresh` (không cần token), `DELETE /api/auth/login`, sai Content-Type,
  `/foo` → đều 500.
- Production: `https://chat.sync.greentomatoes.online//api/me` → 500.

**Tác động:** ai cũng bơm được log ERROR (nhiễu cảnh báo, đẩy log thật ra khỏi vòng xoay 150MB);
metric 5xx mất ý nghĩa.

**Sửa:** kế thừa `ResponseEntityExceptionHandler` hoặc thêm handler trả 400/404/405/413/415.

### SEC-18 · 🟡 "Bom chuông" qua lời mời cuộc gọi

`InviteRequest.userIds` ([CallDtos.java:27](../chat-backend/src/main/java/com/example/chat/chat/call/CallDtos.java:27))
không `@Size`; `POST /api/calls/{id}/invite` không rate limit. Người trong cuộc gọi mời được bất kỳ ai
(kể cả tài khoản đã khoá), mời lại người vừa từ chối
([CallLifecycleService.java:301](../chat-backend/src/main/java/com/example/chat/chat/call/CallLifecycleService.java:301)).
Mỗi lượt làm điện thoại người nhận đổ chuông.

**Sửa:** `@Size(max = max-participants)`, rate limit theo người, bỏ qua tài khoản đã khoá.

### SEC-19 → SEC-27 · Mức thấp

| Mã | Chi tiết | Sửa |
|----|----------|-----|
| SEC-19 | Login với user không tồn tại trả sau 12ms, tồn tại sau 77ms (BCrypt) — đo thật ([AuthService.java:70](../chat-backend/src/main/java/com/example/chat/auth/AuthService.java:70)). Rate limit login 5/phút chỉ theo IP: văn phòng chung NAT dễ tự khoá nhau, không giới hạn theo tài khoản | Băm mật khẩu giả khi không có user; thêm giới hạn theo username |
| SEC-20 | `chat.sync.greentomatoes.online` không có HSTS, `X-Content-Type-Options`, `X-Frame-Options`/CSP `frame-ancestors`; header `server: nginx/1.31.6` | Thêm vào [nginx.conf](../nginx.conf): `server_tokens off`, HSTS, `nosniff`, `frame-ancestors 'self'` |
| SEC-21 | Bookmark chỉ lọc `history_cleared_at`, không lọc mốc tham gia nhóm ([MessageBookmarkRepository.java:36](../chat-backend/src/main/java/com/example/chat/chat/bookmark/MessageBookmarkRepository.java:36)). Thành viên mới lấy id tin cũ từ `replyToMessageId` → bookmark → đọc toàn văn + tệp. Chỗ sót của đợt vá 09-23 | Áp `RoomHistoryVisibility` cho `setBookmark` và `list` |
| SEC-22 | [LinkPreviewService.java:42](../chat-backend/src/main/java/com/example/chat/chat/linkpreview/LinkPreviewService.java:42) log nguyên URL ở INFO (link Google Docs chia sẻ, link đặt lại mật khẩu…) | Hạ DEBUG hoặc chỉ log host |
| SEC-23 | [AndroidManifest.xml:63](../chat_frontend/android/app/src/main/AndroidManifest.xml:63) `usesCleartextTraffic="true"` cho mọi host ở bản release — bản cài on-prem chạy http là mật khẩu/token đi dạng rõ | `network_security_config` chỉ mở cho host LAN cụ thể |
| SEC-24 | `GET /api/notes?peerId=X` gọi `dmProvisioning.getOrCreate` ([NoteService.java:272](../chat-backend/src/main/java/com/example/chat/chat/note/NoteService.java:272)) → GET tạo hội thoại DM; `peerId` không tồn tại → 500 (FK) | Chỉ tra, không tạo; peer không tồn tại → 404 |
| SEC-25 | `MeetingService.createMeeting` / `TaskService.createTask` nhận `conversationId` + danh sách người tuỳ ý, không kiểm thành viên / tồn tại. Hiện chưa có đường đọc theo hội thoại nên chưa thành lỗ | Kiểm khi tạo |
| SEC-26 | `previewMessage` mặc định `true` → nội dung tin trong push đi qua FCM (Google). Người dùng tắt được trong cài đặt | Ghi rõ trong tài liệu giao khách on-prem; cân nhắc mặc định tắt với bản on-prem |
| SEC-27 | `chat-backend/src/main/resources/firebase-service-account.json` có mặt → `Dockerfile` `COPY src` → nằm trong JAR/image giao khách (OPS-02 từ 08-04 vẫn mở) | Xoá khỏi `resources`, chỉ nạp qua `FIREBASE_CREDENTIALS` |

---

## 2. Hiệu năng — chi tiết

### PERF-08 · 🔴 FE prefetch nhân tải ×28

Mỗi lần `triggerBackgroundSync()` chạy, `_applyServerList` gọi
`_preFetchTopConversations` ([conversations_notifier.dart:225](../chat_frontend/lib/features/chat/state/conversations_notifier.dart:225)):
3 request (bookmarks, meetings, tasks) + 5 hội thoại × 5 request (tin, info, media, files, links)
= **28 request**, không chống lặp, không hạn thời gian.

`triggerBackgroundSync()` được gọi từ khoảng 20 chỗ, trong đó:
- **Sau mỗi tin gửi thành công** — `afterDelivered` ([outbox_dispatcher.dart:51](../chat_frontend/lib/features/chat/outbox/outbox_dispatcher.dart:51)).
- **Mỗi lần cửa sổ PC/web được focus lại** — `setDesktopFocused` → `resumed`
  ([focus_tracker.dart:37](../chat_frontend/lib/core/utils/focus_tracker.dart:37)) → listener
  ([global_chat_listener.dart:139](../chat_frontend/lib/features/chat/global_chat_listener.dart:139)).
  Người dùng văn phòng chuyển cửa sổ hàng trăm lần mỗi ngày.
- App mở lại, đổi mạng, nhiều sự kiện realtime.

**Bằng chứng:**
- Metrics backend dev sau 1h56m chạy: 31.044 request, **~84%** thuộc nhóm prefetch; media/files/links
  mỗi loại ≈ 5 × số lần `GET /api/conversations` (966).
- Đo đồng thời (chỉ đọc) 30 người focus cùng lúc:

| Kịch bản | Số request | Thời gian | p50 | p95 | max |
|---|---|---|---|---|---|
| Như hiện tại (có prefetch) | 590 | 3,0s | 168ms | 562ms | 1.167ms |
| Chỉ 2 request thiết yếu | 60 | 0,41s | 249ms | 306ms | 341ms |

Có request chờ kết nối DB tới 454ms. Prefetch làm tổng thời gian xử lý gấp ~7 lần.

**Sửa:**
- Chỉ prefetch khi tập 5 hội thoại đầu đổi (khoá theo `conversationId` + `lastMessageId`, hạn vài phút).
- Bỏ bookmarks/meetings/tasks khỏi đường đồng bộ.
- `afterDelivered` chỉ cập nhật dòng hội thoại tại máy.
- Focus cửa sổ chỉ đồng bộ nếu đã mất focus quá N giây.

### PERF-09 · 🟡 `/info`: N+1 và mượn kết nối liên tục

`ConversationInfoService.getInfo` ([dòng 64](../chat-backend/src/main/java/com/example/chat/chat/conversation/info/ConversationInfoService.java:64))
không có `@Transactional`, lại gọi `userRepo.findById` trong vòng lặp top thành viên
([dòng 192](../chat-backend/src/main/java/com/example/chat/chat/conversation/info/ConversationInfoService.java:192)),
cộng 3 `COUNT(*)`. Mỗi request mượn kết nối DB khoảng 13–15 lần, và dưới tải mỗi lần đều phải xếp hàng.

- Từng query chỉ ~0,3ms (EXPLAIN trên nhóm thật lớn nhất); dưới tải đo được p50 **732ms**.
- Cả backend chỉ có 15 chỗ `@Transactional(readOnly = true)` — service đọc khác cùng kiểu.
- `MeetingService.findMyMeetings` cũng N+1 (1 query người tham gia / cuộc họp).

**Sửa:** `@Transactional(readOnly = true)` cho service đọc; nạp user theo lô (`findAllById`).

### PERF-10 · 🟡 Một luồng cho mọi job định kỳ

Metrics: `executor_pool_size_threads{name="taskScheduler"} = 1`, 19 job xếp hàng. Job đêm
(`MessageGcJob`, `AttachmentGcJob` xoá MinIO với trần 5s/lệnh, `MyDocumentsExpiryJob`…) chạy lâu thì
`CallRingTimeoutJob` (5s), `AppointmentScheduler` (30s), `OutboxEventScheduler` (5s) phải chờ.
Comment trong `PresenceScanScheduler` đã thừa nhận việc dùng chung luồng.

**Sửa:** `spring.task.scheduling.pool.size: 4`. Đây là property, không phải bean, nên không phạm lý do
trong comment của `PresenceScanScheduler`. Job `fixedDelay` vẫn không chạy chồng lên chính nó.

### PERF-11 · 🟡 Tìm kiếm toàn cục tỉ lệ với tổng số tin

| Người dùng | Từ khoá | Thời gian |
|---|---|---|
| Trong hội thoại 1 triệu tin (dữ liệu perf) | không khớp | 2,47s |
| Như trên | "tin" | 0,89s |
| Người thật, 50 hội thoại / 599 tin | không khớp | 47ms |

Hôm nay ổn, nhưng tăng tuyến tính và mỗi lượt giữ 1 kết nối DB; khoảng 30 người tìm cùng lúc là chiếm
hết pool (30). Rate limit 15/phút/người không chặn được việc nhiều người tìm cùng lúc.
Thiết kế LATERAL + `strpos` là quyết định có chủ ý (xem db-review) — hướng xử lý nên là giới hạn
khoảng thời gian mặc định hoặc chỉ mục full-text, không đổi lại `LIKE`.

### PERF-12 → PERF-14 · Mức thấp

| Mã | Chi tiết |
|----|----------|
| PERF-12 | `messages` có 26 partition, tạo sẵn tới 12/2027 (scheduler chỉ cần +3 tháng). Truy vấn tra theo id không lọc `created_at`: planning 6–46ms khi kết nối mới, ~0,5ms khi đã ấm. Gắn với PERF-06 |
| PERF-13 | `messages_y2026m06_sender_id_created_at_idx` 56MB, `idx_scan = 0` trên DB dev — chi phí ghi thường trực. Gắn với PERF-07; cần số liệu prod trước khi bỏ |
| PERF-14 | `chat_screen.dart` 6.010 dòng, 56 `setState` (07-31: 4.689 dòng) |

---

## 3. Đã kiểm và ổn

- **Vượt xác thực bằng biến thể đường dẫn** (`//`, `..;`, `%2e%2e`, `;x=1`…): không vào được
  controller, chỉ ra 500 (xem SEC-17).
- **IDOR đọc:** 24 endpoint gọi bằng tài khoản ngoài nhóm → đều 403. Gồm info, media, files, links,
  texts, voices, tin nhắn (cả `around`), ghim, cài đặt, yêu cầu tham gia, danh sách chặn, link tệp,
  cuộc gọi, ghi chú, owned-rooms, token kênh `chat:room`/`typing:room`/`system`/`chat:self` người khác.
- **Lách qua DM:** 10 biến thể (peerId là chính mình, là id nhóm, là dm-key ghép…) → bị chặn.
- **Endpoint ghi đọc code:** thẻ phân loại, tuỳ chọn hội thoại, đã đọc/chưa đọc, ghi chú, ghim, cảm xúc,
  bookmark, sửa nhóm, cài đặt nhóm, avatar nhóm, duyệt thành viên (037), toàn bộ API admin đều kiểm quyền.
- **SQL:** không có câu ghép chuỗi từ dữ liệu người dùng.
- **Tệp:** link tải ép `Content-Disposition: attachment`; object key không dùng tên tệp thô; proxy GIF
  chặn IP nội bộ.
- **Frontend:** chỉ biến URL `http(s)` thành link và hiển thị nguyên URL (không `javascript:`, không link
  đội lốt); cập nhật app chỉ mở trình duyệt, không tự chạy bộ cài; FE không log token.
- **Bí mật:** `license_private.key` và khoá Firebase gốc không bị git track; gói on-prem không chép
  `scripts/` nguyên thư mục; bản web không có source map hay bí mật; `SecretsGuard` chặn placeholder dev
  ở profile prod.
- **Độ trễ đơn lẻ:** 10–80ms trên dev, kể cả hội thoại 1 triệu tin.

## 4. Chưa rà được

- Test tải ghi bằng k6 (`scripts/loadtest`) — ghi tin thật và phải khởi động lại backend với
  `APP_RATELIMIT_ENABLED=false`, cần đồng ý trước.
- Code riêng iOS / macOS / Windows (Share Extension, CallKit, trình cài đặt).
- Production: chỉ đọc header bằng HEAD. `chat.sync.greentomatoes.online` không truy cập được lúc rà.
- `POST /api/test/publish` chưa gọi thử (đọc code).

## 5. Phương pháp & dữ liệu thử

- Token thử ký bằng secret placeholder dev (`dev-only-secret-please-change-min-32bytes`) — backend dev
  (`make backend`) không nạp `.env`. Dùng user có sẵn trong DB dev (`u_perf_1`, `u_perf_155`,
  `u_3ad91c45f4a2`, 30 user nhiều hội thoại nhất cho đo tải).
- Mọi request thử là GET, hoặc gửi tới người nhận không tồn tại. Ngoại lệ duy nhất: `GET /api/notes?peerId=`
  đã vô tình tạo 1 DM rỗng `u_3ad91c45f4a2_u_perf_1` (chính là SEC-24) — **đã xoá** ngay (2 dòng
  `conversation_members` + 1 dòng `conversations`, 0 tin nhắn).
- Số liệu hiệu năng đo trên backend dev: pool 10 kết nối (prod 30), JIT `-XX:TieredStopAtLevel=1`.
  Số tuyệt đối trên prod sẽ tốt hơn, hình dạng vấn đề là như nhau.
- Metrics lấy từ `http://localhost:8081/actuator/prometheus`.

## 6. Thứ tự sửa đề xuất

1. **SEC-07** — xoá `HealthController` (vài phút).
2. **SEC-11** — commit + deploy các bản vá đang treo.
3. **SEC-09, SEC-12** — chặn kick/hạ quyền trưởng nhóm; kiểm thành viên cho nhắc hẹn/bình chọn.
4. **SEC-08** — chặn ảnh bom giải nén, kiểm cỡ trước khi đọc tệp.
5. **PERF-08** — sửa prefetch FE (kéo theo PERF-09 bớt áp lực).
6. **SEC-10** — hạ TTL token Centrifugo, thêm `unsubscribe`, giới hạn kết nối.
7. **SEC-15** — ghim Tomcat ≥ 10.1.43.
8. **SEC-13, SEC-14, SEC-17, SEC-18, PERF-10** — nhóm sửa nhỏ, mỗi mục vài dòng + test.
9. Các mục ⚪ còn lại.

---

## 7. Kết quả sửa (2026-09-27)

Chưa commit. Test backend chạy trên một bản sao mã nguồn (không đụng backend dev đang chạy).

### Đã sửa

| Mã | Thay đổi | Test |
|----|----------|------|
| SEC-07 | Xoá `HealthController`; cập nhật api.md, setup.md, deployment.md, runbook dùng `/api/health` và Server API Centrifugo | `ClientErrorResponsesIT` — `/api/test/*` → 404 |
| SEC-08 | Avatar: đọc kích thước từ header, từ chối > 100MP, giải mã **một lần** có giảm mẫu, giữ hướng xoay EXIF; kiểm cỡ trước khi đọc tệp; rate limit 10/phút. Attachment: upload multipart đẩy lên MinIO **theo luồng** (`StorageClient.upload(InputStream)`), kích thước ảnh đọc từ header thay vì `ImageIO.read` (chỗ bom thứ hai, tìm thấy lúc sửa — cũng dính đường nhập GIF) | `AvatarImageProcessorTest$OversizedImages`, `AttachmentServiceTest$ImageSizeFromHeader`; thực nghiệm JVM 256MB: ảnh 81MP xử lý trong 0,57s, ảnh bom bị từ chối sau 134ms |
| SEC-09 | `verifyCanActOn` dùng chung cho kick / đổi vai trò / chặn: không động được trưởng nhóm, phó nhóm không động được phó nhóm khác (vẫn tự hạ mình được) | `RoomMemberManagementIT` +6 test |
| SEC-10 | `CentrifugoClient.unsubscribe` + `RoomChannelEviction` cắt khỏi `chat:room` / `typing:room` sau commit khi kick / chặn / rời; TTL token đổi sang `CENTRIFUGO_TOKEN_TTL_MINUTES` (mặc định 15); `client.user_connection_limit: 20` | `CentrifugoClientTest`, `RoomMemberManagementIT` (kick gọi unsubscribe; Centrifugo lỗi thì kick vẫn thành công) |
| SEC-12 | `verifyCreatorOrRoomAdmin` kiểm thành viên trước khi xét người tạo | `AppointmentControllerIT` (sửa + huỷ), `PollControllerIT` (đóng) |
| SEC-13 | Danh thiếp lấy username / tên / ảnh từ hồ sơ thật, bỏ qua giá trị client | `DmServiceContactIT` |
| SEC-14 | `@Valid` cho `attachment` / `contact` / `location` | `DmControllerIT$Send$Validation` +2 |
| SEC-15 | Ghim `tomcat.version` 10.1.60 (vá CVE-2025-48988 / 52520) | Toàn bộ suite backend |
| SEC-17 | Handler 400 / 404 / 405 / 413 / 415 cho lỗi phía client | `ClientErrorResponsesIT` |
| SEC-18 | Mời gọi: trần = `max-participants`/lượt, bỏ qua tài khoản khoá, rate limit 10/phút | `CallControllerIT$Invite` +2 |
| SEC-19 | `PasswordHasher.spendMatchTime` khi username không tồn tại | `AuthServiceTest` |
| SEC-20 | nginx: `server_tokens off`, HSTS, `nosniff`, `X-Frame-Options`, `frame-ancestors`, `Referrer-Policy` | `nginx -t` với chứng chỉ tạm |
| SEC-21 | Không bookmark được tin trước mốc tham gia nhóm | `BookmarkControllerIT` |
| SEC-22 | Link preview: URL / tiêu đề xuống DEBUG, INFO chỉ còn host | — |
| SEC-24 | GET bảng ghi chú theo `peerId` không tạo DM; `peerId` lạ → 404, chính mình → 400 | `NoteControllerIT` +2 |
| SEC-25 | Họp / nhiệm vụ: kiểm thành viên hội thoại, người được mời / giao tồn tại, trần độ dài | `MeetingControllerIT` +2, `TaskControllerIT` (mới) |
| PERF-08 | FE: prefetch mỗi hội thoại / dữ liệu công việc tối đa 5 phút một lần; focus lại cửa sổ mà realtime chưa rớt thì không đồng bộ lại | `conversations_notifier_prefetch_test.dart` (đỏ trên code cũ: 3 lần gọi thay vì 1) |
| PERF-09 | `/info` chạy trong `@Transactional(readOnly = true)`, nạp user theo lô | Suite backend |
| PERF-10 | `spring.task.scheduling.pool.size: 4` (`APP_SCHEDULING_POOL_SIZE`) | Suite backend |
| PERF-15 | FE: hoạt ảnh 3 chấm "đang soạn tin" (`TypingIndicator`) chỉ chạy khi có người gõ. Trước đây nó luôn chạy dù không hiện gì → màn chat đứng yên vẫn vẽ lại liên tục (tốn pin, máy ấm) | `typing_indicator_test.dart` +3 (đỏ trên code cũ); đo trên Vsmart Live, 3 giây đứng yên: 179 → 0 khung |

**Khi triển khai:**
- `.env` trên máy chủ: biến cũ `CENTRIFUGO_TOKEN_TTL_HOURS` không còn được đọc (mặc định 15 phút).
- Nạp lại `centrifugo-config/config.json` (restart Centrifugo) và `nginx.conf` (`nginx -s reload`).
- File cấu hình Centrifugo dev trong submodule `centrifugo/` không được sửa — thêm `user_connection_limit` bằng tay nếu dùng.
- App cũ gửi danh thiếp vẫn chạy (server bỏ qua trường thừa); app gọi kick / đổi vai trò lên
  trưởng nhóm sẽ nhận mã lỗi mới ở trên.

### Chưa sửa — cần quyết định

| Mã | Vì sao chưa |
|----|-------------|
| SEC-11 | Commit + deploy là việc của người vận hành |
| SEC-16 | Hạ TTL access token cần kiểm luồng nghe máy / push khi app bị tắt hẳn trên mobile |
| SEC-19 (phần 2) | Giới hạn đăng nhập theo tài khoản đánh đổi với nguy cơ bị khoá tài khoản có chủ đích |
| SEC-23 | Bản cài on-prem chạy http trong LAN có thể cần cleartext — cần danh sách host |
| SEC-26 | Mặc định ẩn nội dung trong push là quyết định sản phẩm |
| SEC-27 | Gói on-prem cố ý kèm khoá Firebase (push dùng chung dự án) — cần quyết mô hình push |
| PERF-11 | Đổi cách tìm kiếm (giới hạn khoảng thời gian / full-text) là thay đổi sản phẩm |
| PERF-12, PERF-13 | Cần số liệu production trước khi đụng partition / index |
| PERF-14 | Tách `chat_screen.dart` là việc riêng — và **không cần vì hiệu năng**, xem đo máy thật bên dưới |

### Đo màn chat trên máy thật (Vsmart Live — Snapdragon 675, 4GB, 60Hz)

Chế độ profile, 300 tin, dữ liệu giả lập. Mỗi khung có 16,7ms.

| Tình huống | Dựng giao diện: TB / tệ nhất | Khung trễ khi dựng | Vẽ (raster) TB | Khung trễ khi vẽ |
|---|---|---|---|---|
| ~10 sự kiện realtime/giây | 1,6 / 18ms | 0–1 | 4,0ms | 0–1 |
| Cuộn | 1,2 / 13ms | 0 | 6,5ms | ~0,5–1% |
| Cuộn + sự kiện | 1,8 / 18–32ms | 2 | 5,5–6,4ms | ~1% |

- Phần dựng giao diện (phần mà tách `chat_screen.dart` cải thiện) chỉ 1–2ms/khung → không phải
  nút thắt. Giật nhẹ ~1% khi cuộn nằm ở phía vẽ (GPU).
- **Bẫy khi đo:** trong `integration_test` với `framePolicy = fullyLive`, lúc `tester.pump(duration)`
  đang chờ — hoặc sau bất kỳ khung nào không do `pump` xin — binding test tự gọi
  `platformDispatcher.scheduleFrame()` sau mỗi khung → vẽ liên tục dù app đứng yên. Muốn đo "đứng
  yên" phải chờ bằng `Future.delayed` và đếm khung bằng `addPersistentFrameCallback`, không tin
  `frame_count` của `watchPerformance`.

