# Research: Secure Attachment Access

**Feature**: 016-secure-attachment-access | **Date**: 2026-07-11

Không còn NEEDS CLARIFICATION trong Technical Context; các quyết định dưới đây chốt cách hiện thực từng nhóm yêu cầu.

## R1. Cơ chế cấp quyền tải: presigned GET stateless

- **Decision**: Dùng `S3Presigner.presignGetObject` (AWS SDK đã có trong dependency, `MinioStorageClient` đã dùng presign PUT) với TTL từ config `app.storage.download-url-ttl-minutes` (mặc định 15). Không lưu "download grant" vào DB.
- **Rationale**: Ký URL là phép HMAC cục bộ, không round-trip sang MinIO → đính hàng chục URL vào một response history gần như miễn phí (đáp ứng FR-016 + SC-003). Grant stateless đúng nguyên tắc "không over-engineer": bảng grant chỉ cần khi phải thu hồi link trước hạn — TTL 15 phút đã đủ ngắn.
- **Alternatives considered**: (a) Proxy download qua backend — kiểm soát tuyệt đối nhưng backend thành nút cổ chai băng thông file 200MB, vô lý khi MinIO phục vụ trực tiếp được; (b) Bảng download_grants + token riêng — thêm state + bảng phải dọn, không tăng bảo mật đáng kể so với TTL ngắn.

## R2. Điểm đính URL vào response: `MessagePayload.of()`

- **Decision**: `MessagePayload` (record trong `DmDtos.java`) là nơi duy nhất dựng payload attachment cho mọi luồng (history DM/room, realtime publish, pin, bookmark, forward, search, media gallery — roadmap ghi nhận `MessagePayload.of()` propagate qua mọi response). Sửa `of()` nhận thêm `AttachmentUrlSigner` (hoặc URL đã resolve) để field `attachment.url` luôn là presigned URL tươi + thêm `attachment.id`, `attachment.urlExpiresAt`.
- **Rationale**: Một choke point → mọi feature tiêu thụ attachment (FR-013) tự nhận link mới mà không sửa từng service. Membership đã được verify ở tầng gọi (mọi endpoint history/gallery đều check membership; realtime publish theo kênh thành viên) nên không cần check lại khi ký.
- **Alternatives considered**: Response post-processor (`@ControllerAdvice` rewrite URL) — magic, khó trace, dễ sót payload realtime vốn không đi qua MVC.

## R3. Kiểm chứng nội dung sau presigned upload

- **Decision**: Kiểm chứng tại thời điểm **gắn vào tin nhắn** (`verifyAndAttach()` gọi từ `DmService`/`RoomMessageService` trong transaction gửi tin): (1) `HEAD object` lấy size thật, so với limit theo kind; (2) `GET range 0–16KB` chạy Tika detect magic-byte, so với allowlist và mime đã khai; (3) lệch → xoá object + đánh dấu row DELETED + ném `ApiException` (INVALID_MIME / FILE_TOO_LARGE); (4) hợp lệ → cập nhật mime/size thật vào row, chuyển ATTACHED. Multipart path đã Tika-verify lúc upload → row tạo ra với cờ `verified=true`, bỏ qua bước (1)(2).
- **Rationale**: Verify lúc attach (thay vì thêm endpoint "complete-upload" riêng) giữ contract client đơn giản — client không phải gọi thêm bước; tin nhắn là thời điểm duy nhất file trở nên "nhìn thấy được" nên chặn ở đó là đủ (file chưa attach không ai tải được vì bucket đã khoá). 16KB đầu đủ cho Tika detect mọi định dạng trong allowlist (magic bytes nằm ở đầu file).
- **Alternatives considered**: (a) Endpoint `POST /attachments/{id}/complete` — thêm 1 round-trip cho client, và vẫn phải re-check lúc attach để chống race; (b) MinIO bucket notification → webhook verify async — thêm hạ tầng, độ trễ verify không kiểm soát được.

## R4. Bảng `attachments` + quan hệ với `messages`

- **Decision**: Migration V40 tạo bảng `attachments` (xem data-model.md) + cột `messages.attachment_id UUID NULL` (FK). Forward tin nhắn → nhiều message trỏ cùng một attachment row (không copy object). Migration V41 backfill: mỗi `messages.attachment_url` distinct (prefix khớp public-base-url cũ) → 1 row ATTACHED, object_key = phần sau prefix; set `messages.attachment_id`. Giữ nguyên các cột `attachment_*` metadata cũ trên messages (đang được FE dùng để render kích thước/tên) — chỉ `attachment_url` không còn là nguồn cấp link.
- **Rationale**: Backfill một lần đã chốt ở Clarifications — sau đó chỉ còn một luồng cấp link (qua attachment_id), không nhánh legacy. Dùng chung row khi forward khớp edge case "file chỉ bị dọn khi không còn tin nhắn nào tham chiếu" (FR-010): GC đếm tham chiếu bằng query `NOT EXISTS (message sống trỏ tới)` thay vì refcount vật lý.
- **Alternatives considered**: Bảng nối messages_attachments N-N — thừa vì một message tối đa 1 attachment (schema hiện tại); refcount cột đếm — dễ lệch, cần trigger.

## R5. GC file mồ côi & tương tác với MessageGcJob

- **Decision**: Job mới `AttachmentGcJob` (@Scheduled, cron config `app.attachment.gc-cron`, mặc định chạy giờ thấp điểm như MessageGcJob): xoá object + đánh dấu DELETED các row `status=PENDING AND created_at < now() - orphan-hours` (mặc định 24h). Sửa `MessageGcJob`: khi hard-delete message có attachment_id, chỉ xoá object nếu **không còn message nào khác** (kể cả soft-deleted chưa purge) tham chiếu attachment đó; nếu còn → giữ object, chỉ purge message.
- **Rationale**: PENDING quá hạn chắc chắn mồ côi (mọi lượt attach đều chuyển trạng thái ngay trong transaction gửi tin). Tách job riêng thay vì nhét vào MessageGcJob — mỗi job một việc, dễ xoá.
- **Alternatives considered**: MinIO lifecycle policy TTL prefix riêng cho pending — đẩy logic ra ngoài app, không đồng bộ được trạng thái DB.

## R6. Frontend: cache ổn định + tự refresh link hết hạn

- **Decision**: (1) `Attachment` model thêm `id` + `urlExpiresAt`; (2) `MessageBubbleImage` dùng `CachedNetworkImage(cacheKey: attachment.id)` — cache không phụ thuộc query string chữ ký; (3) trước khi render, nếu `urlExpiresAt` đã qua → gọi `AttachmentRepository.refreshUrl(id)` lấy link mới (kèm dedupe in-flight theo id); nếu server trả lỗi khi tải ảnh (403 do hết hạn giữa chừng) → errorWidget kích hoạt refresh 1 lần rồi rebuild; (4) `MessageBubbleFile` khi tap luôn xin link mới rồi `launchUrl` (link trong payload có thể đã cũ).
- **Rationale**: `cacheKey` là API chính thức của cached_network_image cho URL thay đổi; ảnh đã cache hiển thị tức thì không cần link còn hạn (đáp ứng edge case mở app sau nhiều ngày). Refresh trước-khi-render dựa trên `urlExpiresAt` tránh chớp lỗi; fallback error-refresh bọc trường hợp lệch giờ.
- **Alternatives considered**: Interceptor HTTP tự retry 403 cho mọi ảnh — đụng vào stack ImageProvider phức tạp hơn nhiều so với 2 widget bubble đã gói sẵn.

## R7. Khoá bucket & vận hành

- **Decision**: `docker-compose.dev.yml` bỏ dòng `mc anonymous set download` cho `chat-attachments` (thay bằng `mc anonymous set none` để idempotent trên volume cũ); bucket `avatars` giữ nguyên public (ngoài phạm vi — spec Assumptions). Quickstart ghi bước thủ công cho môi trường đang chạy: `mc anonymous set none local/chat-attachments`. Endpoint refresh `GET /api/attachments/{id}/url` gắn `@RateLimit(USER, 120/60s)` — đủ cho gallery lớn nhưng chặn dò quét.
- **Rationale**: `set none` chạy lại không lỗi (idempotent, dễ retry đúng CLAUDE.md); rate limit tái dùng hạ tầng `common/ratelimit` sẵn có.
- **Alternatives considered**: Bucket policy JSON chi tiết theo prefix — quá tay cho 1 bucket 1 mục đích.

## R8. Kênh realtime & payload

- **Decision**: Payload realtime (Centrifugo publish) cũng đi qua `MessagePayload.of()` nên tự có link ký sẵn; TTL link (15') luôn dài hơn vòng đời hiển thị notification. Không đổi gì ở Centrifugo config.
- **Rationale**: Người nhận online nhận link dùng được ngay; nếu mở tin sau 15' thì luồng refresh FE (R6) xử lý.
