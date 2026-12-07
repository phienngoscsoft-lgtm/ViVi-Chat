# Research — Nâng cấp tương tác trong cuộc gọi

**Feature**: 021-call-in-call-interactions | **Date**: 2026-07-21

Phase 0 — giải quyết các câu hỏi kỹ thuật trước khi thiết kế. Bối cảnh code đã khảo sát: `livekit_client ^2.8.0`, Riverpod `StateNotifier` (không freezed), `emoji_picker_flutter ^4.4.0` có sẵn, `call_media_service.dart._wireEvents()` hiện chỉ nghe 3 sự kiện vòng đời room.

---

## D1 — Cơ chế kênh sự kiện tức thời trong phòng gọi

**Decision**: Dùng **LiveKit data channel** — `room.localParticipant.publishData(Uint8List, reliable: bool, ...)` để gửi và lắng nghe `DataReceivedEvent` (qua `EventsListener<RoomEvent>` đã có trong `_wireEvents()`).

**Rationale**:
- Sự kiện reaction/giơ tay là **ephemeral, chỉ có nghĩa trong phiên gọi** → đúng tiêu chí "không chạm DB, không chạm backend" (A1, FR-012). Đi thẳng qua SFU tới mọi peer là con đường ngắn nhất, độ trễ thấp nhất (đáp ứng SC-001/002 ≤1s).
- Tái dùng hạ tầng LiveKit sẵn có, không thêm phụ thuộc mới.
- LiveKit hỗ trợ 2 mức tin cậy khớp FR-003: `reliable: false` (lossy, cho reaction — mất 1 emoji không sao) và `reliable: true` (cho hand/poll — không được mất).

**Alternatives considered**:
- *Centrifugo/Outbox* (như polls GĐ3): bền hơn nhưng thừa cho dữ liệu ephemeral, thêm round-trip qua backend, tăng độ trễ và phá nguyên tắc "không chạm backend" của đợt này. Để dành cho Poll/Q&A (feature sau, cần lưu kết quả).
- *Track metadata participant*: chỉ hợp trạng thái bền (như avatar hiện tại), không hợp sự kiện tức thời một lần như reaction.

---

## D2 — Định dạng envelope

**Decision**: JSON encode sang UTF-8 bytes, một envelope **versioned**:

```json
{ "v": 1, "type": "reaction|hand", "from": "<userId>", "ts": 1700000000000, "payload": { } }
```

- `reaction` → `payload: { "emoji": "👍" }`, gửi lossy.
- `hand` → `payload: { "raised": true|false }`, gửi reliable.

Chi tiết trong [contracts/in-call-event-envelope.md](./contracts/in-call-event-envelope.md).

**Rationale**:
- `v` cho phép mở rộng `type` mới (poll_open/poll_vote… ở GĐ3) mà không phá client cũ (Open/Closed — Nguyên tắc III). Client bỏ qua `v` không hỗ trợ và `type` lạ (FR-002/004).
- JSON đủ nhẹ ở quy mô ≤8 người và tần suất thấp; dễ đọc/debug hơn binary. Không cần tối ưu sớm (Nguyên tắc IV).
- `from` lấy từ participant identity (đã là userId trong hệ thống token hiện tại) → cross-check với danh sách participant để bỏ sự kiện của người đã rời (FR-005).

**Alternatives considered**: protobuf/binary — tiết kiệm byte nhưng thừa ở quy mô này, tăng chi phí đọc-hiểu. Bỏ.

---

## D3 — Codec đặt ở đâu, biên tách thế nào

**Decision**: Tạo `services/call_data_channel.dart` **mới**, chứa:
- Model `CallDataEvent` (đã decode) + enum `CallDataType`.
- `Uint8List encode(...)` / `CallDataEvent? decode(Uint8List)` (trả `null` nếu gói hỏng/không hỗ trợ — FR-004).
- Bọc `publish(CallDataType, payload, {required bool reliable})` gọi `publishData`.
- `Stream<CallDataEvent> events` để `CallController` nghe.

`call_media_service.dart` chỉ thêm: (a) đăng ký `listener.on<DataReceivedEvent>` đẩy bytes vào `CallDataChannel`; (b) hàm `publishData(bytes, reliable)` mỏng bọc `localParticipant.publishData`; (c) `ActiveSpeakersChangedEvent` cập nhật speaking.

**Rationale**: giữ `CallMediaService` tập trung vào media/room; codec là mối quan tâm riêng, **dễ xoá độc lập** nếu bỏ tính năng (Nguyên tắc II & V "dễ xoá"). Không import widget trong service.

**Alternatives considered**: nhét thẳng codec vào `CallMediaService` — nhanh hơn nhưng trộn 2 mối quan tâm, khó test codec riêng. Bỏ.

---

## D4 — Active speaker

**Decision**: Nghe `ActiveSpeakersChangedEvent` của LiveKit → cập nhật tập identity đang nói; `CallTileInfo` thêm `bool isSpeaking`. Làm nổi bật **tất cả** ô đang nói (viền sáng — chốt clarify). Ở chế độ người nói, ô lớn = người nói **nổi trội nhất** (phần tử đầu danh sách active speakers của LiveKit, đã sắp theo audio level).

**Rationale**: `ActiveSpeakersChangedEvent` là API chính thức, đã khử nhiễu/debounce ở SDK → mượt hơn tự tính từ `audioLevel` (A3). Nhiều người nói cùng lúc là hành vi đã chốt ở clarify.

**Alternatives considered**: tự polling `participant.audioLevel`/`isSpeaking` mỗi khung — tốn CPU, phải tự debounce, dễ nhấp nháy. Bỏ.

---

## D5 — Refactor layout: lưới / người nói / phân trang

**Decision**:
- Thêm `enum CallViewMode { grid, speaker }` (mặc định `grid` — chốt clarify) vào state.
- `_VideoLayout` tách nhánh theo `viewMode`:
  - **grid**: giữ `GridView.count` + `_gridColumns` hiện có, bọc thêm phân trang.
  - **speaker**: 1 ô lớn (active speaker nổi trội / mặc định người đầu) + `ListView` ngang thumbnail.
- **Phân trang**: hằng số `kTilesPerPage` (ví dụ 6). Nếu `tiles.length > kTilesPerPage` → chia trang, thêm chỉ báo + điều khiển lật (PageView hoặc nút ‹ ›). Ở ≤8 và page size 6 sẽ có tối đa 2 trang.
- **Selective subscription**: để một hàm rỗng `// TODO(scale): setSubscribed(false) cho tile ngoài trang — bật khi nâng maxParticipants` — **không gọi** (A7, FR chưa yêu cầu).

**Rationale**: giữ nhánh grid cũ làm mặc định để không vỡ 1-1/nhóm (FR-016, SC-005, rủi ro "refactor layout" trong plan gốc). Page size là hằng số cấu hình (A4), không magic number.

**Alternatives considered**: viết lại toàn bộ layout engine — rủi ro cao, phá hành vi hiện có. Bỏ; đi hướng bọc thêm quanh code cũ.

---

## D6 — Reaction UI: palette & hiệu ứng bay

**Decision**:
- **Palette**: dựng `reaction_bar.dart` mới với **hằng số 6–8 emoji** (`kReactionEmojis = ['👍','❤️','😂','😮','😢','👏','🎉','🙏']` — chốt danh sách khi impl). Không mở full `emoji_picker_flutter` cho reaction (thao tác nhanh, 1 chạm).
- **Hiệu ứng bay**: overlay trong `participant_tile.dart` — emoji xuất hiện, trôi lên + mờ dần trong `kReactionTtl` (~2s) rồi biến mất. Giới hạn số emoji đồng thời trên một ô (ví dụ ≤5, drop bớt khi spam — SC-007).
- Người gửi cũng thấy overlay trên ô của chính mình (FR-008): xử lý local ngay khi bấm, không chờ echo.

**Rationale**: palette rút gọn đúng A5 và nhanh hơn full picker. `emoji_picker_flutter` vẫn có sẵn nếu sau muốn mở rộng. TTL + giới hạn đồng thời chống tồn đọng.

**Alternatives considered**: tái dùng `UnifiedComposerPicker` (full emoji) — quá nặng cho thao tác reaction nhanh. Bỏ, nhưng ghi chú có thể tái dùng khi cần "chọn emoji khác".

---

## D7 — Giơ tay: trạng thái & panel

**Decision**:
- `CallState` thêm `List<RaisedHand> raisedHands` (giữ thứ tự thời gian — FR-011). Mỗi phần tử: `identity`, `name`, `raisedAt`.
- Nhận `hand{raised:true}` → thêm nếu chưa có; `hand{raised:false}` → xoá. Người rời phòng → xoá khỏi danh sách (đối chiếu participant list trong `roomChangedStream`).
- Badge ✋ trên `participant_tile.dart`; panel `raised_hands_sheet.dart` (bottom sheet) liệt kê theo thứ tự.
- Trạng thái giơ tay của mình: cập nhật lạc quan tại chỗ khi toggle (FR-008), gửi reliable.
- Khi kết nối lại: dựng lại từ sự kiện thực tế; không giữ badge cũ nếu người đó không còn trong phòng (edge case reconnect).

**Rationale**: `List` giữ thứ tự tự nhiên hơn `Set` cho yêu cầu "theo thời gian" (FR-011). Reliable đảm bảo không kẹt/mất trạng thái (SC-002).

**Alternatives considered**: `Set<String>` — mất thông tin thứ tự, phải thêm cấu trúc phụ. Bỏ.

---

## D8 — Dọn nợ log `[CALLPUSH]`

**Decision**: Gỡ toàn bộ ~11 `debugPrint('[CALLPUSH] …')` trong `call_push_service.dart` (các dòng ~217, 223, 250, 263, 266–268, 273, 287, 311, 320, 322, 329) và comment "log chẩn đoán tạm" ở dòng ~215. Giữ nguyên logic điều khiển luồng xung quanh (guard trùng cuộc, quá hạn…) — chỉ bỏ dòng log.

**Rationale**: FR-019 + Nguyên tắc V (không để log chẩn đoán rò rỉ ở bản phát hành). Đây là dọn dẹp thuần, không đổi hành vi.

**Lưu ý**: kịch bản "cuộc gọi thứ 2 im lặng khi app nền" (ghi chú dự án) cần smoke end-to-end **trước khi** gỡ log để chắc chắn không còn cần chẩn đoán — đưa vào quickstart như một bước kiểm thử thủ công.
