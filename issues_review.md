# Báo Cáo Đánh Giá & Danh Sách Vấn Đề (Issues Review) — App Chat

Tài liệu này tổng hợp toàn bộ các lỗi logic, lỗ hổng hiệu năng, rủi ro bảo mật và vi phạm chất lượng code được phát hiện bởi Technical Lead trong cuộc rà soát dự án.

---

## 🔴 PHẦN 1: CÁC LỖI LOGIC, HIỆU NĂNG & BẢO MẬT (ACTIVE BUGS)

### 1. Quét toàn bộ phân vùng PostgreSQL (Partition Full Table Scan)
* **Vị trí file:** 
  * Định nghĩa repository: [MessageRepository.java](chat-backend/src/main/java/com/example/chat/chat/message/MessageRepository.java)
  * Gọi JPA mặc định: [ConversationsService.java](chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationsService.java), [ConversationInfoService.java](chat-backend/src/main/java/com/example/chat/chat/conversation/info/ConversationInfoService.java), [BookmarkService.java](chat-backend/src/main/java/com/example/chat/chat/bookmark/BookmarkService.java), [PinService.java](chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java)
  * Implement JDBC hiện tại: [MessageRepositoryImpl.java](chat-backend/src/main/java/com/example/chat/chat/message/MessageRepositoryImpl.java)
* **Chi tiết lỗi:** 
  Bảng `messages` đã được cấu hình phân vùng theo tháng bằng range partition trên cột `created_at` (file `V27__partition_messages.sql`). Tuy nhiên, nhiều service trong Spring Boot vẫn gọi JPA `messageRepo.findById(messageId)` hoặc `messageRepo.findAllById(ids)` dẫn đến câu lệnh SQL chỉ chứa điều kiện `WHERE id = ?`. Không có cột `created_at`, PostgreSQL buộc phải thực hiện quét tuần tự (Sequential Scan) qua tất cả phân vùng.
  Đồng thời, file `MessageRepositoryImpl.java` hiện tại khi implement `jdbcFindById` và `jdbcFindAllById` cũng chỉ lọc theo `id` mà không chèn cột phân vùng.
* **Cách khắc phục:**
  1. Thay thế các lệnh gọi JPA `findById` / `findAllById` sang JDBC tùy chỉnh: `jdbcFindById` / `jdbcFindAllById`.
  2. Trong `MessageRepositoryImpl.java`, viết helper giải mã timestamp từ ULID `id` (10 ký tự đầu Crockford Base32) để sinh ra `Instant` tương ứng.
  3. Bổ sung điều kiện lọc `AND created_at = :createdAt` cho truy vấn đơn và xây dựng dynamic SQL lọc theo cặp `(id, created_at)` cho truy vấn danh sách nhằm cho phép PostgreSQL thực hiện **partition pruning**.
  4. Sửa logic xóa cứng tin nhắn trong [MessageGcJob.java](chat-backend/src/main/java/com/example/chat/chat/message/MessageGcJob.java) tương tự để tránh quét toàn phân vùng khi dọn dẹp rác.

### 2. Rò rỉ dữ liệu Refresh Token cũ (Expired Refresh Token Leak)
* **Vị trí file:** [RefreshTokenRepository.java](chat-backend/src/main/java/com/example/chat/auth/RefreshTokenRepository.java)
* **Chi tiết lỗi:** 
  Cơ chế Refresh Token đã được thêm vào hệ thống (migration `V22__add_refresh_tokens.sql`) và repository đã có hàm `deleteExpired(Instant now)` nhưng không có bất cứ tiến trình chạy ngầm nào gọi đến hàm này.
* **Cách khắc phục:**
  Tạo một job chạy ngầm `@Scheduled` (ví dụ class `RefreshTokenGcJob` chạy hàng ngày lúc nửa đêm) để gọi `refreshTokenRepository.deleteExpired(Instant.now())` dọn dẹp các token hết hạn khỏi database.

### 3. Xung đột race condition của Schedulers (Scheduler Concurrency Race)
* **Vị trí file:** 
  * [OutboxEventScheduler.java](chat-backend/src/main/java/com/example/chat/common/outbox/OutboxEventScheduler.java)
  * [BackgroundTaskScheduler.java](chat-backend/src/main/java/com/example/chat/common/task/BackgroundTaskScheduler.java)
* **Chi tiết lỗi:** 
  Cả hai scheduler đều thực hiện query các tác vụ `PENDING`/`FAILED` bằng câu lệnh SELECT thông thường rồi duyệt qua để xử lý. Khi scale ngang hệ thống chạy từ 2 node backend trở lên, hai máy sẽ cùng kéo lên các hàng tác vụ giống nhau tại một thời điểm dẫn đến xử lý trùng lặp.
* **Cách khắc phục:**
  Sử dụng câu lệnh native SQL kết hợp cơ chế khóa dòng của PostgreSQL: `FOR UPDATE SKIP LOCKED` khi truy vấn từng phần tử trong transaction (`processEvent` / `processTask`) để đảm bảo một dòng đang được xử lý sẽ lập tức được khóa và bỏ qua bởi các server khác.

### 4. Gửi tin nhắc lịch hẹn bỏ qua Transactional Outbox (Outbox Bypass)
* **Vị trí file:** [AppointmentScheduler.java](chat-backend/src/main/java/com/example/chat/chat/appointment/AppointmentScheduler.java)
* **Chi tiết lỗi:** 
  Hàm `triggerAppointment` thực hiện lưu tin nhắn hệ thống nhắc hẹn vào DB rồi gọi trực tiếp `centrifugo.publish` để đẩy realtime mà không ghi nhận sự kiện qua bảng `outbox`. Nếu lúc đó Centrifugo bị ngắt kết nối tạm thời, sự kiện nhắc hẹn này sẽ bị mất và client online không bao giờ nhận được thông báo.
* **Cách khắc phục:**
  Thay đổi lệnh gọi gửi realtime trực tiếp thành `outboxService.saveEvent(channel, systemPayload)` để đảm bảo sự kiện đi qua Outbox và có thể tự động thử lại khi Centrifugo hoạt động bình thường.

### 5. Lỗi ẩn chỉ báo Đã đọc của đối phương khi mở Chat (DM Read Receipt Display Bug)
* **Vị trí file:** [chat_screen.dart](chat_frontend/lib/features/chat/chat_screen.dart)
* **Chi tiết lỗi:** 
  Khi user bắt đầu mở một cửa sổ chat DM mới, hàm `_setActivePeer()` thực hiện gọi API lấy thông tin hội thoại (`getConversationInfoByPeer`) nhưng chỉ cập nhật tên/avatar hiển thị của đối phương mà quên đồng bộ các trường `peerLastReadMessageId`/`peerLastReadMessageTs` vào map `_membersReadPositions`. Hậu quả là chỉ báo đã đọc của đối phương không được hiển thị cho đến khi đối phương có hành động đọc tin mới đẩy realtime qua WebSocket.
* **Cách khắc phục:**
  Trong `_setActivePeer()`, bổ sung logic gán trạng thái đọc khởi tạo:
  ```dart
  if (info.peerLastReadMessageId != null) {
    _membersReadPositions[widget.peerId] = (
      messageId: info.peerLastReadMessageId!,
      ts: info.peerLastReadMessageTs ?? 0,
    );
  }
  ```

### 6. Lỗ hổng bảo mật rò rỉ kênh Centrifugo (Subscription Security Leak) — [ĐÃ KHẮC PHỤC TRIỆT ĐỂ]
* **Vị trí file:** [centrifugo_service.dart](chat_frontend/lib/services/centrifugo_service.dart)
* **Chi tiết lỗi:** 
  Hệ thống đăng ký kênh DM `chat:dm:{minUserId}_{maxUserId}` mà không có channel-level subscribe token. Bất kỳ client nào có JWT kết nối hợp lệ đều có thể tự ý subscribe và nghe trộm tin nhắn của các kênh DM thuộc về người dùng khác.
* **Cách khắc phục:**
  Cấu hình backend Spring Boot để sinh subscribe token khi client yêu cầu và cấu hình `SubscriptionConfig` trong Flutter truyền callback `getToken` để xin token trước khi subscribe vào các kênh nhạy cảm.
* **Trạng thái khắc phục:** Đã khoá quyền subscribe tự do đối với các namespace `typing` và `system` trên Centrifugo, đồng thời refactor backend Spring Boot loại bỏ coupling prefix `u_`, đưa hệ thống về trạng thái bảo mật tối đa.

### 7. Dùng SharedPreferences làm cache tin nhắn cục bộ (Offline Cache Anti-pattern)
* **Vị trí file:** [local_cache_service.dart](chat_frontend/lib/services/local_cache_service.dart)
* **Chi tiết lỗi:** 
  Sử dụng `SharedPreferences` để lưu danh sách 50 tin nhắn gần nhất dưới dạng chuỗi JSON thô được mã hóa/giải mã đồng bộ qua `jsonEncode` và `jsonDecode`. Việc này chạy trên Main Thread gây nghẽn I/O và giật lag giao diện (UI jank) khi tần suất tin nhắn đến cao.
* **Cách khắc phục:**
  Chuyển sang sử dụng cơ sở dữ liệu nhúng bất đồng bộ chuyên dụng như **Isar** hoặc **Hive**.

---

## 🟡 PHẦN 2: CHẤT LƯỢNG MÃ NGUỒN (CODE QUALITY REVIEW)

### 1. Vi phạm quy ước Toast UI của Frontend
* **Vị trí file:** [appointment_dialog.dart](chat_frontend/lib/features/chat/widgets/appointment_dialog.dart)
* **Vi phạm:** Dòng 133-138 đang gọi `ScaffoldMessenger.of(context).showSnackBar` để hiển thị lỗi thời gian nhắc hẹn thay vì sử dụng lớp phủ Toast tùy chỉnh ở giữa màn hình bằng `AppToast.show(context, message)` như quy định của dự án.
* **Cách khắc phục:** Thay thế bằng `AppToast.show(context, 'Thời gian nhắc hẹn phải ở tương lai')`.

### 2. Các File Test cũ chưa được viết theo Guideline mới
* **Vị trí file:** [AuthControllerIT.java](chat-backend/src/test/java/com/example/chat/auth/AuthControllerIT.java), `DmControllerIT.java`, v.v.
* **Vi phạm:** Các test class tích hợp được viết ở giai đoạn đầu không sử dụng `@DisplayName` tiếng Việt để mô tả nghiệp vụ và thiếu cấu trúc phân cấp bằng `@Nested` để gom nhóm hành vi theo chuẩn.
* **Cách khắc phục:** Refactor lại các test class cũ này để đồng bộ với định dạng của các test class mới viết sau.

### 3. Widget MessageBubble có dung lượng quá lớn (Fat Widget)
* **Vị trí file:** [message_bubble.dart](chat_frontend/lib/features/chat/widgets/message_bubble.dart)
* **Vi phạm:** Lớp `MessageBubble` dài hơn 1000 dòng do ôm đồm quá nhiều logic hiển thị (Hover Overlay, Context Menu, Reaction Picker overlay, rendering quote reply, pinned banner...).
* **Cách khắc phục:** Tách các logic phụ trợ (như overlay positioning, clipboard, gesture handlers) ra các helper class / hooks riêng để thu gọn widget UI.
