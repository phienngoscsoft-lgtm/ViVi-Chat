# Phase 1 — Data Model: Chia sẻ màn hình trong cuộc gọi

**Không có entity DB, không migration.** Toàn bộ trạng thái là ephemeral — suy ra từ track publications của LiveKit + state cục bộ trong `CallState`. Dưới đây là các "thực thể" ở tầng client và sự kiện ephemeral.

## 1. Thực thể tầng client (in-memory)

### 1.1 `CallTileInfo` (SỬA — `services/call_media_service.dart`)
Thêm một cờ để UI phân biệt ô camera thường và ô chia sẻ.

| Trường | Kiểu | Ý nghĩa |
|---|---|---|
| `isScreenShare` | `bool` (mặc định `false`) | true khi `videoTrack` là luồng `screenShareVideo` (không phải camera). Bố cục presentation chọn ô có cờ này làm ô lớn. |

Quy tắc dẫn xuất: khi duyệt `participant.videoTrackPublications`, nếu có publication `source == TrackSource.screenShareVideo` (track != null, !muted) → tạo **một tile riêng** `isScreenShare = true` cho luồng đó; camera (nếu có) là tile thường. Một participant đang vừa bật camera vừa chia sẻ có thể sinh 2 tile (camera + share) — bố cục presentation dùng tile share, thumbnail dùng tile camera/avatar.

### 1.2 `CallState` (SỬA — `features/call/call_state.dart`)
Thêm cờ cục bộ cho chính mình; "ai đang chia sẻ" thì dẫn xuất từ media service (không lưu trùng).

| Trường | Kiểu | Ý nghĩa |
|---|---|---|
| `isSharingScreen` | `bool` (mặc định `false`) | true khi **chính mình** đang chia sẻ — để đổi icon nút thành "Dừng chia sẻ" và hiện chỉ báo "màn hình của bạn đang được chia sẻ" (FR-012). |

- `viewMode` (đã có, `CallViewMode`): tái dùng cho override cục bộ (grid/speaker) khi đang có chia sẻ (R4).
- **Không** thêm `sharingIdentity` vào state: lấy trực tiếp từ `media.remoteScreenShare()`/`localTile` để tránh trạng thái lệch (single source of truth = track publications).

### 1.3 `CallViewMode` (KHÔNG đổi)
Giữ nguyên `grid | speaker`. Bố cục presentation **không** là một enum mới — nó là trường hợp của layout khi tồn tại track share (ô lớn = share). Người xem override bằng chính hai chế độ này.

## 2. Sự kiện ephemeral qua data channel (feature 021)

### 2.1 `CallDataType.screenShareTakeover` (THÊM — `services/call_data_channel.dart`)
Một giá trị enum mới trong envelope versioned sẵn có.

| Thuộc tính | Giá trị |
|---|---|
| `type` (string trên dây) | `"screen_share_takeover"` |
| Độ tin cậy | **reliable** (không được mất — người đang share phải nhận để dừng) |
| `from` | userId người muốn thay thế |
| `payload` | `{}` (rỗng — chỉ cần biết có yêu cầu thay thế; ai đang share thì client tự biết qua track) |

Hành vi nhận: client nào **đang tự chia sẻ** khi nhận `screen_share_takeover` từ người khác → gọi `stopScreenShare()`. Client không chia sẻ → bỏ qua.

## 3. Vòng đời & bất biến (invariants)

- **Tối đa một luồng chia sẻ hiển thị ở ô lớn** tại một thời điểm (SC-006). Nếu (hiếm) có 2 luồng share cùng tồn tại trong khoảng chuyển giao, bố cục chọn **một** theo thứ tự xác định (ví dụ: theo thời điểm publication mới nhất) — không hiển thị cả hai ở ô lớn.
- **Kết thúc chia sẻ dọn sạch**: khi track `screenShareVideo` biến mất (người trình bày dừng / rời / mất kết nối), `roomChangedStream` bắn → UI rebuild → không còn tile `isScreenShare` → tự rời bố cục presentation (FR-006, SC-003).
- **`isSharingScreen` đồng bộ với track thật**: đặt `true` sau khi `setScreenShareEnabled(true)` thành công; đặt `false` khi tự dừng, khi nhận takeover, hoặc khi rời room. Trên Web, người dùng có thể dừng qua thanh trình duyệt → nghe track-ended của luồng share để reset cờ (FR-007).
- **Không rò trạng thái giữa các cuộc gọi**: `disconnect()` reset `isSharingScreen = false` (giống cách reset `_speakerOrder`).

## 4. Không đụng tới

- Không thêm/sửa entity backend, không Flyway migration.
- Không sửa `CallProperties.maxParticipants` (giữ 8).
- Không sửa schema token LiveKit / metadata (avatar per-participant giữ nguyên).
