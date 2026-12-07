# Research — Bình chọn & Hỏi–Đáp trong cuộc gọi (022)

Phase 0 output. Chốt các quyết định kỹ thuật trước khi thiết kế chi tiết. Không còn `NEEDS CLARIFICATION` (các điểm nghiệp vụ đã xử lý ở `/speckit-clarify`, tham chiếu Zoom).

---

## R1 — Tái dùng `chat/poll` sẵn có hay tạo poll riêng scope theo call?

**Bối cảnh**: Repo đã có feature poll gắn với hội thoại: package `com.example.chat.chat.poll` + bảng `polls / poll_options / poll_votes` (V42), API `/api/polls`. Poll đó gắn `conversation_id`, tạo ra một **tin nhắn card** (trả `MessagePayload`), cho **đổi phiếu**, quyền đóng thuộc *creator hoặc admin nhóm*.

**Quyết định**: **Tạo domain poll riêng cho cuộc gọi** (`chat/call/interaction`, bảng `call_polls…`), KHÔNG mở rộng `chat/poll`.

**Lý do**:
- **Khác vòng đời**: poll cuộc gọi tự đóng khi call kết thúc (FR-008), scope theo `call_id`, không tồn tại dạng tin nhắn card trong hội thoại.
- **Khác hành vi phiếu**: cuộc gọi **khoá phiếu sau submit** (chốt Zoom); poll-hội-thoại cho đổi phiếu tự do. Nhồi hai hành vi vào một service sẽ đẻ cờ điều kiện, vi phạm "một hàm một việc".
- **Khác phân quyền**: cuộc gọi chỉ host (= initiator); poll-hội-thoại là creator/admin.
- **Khác kênh phát**: cuộc gọi phát tới `system:{userId}` của tập participant (gồm khách mời), không phải kênh hội thoại.
- **Nguyên tắc V/IV**: giữ mỗi module **dễ xoá** độc lập; nếu bỏ tính năng in-call poll sau này, xoá nguyên package không ảnh hưởng poll-hội-thoại.

**Phương án loại bỏ**: (a) Thêm cột `call_id` nullable vào `polls` và nhánh hoá `PollService` — bị loại vì fork hành vi trong cùng service. (b) Trừu tượng hoá "PollEngine" dùng chung — bị loại theo nguyên tắc IV (chưa đủ nhu cầu thứ hai *cùng hành vi*; hai vòng đời khác nhau).

**Hệ quả**: Mirror *hình dạng bảng* của V42 cho nhất quán đọc-hiểu (id VARCHAR(64), option position, PK vote theo (option_id, user_id)), nhưng scope theo `call_id` và thêm `poll_type`.

---

## R2 — Phân phối realtime tới cả khách được mời

**Quyết định**: Phát sự kiện poll/Q&A qua `OutboxService.saveEvent(channel, payload)` tới **`ChannelNames.system(userId)` của TỪNG participant** trong cuộc gọi (state JOINED/RINGING), đúng như `CallLifecycleService.publishCallStatus` đang làm cho vòng đời cuộc gọi.

**Lý do**:
- Khách được mời (feature "invite Zalo-style", memory dự án) **không sub kênh hội thoại** nhưng luôn sub `system:{userId}` của chính họ → đây là kênh duy nhất chắc chắn tới được mọi participant (SC-004).
- Outbox đảm bảo **at-least-once** + bền, khớp nguyên tắc idempotent; client khử trùng theo `pollId`/`questionId` + version.
- Không cần cơ chế realtime mới — tái dùng hạ tầng đã kiểm chứng.

**Chi tiết**: Một helper `CallInteractionRealtimePublisher.broadcast(call, type, payload)` lấy danh sách participant từ `CallParticipantRepository` rồi lặp `outboxService.saveEvent(ChannelNames.system(pid), envelope)`. Envelope versioned (xem [contracts/realtime-events.md](contracts/realtime-events.md)).

**Phương án loại bỏ**: Dùng LiveKit data channel (như reactions/giơ tay GĐ1). Bị loại vì poll/Q&A cần **bền + toàn vẹn kết quả** (D2), phải qua backend; data channel là ephemeral. Đây đúng ranh giới "ephemeral vs bền" trong plan gốc.

---

## R3 — Idempotent & khoá phiếu

**Quyết định**:
- **Vote**: PK `call_poll_votes (option_id, user_id)` + kiểm tra ở service "đã có phiếu cho (poll_id, user_id) chưa" → nếu có thì **từ chối (409/khoá)**, không cho đổi. Với `MULTIPLE`, một lần submit ghi nhiều dòng trong một transaction.
- **Upvote**: PK `call_question_upvotes (question_id, user_id)`; upvote lại = no-op idempotent; có endpoint rút lại (xoá dòng).

**Lý do**: PK ghép cho idempotent ở tầng DB (nguyên tắc III); "khoá sau submit" xử lý ở service vì là quy tắc nghiệp vụ (Zoom), không phải ràng buộc lưu trữ.

---

## R4 — Auto-close poll khi cuộc gọi kết thúc

**Quyết định**: Trong luồng kết thúc cuộc gọi của `CallLifecycleService` (nơi set `calls.status='ended'`), gọi `CallPollService.closeAllOpenPolls(callId)` để đóng mọi poll đang mở và phát `call.poll.closed`.

**Lý do**: Backend là nguồn sự thật vòng đời (FR-008). Đặt hook ngay tại điểm chuyển trạng thái call, không dùng job quét định kỳ (tránh trễ + phức tạp thừa).

**Điểm chạm**: thêm một lời gọi trong `CallLifecycleService` tại chỗ kết thúc call (leave cuối cùng / cancel / timeout). Đây là **điểm sửa file hiện có duy nhất ở backend** ngoài package mới — cần giữ tối thiểu, một dòng orchestration.

---

## R5 — Quyền host

**Quyết định**: "Host" = `calls.initiator_id`. Service kiểm `call.getInitiatorId().equals(userId)` cho các thao tác tạo/đóng poll và answer câu hỏi; sai → 403.

**Lý do**: App không có khái niệm co-host (khác Zoom); initiator là vai trò tự nhiên và đã lưu sẵn ở bảng `calls`. Không thêm bảng vai trò → không over-engineer.

---

## R6 — Một poll mở tại một thời điểm

**Quyết định**: Chặn tạo poll mới khi call còn poll `closed=false`: service trả 409 kèm thông điệp yêu cầu đóng poll hiện tại. (Không dùng unique index vì cần thông điệp nghiệp vụ rõ; kiểm ở service.)

**Lý do**: Khớp Zoom (host launch một poll tại một thời điểm) và giữ UI đơn giản. Bảng vẫn cho phép nhiều poll lịch sử trong một call.

---

## R7 — Frontend: đấu realtime vào call hiện có

**Quyết định**: Tái dùng đường lắng nghe `system:{userId}` mà `call_controller` đã dùng cho call status. Thêm nhánh route theo `type` (`call.poll.*`, `call.qa.*`) → cập nhật `call_state` (activePoll, questions). REST qua `call_interaction_repository.dart`. UI mở từ menu "…" trong `call_controls.dart` (GĐ1 đã đặt tiền lệ nút phụ).

**Lý do**: Không mở kênh Centrifugo mới; nhất quán với luồng realtime cuộc gọi. Khi vào giữa chừng (FR-015): gọi `GET /api/calls/{id}/polls` + `/questions` lúc join để lấy trạng thái hiện tại, sau đó cập nhật tăng dần qua realtime (FR-016).

---

## Tổng hợp quyết định

| # | Chủ đề | Quyết định |
|---|---|---|
| R1 | Reuse vs new | Domain poll riêng `chat/call/interaction`, không đụng `chat/poll` |
| R2 | Realtime | Outbox → `system:{userId}` mọi participant (tái dùng `publishCallStatus`) |
| R3 | Idempotent | PK ghép + khoá vote sau submit ở service |
| R4 | Auto-close | Hook trong `CallLifecycleService` khi call ended |
| R5 | Host | `calls.initiator_id`, kiểm ở service |
| R6 | Một poll mở | Chặn ở service, 409 |
| R7 | FE realtime | Route trên `system:{userId}` sẵn có + snapshot khi join |
