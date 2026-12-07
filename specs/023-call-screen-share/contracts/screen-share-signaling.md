# Contract — Tín hiệu chia sẻ màn hình

**Feature**: 023-call-screen-share | **Envelope version**: 1 (tái dùng của feature 021)

Feature này **không** thêm REST/gRPC contract — không chạm backend. Có hai "interface" ở tầng client:
1. **Track LiveKit** (nguồn sự thật về "ai đang chia sẻ").
2. **Một envelope data channel mới** để điều phối "một người trình bày tại một thời điểm".

---

## 1. Track chia sẻ (LiveKit)

- **Publish**: `room.localParticipant.setScreenShareEnabled(true, ScreenShareCaptureOptions(sourceId: <id?>))`.
  - Web: bỏ `sourceId` → trình duyệt tự hiện `getDisplayMedia`.
  - Desktop: `sourceId` = `DesktopCapturerSource.id` do người dùng chọn từ picker.
- **Dừng**: `room.localParticipant.setScreenShareEnabled(false)`.
- **Phát hiện remote**: một `RemoteTrackPublication` có `publication.source == TrackSource.screenShareVideo` (track != null, !muted) là luồng chia sẻ. Mọi client (kể cả Android/iOS) tự nhận publication này → tự dựng bố cục presentation, **không cần signaling để biết ai đang share**.
- **Bất biến**: ô lớn của bố cục presentation luôn là **một** track `screenShareVideo` (SC-006).

---

## 2. Envelope `screen_share_takeover` (data channel)

Thêm một `type` vào envelope versioned của feature 021. Khung không đổi: `{ v, type, from, ts, payload }`, `bytes = utf8.encode(jsonEncode(envelope))`.

### `screen_share_takeover` — yêu cầu thay thế người đang chia sẻ (reliable)

- **Reliability**: `reliable: true` (không được mất — người đang share phải nhận để dừng).
- **Payload**:
  ```json
  {}
  ```
- **Ngữ cảnh gửi**: người B bấm chia sẻ trong khi đã có người khác chia sẻ, và **đã xác nhận** thay thế (FR-010). B phát envelope này rồi tự `setScreenShareEnabled(true)`.
- **Hành vi nhận**:
  - Client đang **tự chia sẻ** (`isSharingScreen == true`) → gọi `setScreenShareEnabled(false)` (nhường chỗ).
  - Client **không** chia sẻ → bỏ qua.

### Ví dụ round-trip (dùng cho unit test)

| Tình huống | Input decode | Kỳ vọng |
|---|---|---|
| takeover hợp lệ | `{"v":1,"type":"screen_share_takeover","from":"u9","ts":5,"payload":{}}` | `CallDataEvent(screenShareTakeover, u9)` |
| type lạ với client cũ | `{"v":1,"type":"screen_share_takeover",...}` | client chưa hỗ trợ → `null` (bỏ qua an toàn) |
| thiếu field | `{"v":1,"type":"screen_share_takeover","from":"u9"}` | `null` |

## 3. Quy tắc tương thích

Giữ nguyên 5 quy tắc phòng thủ của contract 021 (bỏ qua khi `v` lạ / `type` lạ / thiếu field / payload sai / `from` không trong phòng). `screen_share_takeover` chỉ **thêm** vào enum `type`, không phá contract cũ (Open/Closed). Client chưa biết type này tự bỏ qua — nghĩa là với client cũ, việc "thay thế" thoái hoá thành "hai luồng cùng tồn tại ngắn" và bố cục vẫn chỉ chọn một ô lớn; không gây lỗi.
