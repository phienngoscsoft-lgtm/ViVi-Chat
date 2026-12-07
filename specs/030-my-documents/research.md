# Research: My Documents — kho lưu trữ cá nhân

**Feature**: 030-my-documents | **Date**: 2026-08-02

Sáu quyết định kỹ thuật cần chốt trước khi chia task. Mỗi mục ghi lựa chọn, lý do, và phương án đã loại.

---

## R1 — Kho cá nhân là loại hội thoại thứ ba, không phải DM tự nói chuyện

**Decision**: Thêm `ConversationEntity.TYPE_SELF = "self"` (cột `type` đang là `VARCHAR(8)`, đủ chỗ, **không cần migration**). Tính duy nhất "mỗi người đúng một kho" tận dụng ràng buộc `dm_key UNIQUE` sẵn có với khoá `self:<userId>`. Cấp phát qua `MyDocumentsProvisioningService.getOrCreate(userId)`, idempotent kiểu tìm-hoặc-tạo, bắt `DataIntegrityViolationException` để xử lý đúng trường hợp hai thiết bị tạo cùng lúc (SC-006).

**Rationale**: Kho không có đối phương, nên mọi thứ `dm` giả định (peer avatar, peer display name, dm-key hai chiều, trạng thái người lạ) đều sai với nó. Cho nó một `type` riêng khiến mọi nhánh `isDm()`/`isRoom()` hiện có tự động **không** áp dụng — an toàn theo mặc định, thay vì phải đi rà từng chỗ.

**Alternatives rejected**:
- *Nới lỏng `Cannot DM yourself` trong `DmService` (dòng 75 và 146)*: mọi luồng DM hiện có sẽ có khả năng đẻ ra hội thoại self ngoài ý muốn, và `ChannelNames.peerFromDmKey` sẽ trả về chính người dùng — làm hỏng suy luận "đối phương là ai" ở nhiều nơi.
- *Bảng riêng cho kho*: mất toàn bộ khả năng tái dùng pipeline tin nhắn, đúng thứ khiến cách tiếp cận này rẻ.

---

## R2 — Kênh realtime riêng `chat:self:<userId>`

**Decision**: Thêm `ChannelNames.self(userId)` → `chat:self:<userId>`, khai báo namespace `chat` hiện có (kênh vẫn thuộc tiền tố `chat:`). Frontend đăng ký kênh này cho kho thay vì dựng tên kiểu DM.

**Rationale**: Công thức DM sắp xếp hai id rồi nối bằng `_`; với self nó cho ra `chat:dm:<id>_<id>` — hợp lệ về cú pháp nhưng `peerFromDmKey` sẽ tách ra chính người dùng, và mọi log/debug về sau đều gây hiểu nhầm. Một tiền tố riêng khiến kênh tự mô tả.

**Alternatives rejected**:
- *Dùng lại `system:<userId>`*: kênh này đã chở event ngoài luồng (typing-from-anywhere, đồng bộ đọc, ẩn tin). Trộn thêm tin nhắn thật vào đó làm mất ranh giới "kênh tín hiệu" vs "kênh nội dung", và mọi client sẽ nhận tin kho kể cả khi không mở kho.

---

## R3 — Lưu = tái dùng lõi sao chép của `ForwardService`

**Decision**: Trích phần lõi của `ForwardService` (hiện nằm ở private `forwardMessageTo`) thành một entry point dùng được từ ngoài: `copyMessagesInto(callerId, messageIds, targetConversationId, channel, clientBatchId)`. `forward()` giữ nguyên hành vi, chỉ gọi lại lõi đó. `MyDocumentsService.save()` gọi lõi với đích là kho của caller.

**Rationale**: Năm quy tắc nghiệp vụ đã có sẵn ở lõi này và đều đúng với My Documents: chặn tin đã thu hồi, chặn nhắc hẹn, giữ đầy đủ `content_type` + tham chiếu attachment/sticker/contact, ghi `forwarded_from_message_id`, và idempotency theo `clientBatchId`. Viết lại là nhân bản năm quy tắc ở hai nơi.

**Alternatives rejected**:
- *Gọi `forward()` với `recipientUserIds = [callerId]`*: bị chặn tường minh bởi `SELF_FORWARD_NOT_ALLOWED`, và bỏ chặn đó sẽ mở lại luồng "chuyển tiếp cho chính mình" tạo DM self — đúng thứ R1 đang tránh.
- *Thêm cờ `saveToSelf` vào `ForwardRequest`*: làm bẩn contract công khai của một API khác để phục vụ luồng này.

**Ghi chú về attachment**: bản sao trỏ tới cùng `attachment_id` với tin gốc, nên **không** phát sinh byte mới trên MinIO (FR-010). `AttachmentGcJob` chỉ dọn attachment ở trạng thái `PENDING` quá hạn — attachment đã gắn tin không nằm trong diện dọn, nên FR-010 đã an toàn sẵn. Task tương ứng chỉ cần **một test khoá hành vi này lại**, không cần sửa job.

---

## R4 — Tab `All` là dòng thời gian, chỉ `Texts` cần endpoint mới

**Decision**: `All` không phải một truy vấn riêng — nó là chính hội thoại, dùng đường đọc lịch sử tin nhắn sẵn có. Bốn tab lọc: `Photos` / `Files` / `Links` dùng `GET /api/conversations/{id}/media|files|links` đã có; bổ sung `GET /api/conversations/{id}/texts`.

**Rationale**: Zalo cũng đặt `All` làm tab mặc định và nó hiển thị đúng dòng thời gian hội thoại. Coi `All` là bộ lọc thứ năm sẽ tạo ra một đường đọc song song với đường lịch sử — hai nguồn sự thật cho cùng một danh sách.

**Alternatives rejected**:
- *Một endpoint `/storage?type=` gộp cả năm loại*: phá vỡ bốn endpoint đang chạy đúng và đang được kho lưu trữ theo hội thoại dùng.

---

## R5 — Hạn mức: đợt 1 chỉ ghi nhãn, chưa thực thi

**Decision**: Migration `V50` thêm vào `attachments` hai cột: `storage_class` (`PERMANENT` | `TEMPORARY`, mặc định `PERMANENT` cho dữ liệu cũ) và `expires_at` (nullable). Ngưỡng kích thước và thời hạn khai báo trong `AppProperties`, chưa dùng để chặn hay xoá ở đợt này. Không thêm bảng đếm dung lượng — khi cần, `SUM(size_bytes)` theo chủ sở hữu là đủ ở quy mô cá nhân.

**Rationale**: Phân loại phải xảy ra **tại thời điểm tệp vào kho**; nếu thêm cột ở đợt 2 thì toàn bộ dữ liệu đợt 1 không có nhãn và chỉ có thể backfill bằng phỏng đoán. Ngược lại, phần thực thi (hiển thị, cảnh báo, tự xoá) hoàn toàn có thể đến sau mà không đụng dữ liệu.

**Alternatives rejected**:
- *Làm trọn gói quota ngay đợt 1*: kéo theo job dọn, trạng thái tệp đã hết hạn, và xử lý "tin còn đó nhưng tệp đã mất" — ba thứ đều cần UI để không làm người dùng hoang mang, mà UI thì thuộc đợt 2.
- *Bảng đếm dung lượng riêng*: tối ưu hoá chưa có nhu cầu thứ hai (Nguyên tắc IV).

---

## R6 — Chặn push và badge ngay ở nguồn

**Decision**: `PushNotificationService` bỏ qua tường minh mọi tin thuộc hội thoại `type = self`. `ConversationsService` trả `unreadCount = 0` cứng cho summary của kho và không tăng bộ đếm chưa đọc khi tin vào kho.

**Rationale**: Người gửi và người nhận là một, nên push là tiếng ồn thuần tuý, còn badge chưa đọc thì không bao giờ tắt được (người dùng không thể "đọc" thứ mình vừa gửi theo cách hệ thống hiểu). Chặn ở nguồn rẻ hơn nhiều so với lọc ở từng client — frontend có ít nhất bốn đường vẽ thông báo (Android nền, iOS, web, desktop tray).

**Alternatives rejected**:
- *Để client tự bỏ qua theo `chatId`*: phải sửa đúng bốn chỗ và sẽ hỏng lại mỗi lần thêm nền tảng mới.

---

## Tổng hợp rủi ro

| Rủi ro | Mức | Giảm thiểu |
|---|---|---|
| Hội thoại `self` lọt vào các nhánh code giả định "có đối phương" (avatar, tên, trạng thái người lạ) | Cao | `type` riêng khiến `isDm()` trả false; thêm test cho `ConversationsService.toSelfSummary` |
| Refactor `ForwardService` làm hồi quy luồng chuyển tiếp đang chạy | Trung bình | Refactor thuần tuý (không đổi hành vi), bộ test forward hiện có phải xanh trước và sau |
| Các tính năng nhóm (ghim, bình chọn, nhắc hẹn, gọi, cảm xúc) lộ lối vào trong kho | Trung bình | Guard chặn ở backend **và** ẩn lối vào ở frontend; test cả hai phía |
| Người dùng tưởng nội dung trong kho được sao lưu vĩnh viễn | Thấp (đợt 1) | Thẻ giới thiệu nói rõ công dụng; phần cảnh báo hết hạn thuộc đợt 2 |
