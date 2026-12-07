# Kế hoạch nâng cấp tính năng Call (bản nháp để review)

> **Cập nhật 2026-07-23:** GĐ0→GĐ4 **đã triển khai xong và merge vào `main`**:
> - GĐ0+1+2 = `specs/021-call-in-call-interactions/` (data channel, reactions/giơ tay,
>   gallery động + active speaker) — merged.
> - GĐ3 = `specs/022-call-polls-qa/` (poll + Q&A, backend `chat/call/interaction`, V44) — merged
>   2026-07-21. D3 chốt: Q&A **có upvote**.
> - GĐ4 = `specs/023-call-screen-share/` (share Web + desktop native Win/macOS, mobile chỉ xem) —
>   merged 2026-07-21. D6 chốt trên thực tế: target desktop `windows/` + `macos/` đã bật.
>   Còn lại: build/ký app desktop + smoke tay đa thiết bị.
> - GĐ5 (blur Web) = `specs/024-call-web-background-blur/` — **đã có spec + plan (spike-first),
>   chưa code**, chờ review.
>
> Nợ kỹ thuật mục 2 đã dọn: log `[CALLPUSH]` đã gỡ; kịch bản "cuộc gọi thứ 2" đã vá.
>
> Nguồn: tổng hợp từ buổi thảo luận về việc học theo bộ tính năng call của Zoom, giới hạn
> trong khả năng hạ tầng tự vận hành (1 node LiveKit, băng thông khiêm tốn).

---

## 1. Mục tiêu

Bổ sung cho tính năng gọi hiện có (LiveKit 1-1 + nhóm ≤8) một số khả năng "họp" phổ biến,
**chọn lọc theo tiêu chí: giá trị cao / công vừa / rủi ro thấp trước**, và **không đụng tới
bài toán hạ tầng lớn** (gọi hàng trăm–nghìn người) trong đợt này.

## 2. Hiện trạng (đã kiểm tra trong code)

| Thành phần | Hiện có |
|---|---|
| Media | LiveKit SFU self-host, 1 node, `livekit_client ^2.8` (Flutter) |
| Giới hạn | `maxParticipants = 8` — [CallProperties.java](../chat-backend/src/main/java/com/example/chat/chat/call/CallProperties.java) + `max_participants: 8` trong [config.prod.yaml](../livekit/config.prod.yaml) |
| Lưới video | `_VideoLayout` (grid 2-4-8) + `_AudioLayout` trong [call_screen.dart](../chat_frontend/lib/features/call/call_screen.dart) |
| Tile | [participant_tile.dart](../chat_frontend/lib/features/call/widgets/participant_tile.dart) (avatar per-participant qua metadata) |
| Điều khiển | [call_controls.dart](../chat_frontend/lib/features/call/widgets/call_controls.dart) — mic / camera / loa / lật camera / cúp |
| Media service | [call_media_service.dart](../chat_frontend/lib/services/call_media_service.dart) — `CallTileInfo`, `localTile()`, `remoteParticipants()`, `_wireEvents()` |
| Signaling vòng đời | Backend `CallLifecycleService` + Centrifugo/Outbox + FCM push |
| **Chưa có** | kênh **data trong cuộc gọi** (`publishData`), **active speaker**, **screen share**, **blur nền**, reactions/polls/Q&A trong call |

**Nợ kỹ thuật cần dọn trước** (từ ghi chú dự án):
- Còn ~10 dòng log chẩn đoán `[CALLPUSH]` trong [call_push_service.dart](../chat_frontend/lib/services/call_push_service.dart).
- Kịch bản "cuộc gọi thứ 2 im lặng khi app nền" cần smoke end-to-end lần cuối.

## 3. Phạm vi

### Trong phạm vi (đợt này)
1. **Kênh data trong cuộc gọi** (hạ tầng dùng chung — bắt buộc làm trước).
2. **Reactions + Giơ tay** (emoji bay, trạng thái giơ tay).
3. **Gallery view động + Active speaker** (đưa người đang nói lên ô lớn, phân trang).
4. **Polls / Q&A** (bỏ phiếu nhanh, hỏi–đáp trong cuộc gọi).
5. **Chia sẻ màn hình — Web + App desktop cài riêng** (mobile không chia sẻ, vẫn xem được). *(D1 đã chốt: app desktop native, không chỉ web-trên-desktop.)*
6. **Làm mờ nền — CHỈ Web** (blur, không thay nền ảo; **spike trước** — D4 đã chốt).

### Ngoài phạm vi (để sau — có lý do)
| Bỏ qua | Lý do |
|---|---|
| Gọi hàng trăm–nghìn người | Bài toán **hạ tầng** (cụm LiveKit đa node + băng thông Gbps), không phải feature. Tách chương trình riêng. |
| Chia sẻ màn hình trên **mobile** | Android bỏ theo yêu cầu; iOS cần ReplayKit Broadcast Extension (đắt). Người trình bày luôn ngồi máy tính. |
| Blur nền trên **mobile** | Chi phí hiệu năng/pin cao trên Flutter mobile; ưu tiên Web trước. |
| Thay nền bằng ảnh (virtual background) | Yêu cầu mask chính xác — nặng hơn blur nhiều, giá trị "nice-to-have". |
| Ghi hình / phiên âm / whiteboard / breakout | Đợt sau; phụ thuộc nhu cầu thực tế. |

## 4. Nguyên tắc kỹ thuật chung

- **Tái dùng hạ tầng sẵn có**: Centrifugo/Outbox cho signaling bền, LiveKit data channel cho
  sự kiện tức thời trong phòng, lưới video đã có.
- **Tách biên rõ**: mọi tính năng mới đóng gói được — dễ xoá nếu không dùng (nguyên tắc repo).
- **Ephemeral vs bền**: dữ liệu chỉ có ý nghĩa trong phiên gọi (reaction, giơ tay) → đi qua
  **LiveKit data channel**, không chạm DB. Dữ liệu cần toàn vẹn/kết quả (poll) → **backend + Centrifugo**.
- **Không nâng `maxParticipants`** trong đợt này (giữ 8). Gallery động chỉ chuẩn bị nền tảng.

---

## 5. Kiến trúc bổ sung: kênh data trong cuộc gọi (Giai đoạn 0)

Một lớp dùng chung cho mọi sự kiện tức thời trong phòng gọi — nền tảng cho reactions, giơ tay,
và tín hiệu poll. Dùng `room.localParticipant.publishData()` + lắng nghe `DataReceivedEvent`.

**Định dạng gói tin (envelope) — versioned:**
```json
{ "v": 1, "type": "reaction | hand | poll_open | poll_vote | poll_close", "from": "<userId>", "ts": 1700000000, "payload": { } }
```
- `reaction` → gửi **lossy** (mất 1 emoji không sao).
- `hand`, `poll_*` → gửi **reliable** (không được mất).

**Frontend — file mới/đụng tới:**
- `chat_frontend/lib/services/call_data_channel.dart` **(mới)** — encode/decode envelope,
  `publish(type, payload, {reliable})`, `Stream<CallDataEvent> events`.
- [call_media_service.dart](../chat_frontend/lib/services/call_media_service.dart) — trong
  `_wireEvents()` thêm `listener.on<lk.DataReceivedEvent>(...)` → đẩy vào stream; thêm hàm
  `publishData(...)` bọc `localParticipant.publishData`.

**Ước lượng:** S. **Rủi ro:** thấp. **Test:** unit encode/decode + widget test giả lập nhận gói.

---

## 6. Chi tiết từng giai đoạn

### Giai đoạn 0 — Dọn nợ + hạ tầng data channel
**Mục tiêu:** chốt phần call hiện tại + dựng kênh data.
- Gỡ log `[CALLPUSH]` trong `call_push_service.dart`; smoke "cuộc gọi thứ 2" lần cuối, commit.
- Làm kênh data channel (mục 5).
- **DoD:** kênh data gửi/nhận được giữa 2 client; test unit xanh.
- **Ước lượng:** S.

---

### Giai đoạn 1 — Reactions + Giơ tay
**Mục tiêu:** người trong cuộc gọi thả emoji và bật/tắt trạng thái "giơ tay".

**Thiết kế:**
- Không chạm backend. Tất cả qua data channel (GĐ 0).
- `reaction`: gửi `{ emoji }` lossy → client hiện emoji bay lên trong ~2s trên ô người gửi.
- `hand`: gửi `{ raised: true|false }` reliable → client lưu tập "userId đang giơ tay",
  hiện badge ✋ trên `ParticipantTile`; danh sách giơ tay xếp theo thứ tự thời gian.

**Frontend — đụng tới:**
- `call_controls.dart` — thêm 2 nút: **Reaction** (mở bảng emoji nhỏ) + **Giơ tay** (toggle).
- `participant_tile.dart` — lớp phủ badge ✋ + hiệu ứng emoji bay.
- `call_controller.dart` / `call_state.dart` — giữ `Set<String> raisedHands`, danh sách reaction đang bay.
- Tái dùng bảng emoji sẵn có ở tầng chat nếu tách được; nếu không, một palette rút gọn 6–8 emoji.

**Rủi ro:** thấp. **Test:** widget test toggle giơ tay cập nhật badge; nhận `reaction` hiện overlay.
**Ước lượng:** S–M. **Giá trị:** cao, thấy ngay.

---

### Giai đoạn 2 — Gallery view động + Active speaker
**Mục tiêu:** đưa người đang nói lên ô lớn; lưới tự sắp; chuẩn bị nền tảng cho cuộc đông hơn.

**Thiết kế:**
- **Active speaker:** trong `_wireEvents()` lắng nghe `ActiveSpeakersChangedEvent` (hoặc
  `participant.audioLevel`/`isSpeaking`) → cập nhật `CallTileInfo.isSpeaking`.
- **Layout động** trong `_VideoLayout`:
  - Chế độ **"speaker"**: 1 ô lớn (người đang nói / người share) + dải thumbnail; và chế độ **"grid"** như hiện tại, cho phép chuyển qua lại.
  - **Phân trang** khi số ô > ngưỡng hiển thị (đặt hằng số, ví dụ 6/trang) — dù đợt này vẫn ≤8, làm sẵn cho tương lai.
- **Hook selective subscription (chuẩn bị, chưa bật):** để chỗ cắm `setSubscribed(false)` cho
  tile ngoài trang — comment rõ "kích hoạt khi nâng maxParticipants". **Không bật ở đợt này.**

**Frontend — đụng tới:**
- `call_media_service.dart` — `CallTileInfo` thêm `isSpeaking`; đọc active speaker.
- `call_screen.dart` — refactor `_VideoLayout` thành speaker/grid + phân trang.
- `participant_tile.dart` — viền sáng khi `isSpeaking`.

**Rủi ro:** vừa (refactor layout dễ phát sinh lỗi hiển thị) → cần test kỹ trên 2/4/8 người.
**Test:** widget test chuyển chế độ; active speaker đổi → ô lớn đổi.
**Ước lượng:** M. **Giá trị:** cao (nền tảng cho mọi thứ "đông người").

---

### Giai đoạn 3 — Polls / Q&A
**Mục tiêu:** tạo bình chọn nhanh và hỏi–đáp trong cuộc gọi.

**Thiết kế (backend-nhẹ, có lưu để giữ toàn vẹn kết quả):**
- **Poll:** người chủ trì tạo câu hỏi + phương án → participant bỏ phiếu → kết quả tổng hợp realtime.
- **Q&A:** người tham gia đặt câu hỏi (text), có thể upvote, chủ trì đánh dấu đã trả lời.
- Realtime đẩy qua **Centrifugo/Outbox** tới tập participant của call (tái dùng cơ chế
  `publishCallStatus` gửi cả `system:{userId}` cho khách không sub kênh hội thoại).

**Backend — file mới/đụng tới (feature package con `chat/call/poll/`):**
- `CallPollEntity`, `CallPollOptionEntity`, `CallPollVoteEntity`, `CallQuestionEntity` **(mới)** + Flyway migration.
- `CallPollController` + `CallPollService` + repository **(mới)** — tạo poll, vote (idempotent theo userId+poll), đóng poll, đặt/upvote/answer câu hỏi.
- Tái dùng `OutboxService` để phát sự kiện `call.poll.*` / `call.qa.*`.

**Frontend — đụng tới:**
- `call_repository.dart` — REST cho poll/Q&A.
- `features/call/widgets/poll_sheet.dart`, `qa_sheet.dart` **(mới)** — UI tạo/bỏ phiếu, đặt câu hỏi.
- `call_controls.dart` — nút mở Poll/Q&A (có thể gộp vào menu "…").

**Rủi ro:** vừa (thêm data model + migration), nhưng **không đụng media** nên độc lập, làm song song được.
**Test:** integration test tạo poll → vote → kết quả (theo chuẩn test backend của repo); widget test UI.
**Ước lượng:** M. **Giá trị:** khá, độc lập.

---

### Giai đoạn 4 — Chia sẻ màn hình (Web + App desktop cài riêng) — **D1 đã chốt: native desktop**
**Mục tiêu:** người dùng máy tính chia sẻ màn hình/cửa sổ/tab; **mọi thiết bị đều xem được**.

> ⚠️ **Điều kiện tiên quyết mới:** dự án hiện **chưa có target desktop** (chỉ web + Android/iOS).
> Chọn "app desktop cài riêng" nghĩa là phải **bật target Flutter Desktop** (Windows/macOS)
> cho toàn app trước — đây là một quyết định vượt ra ngoài phạm vi call (ảnh hưởng build,
> đóng gói, phân phối, ký ứng dụng). Cân nhắc tách thành một việc nền tảng riêng.

**Thiết kế:**
- Bật publish một track nguồn `TrackSource.screenShareVideo` (tách khỏi camera).
- **Web:** `localParticipant.setScreenShareEnabled(true)` → trình duyệt tự mở hộp thoại
  `getDisplayMedia` (chọn màn hình/cửa sổ/tab). Gần như "cắm là chạy".
- **App desktop native (Windows/macOS):**
  - Bật target desktop cho project (`flutter config --enable-*-desktop`, cấu hình runner).
  - **UI chọn nguồn** — liệt kê màn hình/cửa sổ qua `desktopCapturer` của flutter_webrtc,
    hiển thị thumbnail cho người dùng chọn (trình duyệt làm sẵn, desktop phải tự dựng).
  - **macOS:** xin quyền **Screen Recording** + entitlement; **Windows:** cấu hình capturer.
  - Đóng gói/ký ứng dụng để phân phối (ngoài phạm vi call thuần).
- **Hiển thị:** khi có participant đang share → tự chuyển sang layout "presentation"
  (track share lên ô lớn, camera mọi người xuống thumbnail). Tận dụng layout GĐ 2.
- **Chặn nền tảng:** nút "Chia sẻ màn hình" chỉ hiện khi `kIsWeb` **hoặc desktop** — ẩn trên iOS/Android.

**Frontend — đụng tới:**
- `call_media_service.dart` — `startScreenShare()` / `stopScreenShare()`; nhận diện remote screen-share track.
- `features/call/widgets/screen_source_picker.dart` **(mới, desktop)** — UI chọn màn hình/cửa sổ.
- `call_screen.dart` — layout "presentation".
- `call_controls.dart` — nút share (guard nền tảng).
- Cấu hình runner desktop (`windows/`, `macos/`) — **mới cho toàn dự án**.

**Rủi ro:** **cao** — không phải vì screen share, mà vì **thêm target desktop native** kéo theo
build/đóng gói/ký app + quyền OS. Nên xử lý "bật desktop" như một cột mốc riêng trước GĐ 4.
**Test:** thủ công 2 máy (1 chia sẻ từ app desktop/Web, 1 xem) + 1 mobile chỉ xem.
**Ước lượng:** **L** (gồm dựng target desktop). **Giá trị:** cao cho họp/trình bày.

---

### Giai đoạn 5 — Làm mờ nền (CHỈ Web) — spike trước
**Mục tiêu:** làm mờ nền để "không nhìn rõ" — không thay nền ảo.

**Thiết kế:**
- **Spike bắt buộc trước khi cam kết:** kiểm chứng gắn `@livekit/track-processors` (MediaPipe)
  vào luồng camera trên **Flutter web** (cầu nối JS ↔ Flutter). Đo FPS/CPU thực tế.
- Mẹo giảm tải (nếu tự xử lý): tính mask ~10 fps thay vì 30, tính trên ảnh thu nhỏ, blur bằng GPU.
- Blur khoan dung với mask sai → chấp nhận mô hình nhẹ.

**Frontend — đụng tới:**
- `call_media_service.dart` — cắm track processor cho local camera (chỉ Web).
- `call_controls.dart` — toggle "Làm mờ nền" (chỉ hiện trên Web).

**Rủi ro:** cao nhất nhóm này — **hiệu năng + cầu nối JS/Flutter web**. Vì vậy **spike → quyết đi/dừng**.
**Test:** thủ công đo mượt trên vài máy; toggle bật/tắt không rớt cuộc gọi.
**Ước lượng:** M (nếu thư viện dùng được) / có thể **dừng** sau spike. **Giá trị:** nice-to-have.

---

## 7. Rủi ro & phụ thuộc tổng thể

| Rủi ro | Ảnh hưởng | Giảm thiểu |
|---|---|---|
| Refactor `_VideoLayout` (GĐ 2) làm vỡ hiển thị 1-1/nhóm | Trung bình | Test kỹ 2/4/8 người; giữ chế độ grid cũ làm mặc định |
| Blur web không đạt hiệu năng | Thấp (đã cô lập) | Spike trước, sẵn sàng dừng |
| Desktop app cài riêng phình phạm vi | Trung bình | Mặc định chỉ "web trên desktop" (D1) |
| Băng thông khi thêm screen share | Thấp ở quy mô ≤8 | Screen share ~1 Mbps/luồng, chấp nhận được |
| Phụ thuộc: mọi thứ cần GĐ 0 (data channel) | — | Làm GĐ 0 trước tiên |

## 8. Thứ tự đề xuất & cách chia Spec Kit

Thứ tự (dễ + giá trị cao → khó):

```
GĐ0 dọn nợ + data channel   ─┐ (nền tảng, làm trước)
GĐ1 reactions + giơ tay       │
GĐ2 gallery động + speaker    │  ← nhóm "in-call UX", 1 spec
GĐ3 polls / Q&A              ─┘  (độc lập, có thể tách spec riêng hoặc song song)
GĐ4 screen share web/desktop  ← 1 spec riêng
GĐ5 blur web (spike)          ← spike → quyết
```

Đề xuất chia feature Spec Kit:
- `specs/0NN-call-in-call-interactions` — GĐ 0 + 1 + 2 (data channel, reactions, giơ tay, gallery/speaker).
- `specs/0NN-call-polls-qa` — GĐ 3.
- `specs/0NN-call-screen-share` — GĐ 4.
- GĐ 5 làm spike ngắn, chưa cần spec đầy đủ.

## 9. Quyết định & câu hỏi mở

**Đã chốt (2026-07-21):**
- **D1 — Desktop = App desktop cài riêng** (Flutter Windows/macOS native). Kéo theo phải bật
  target desktop cho toàn dự án → xem cảnh báo GĐ 4. **Nâng ước lượng GĐ 4 lên L.**
- **D2 — Polls/Q&A = Bền (có DB, lưu kết quả).** Giữ thiết kế backend + migration ở GĐ 3.
- **D4 — Blur web = Spike trước** rồi mới quyết đưa vào spec. Giữ GĐ 5 dạng spike.
- **D5 — Hiện tại: chỉ review, chưa triển khai.** Chờ phản hồi của bạn trên bản plan này.

**Còn mở:**
- **D3 — Q&A** có cần **upvote** câu hỏi không, hay chỉ danh sách phẳng?
- **D6 — Bật target desktop** (hệ quả của D1): xử lý như một cột mốc nền tảng **riêng, trước**
  GĐ 4? Có cần cả Windows lẫn macOS, hay chỉ một?
```
