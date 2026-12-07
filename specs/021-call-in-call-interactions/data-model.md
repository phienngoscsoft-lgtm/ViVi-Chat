# Data Model — Nâng cấp tương tác trong cuộc gọi

**Feature**: 021-call-in-call-interactions | **Date**: 2026-07-21

> Toàn bộ thực thể ở đây là **ephemeral** (chỉ tồn tại trong phiên gọi, trong bộ nhớ Flutter). **Không có bảng DB, không có migration, không có DTO REST.** Đây là mô hình dữ liệu phía client.

---

## 1. Envelope trên dây — `CallDataEvent`

Đại diện một sự kiện tức thời gửi/nhận qua LiveKit data channel. Xem contract định dạng byte: [contracts/in-call-event-envelope.md](./contracts/in-call-event-envelope.md).

| Field | Kiểu | Bắt buộc | Ghi chú |
|---|---|---|---|
| `type` | `CallDataType` (enum) | ✓ | `reaction` \| `hand` (mở rộng sau: `pollOpen`…). Giá trị lạ → decode trả `null`. |
| `from` | `String` | ✓ | Identity người gửi (= userId). Đối chiếu participant list để bỏ người đã rời (FR-005). |
| `ts` | `int` (epoch ms) | ✓ | Thời điểm gửi; dùng cho thứ tự & TTL. |
| `payload` | `Map<String, dynamic>` | ✓ | Tuỳ `type` (xem dưới). |

**Payload theo type**:
- `reaction`: `{ "emoji": String }` — gửi **lossy** (`reliable:false`).
- `hand`: `{ "raised": bool }` — gửi **reliable** (`reliable:true`).

**Quy tắc hợp lệ (decode)**:
- Thiếu bất kỳ field bắt buộc, `v` không hỗ trợ, `type` lạ, JSON hỏng → `decode` trả `null`, bỏ qua im lặng (FR-004).
- `emoji` phải nằm trong tập cho phép hoặc là chuỗi emoji hợp lệ ngắn (chống payload rác).

---

## 2. Reaction đang hiển thị — `FlyingReaction`

Một emoji đang chạy hiệu ứng bay trên một ô. Sống ~2s rồi tự huỷ.

| Field | Kiểu | Ghi chú |
|---|---|---|
| `id` | `int`/`String` | Khoá cục bộ để AnimatedList/overlay phân biệt (tăng dần cục bộ). |
| `targetIdentity` | `String` | Ô của người gửi — nơi emoji bay lên. |
| `emoji` | `String` | Ký tự emoji. |
| `startedAt` | `DateTime` | Để tính vòng đời & dọn khi hết `kReactionTtl`. |

**Vòng đời**: tạo khi nhận `reaction` (hoặc khi tự bấm — hiển thị lạc quan, FR-008) → animate lên + mờ dần → xoá sau `kReactionTtl` (~2s). Giới hạn số `FlyingReaction` đồng thời trên một `targetIdentity` (ví dụ ≤5) để chống spam (SC-007).

---

## 3. Trạng thái giơ tay — `RaisedHand`

| Field | Kiểu | Ghi chú |
|---|---|---|
| `identity` | `String` | userId người giơ tay. |
| `name` | `String` | Tên hiển thị (lấy từ participant/metadata). |
| `raisedAt` | `DateTime` | Thời điểm giơ — dùng sắp xếp danh sách (FR-011). |

**Tập hợp**: `List<RaisedHand> raisedHands` giữ **thứ tự thời gian** (người giơ trước đứng trước).

**Chuyển trạng thái**:
- Nhận `hand{raised:true}` từ `X` chưa có → thêm `RaisedHand(X, now)`.
- Nhận `hand{raised:false}` từ `X` → xoá `X`.
- `X` rời phòng (biến mất khỏi participant list) → xoá `X`.
- Reconnect → dựng lại từ trạng thái thực tế, không giữ badge của người không còn hiện diện.

---

## 4. Người đang nói — mở rộng `CallTileInfo`

`CallTileInfo` hiện có (`identity, name, micMuted, cameraOn, videoTrack, avatarUrl, isLocal, mirror`) **thêm 1 field**:

| Field | Kiểu | Ghi chú |
|---|---|---|
| `isSpeaking` | `bool` | Từ `ActiveSpeakersChangedEvent`. Nhiều ô có thể `true` cùng lúc (chốt clarify). |

Không đổi các field cũ. `isSpeaking` chỉ ảnh hưởng render viền sáng (`participant_tile.dart`) và chọn ô lớn ở chế độ người nói.

---

## 5. Trạng thái hiển thị (cục bộ, không chia sẻ) — mở rộng `CallState`

`CallState` (plain immutable + `copyWith` thủ công, **không freezed**) thêm các field:

| Field | Kiểu | Mặc định | Ghi chú |
|---|---|---|---|
| `viewMode` | `CallViewMode` (`grid`\|`speaker`) | `grid` | Mặc định lưới (chốt clarify). Không ghi nhớ giữa các cuộc (A6). |
| `currentPage` | `int` | `0` | Trang lưới hiện tại; reset khi số người đổi làm trang không còn hợp lệ. |
| `raisedHands` | `List<RaisedHand>` | `[]` | Mục 3. |
| `flyingReactions` | `List<FlyingReaction>` | `[]` | Mục 2 (hoặc quản lý ở tầng widget cục bộ nếu gọn hơn — quyết định khi impl). |

**Ràng buộc**: các field này thuần UI, không phát ra ngoài, không lưu trữ. `copyWith` giữ đúng phong cách hiện tại của `CallState`.

---

## 6. Hằng số cấu hình (không magic number — Nguyên tắc I)

| Hằng số | Giá trị đề xuất | Ý nghĩa |
|---|---|---|
| `kEnvelopeVersion` | `1` | Phiên bản envelope hiện tại. |
| `kReactionEmojis` | 6–8 emoji | Palette reaction (A5). |
| `kReactionTtl` | `~2s` | Thời gian một reaction hiển thị (FR-007). |
| `kMaxReactionsPerTile` | `~5` | Trần reaction đồng thời/ô (SC-007). |
| `kTilesPerPage` | `6` | Ngưỡng phân trang lưới (A4, FR-017). |

Đặt trong file/namespace hằng số của feature call (không tạo `utils` chung).
