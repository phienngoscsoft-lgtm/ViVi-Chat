---
description: "Task list — Nâng cấp tương tác trong cuộc gọi (021)"
---

# Tasks: Nâng cấp tương tác trong cuộc gọi

**Input**: Design documents from `specs/021-call-in-call-interactions/`

**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md), [data-model.md](./data-model.md), [contracts/in-call-event-envelope.md](./contracts/in-call-event-envelope.md), [quickstart.md](./quickstart.md)

**Tests**: Feature không có boundary HTTP/DB (chỉ frontend, ephemeral). Test bắt buộc theo plan: **unit test codec envelope** + **widget test** cho từng user story (giơ tay/reaction/view mode). Viết test trước phần implement của story tương ứng.

**Organization**: Nhóm theo user story để triển khai & kiểm thử độc lập. Tất cả đường dẫn tương đối gốc repo (`chat_frontend/lib/...`).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong)
- **[Story]**: US1 / US2 / US3 (Setup/Foundational/Polish không gắn nhãn story)

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Hằng số cấu hình + dọn nợ kỹ thuật GĐ0, độc lập mọi story.

- [x] T001 [P] Tạo file hằng số tương tác call `chat_frontend/lib/features/call/call_interaction_constants.dart` với: `kEnvelopeVersion` (=1), `kReactionEmojis` (6–8 emoji), `kReactionTtl` (~2s), `kMaxReactionsPerTile` (~5), `kTilesPerPage` (=6). Có comment "vì sao" cho từng nhóm.
- [x] T002 [P] Gỡ toàn bộ ~11 dòng `debugPrint('[CALLPUSH] …')` và comment "log chẩn đoán tạm" trong `chat_frontend/lib/services/call_push_service.dart` (các dòng ~215, 217, 223, 250, 263, 266–268, 273, 287, 311, 320, 322, 329); giữ nguyên logic điều khiển luồng xung quanh (FR-019).

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Hạ tầng kênh sự kiện tức thời (GĐ0) — nền tảng US1. **US1 không thể bắt đầu trước khi phase này xong.**

**⚠️ CRITICAL**: Không code US1 trước khi hoàn tất phase này.

- [x] T003 [P] Tạo model kênh data: enum `CallDataType` (`reaction`, `hand`) + class `CallDataEvent` (`type`, `from`, `ts`, `payload`) trong `chat_frontend/lib/services/call_data_channel.dart` (theo [data-model.md](./data-model.md) §1).
- [x] T004 [US1] Viết **unit test codec TRƯỚC** trong `chat_frontend/test/services/call_data_channel_test.dart`: round-trip reaction/hand hợp lệ, và trả `null` với phiên bản lạ / type lạ / thiếu field / JSON hỏng (theo bảng ví dụ trong [contracts/in-call-event-envelope.md](./contracts/in-call-event-envelope.md)). Đảm bảo FAIL trước khi impl.
- [x] T005 Cài đặt codec + API trong `chat_frontend/lib/services/call_data_channel.dart`: `Uint8List encode(CallDataType, String from, Map payload)`, `CallDataEvent? decode(Uint8List)` (bỏ qua an toàn — FR-002/004), `publish(type, payload, {required bool reliable})`, `Stream<CallDataEvent> events`. Chạy T004 → xanh.
- [x] T006 Nối vào media: trong `chat_frontend/lib/services/call_media_service.dart._wireEvents()` thêm `listener.on<lk.DataReceivedEvent>(...)` đẩy bytes vào `CallDataChannel.decode` → stream; thêm hàm mỏng `publishData(Uint8List bytes, {required bool reliable})` bọc `room.localParticipant.publishData`. Không import widget.
- [x] T007 Đăng ký `CallDataChannel` (provider Riverpod `Provider<CallDataChannel>`) và cho `CallController` lắng nghe `events` stream (khung xử lý rỗng, các case điền ở US1). Hủy subscription khi cuộc gọi kết thúc/hangUp.

**Checkpoint**: 2 client gửi/nhận được gói tin qua data channel; unit test codec xanh.

---

## Phase 3: User Story 1 - Thả reaction & giơ tay (Priority: P1) 🎯 MVP

**Goal**: Người trong cuộc gọi thả emoji (bay ~2s trên ô người gửi) và bật/tắt giơ tay (badge ✋ + panel danh sách theo thứ tự thời gian).

**Independent Test**: 2 thiết bị trong 1 cuộc gọi — A thả emoji → B thấy bay trên ô A rồi tắt ~2s; A giơ tay → B thấy ✋ trên ô A + trong panel; A hạ tay/rời → biến mất.

### Tests for User Story 1 (viết trước)

- [x] T008 [P] [US1] Widget test giơ tay trong `chat_frontend/test/features/call/raised_hands_test.dart`: toggle giơ tay cập nhật badge ✋; nhiều người → panel liệt kê đúng **thứ tự thời gian**; người rời phòng bị loại khỏi danh sách (FR-010/011). Đảm bảo FAIL trước impl.
- [x] T009 [P] [US1] Widget test reaction trong `chat_frontend/test/features/call/reaction_overlay_test.dart`: nhận `reaction` → overlay emoji hiện trên ô đúng người rồi biến mất sau `kReactionTtl`; spam nhiều reaction bị giới hạn `kMaxReactionsPerTile` (FR-007, SC-007). Đảm bảo FAIL trước impl.

### Implementation for User Story 1

- [x] T010 [US1] Mở rộng state trong `chat_frontend/lib/features/call/call_state.dart`: thêm `List<RaisedHand> raisedHands` (mặc định `[]`) và (tùy chọn) `List<FlyingReaction> flyingReactions`; cập nhật `copyWith` thủ công theo phong cách hiện có (không freezed). Định nghĩa class `RaisedHand`/`FlyingReaction` (theo [data-model.md](./data-model.md) §2,§3).
- [x] T011 [US1] Trong `chat_frontend/lib/features/call/call_controller.dart`: xử lý sự kiện đến từ `CallDataChannel.events` — `reaction` → thêm `FlyingReaction` (bỏ khi hết TTL, trần theo `kMaxReactionsPerTile`); `hand` → thêm/xoá `RaisedHand` giữ thứ tự; bỏ qua sự kiện từ người không còn trong phòng (FR-005); prune `raisedHands` khi participant rời (đối chiếu `roomChangedStream`).
- [x] T012 [US1] Trong `call_controller.dart` thêm `publishReaction(String emoji)` (encode + `publishData` reliable=false, hiển thị lạc quan trên ô mình — FR-008) và `toggleRaisedHand()` (reliable=true, cập nhật lạc quan trạng thái mình).
- [x] T013 [P] [US1] Tạo `chat_frontend/lib/features/call/widgets/reaction_bar.dart`: palette `kReactionEmojis`, 1 chạm gọi `publishReaction`. Dùng `AppToast` nếu cần báo lỗi.
- [x] T014 [P] [US1] Tạo `chat_frontend/lib/features/call/widgets/raised_hands_sheet.dart`: bottom sheet liệt kê `raisedHands` theo thứ tự (tên + avatar), realtime theo state.
- [x] T015 [US1] Sửa `chat_frontend/lib/features/call/widgets/participant_tile.dart`: thêm overlay **emoji bay** (trôi lên + mờ dần trong `kReactionTtl`) và **badge ✋** khi identity thuộc `raisedHands`. Giữ badge mic/name hiện có.
- [x] T016 [US1] Sửa `chat_frontend/lib/features/call/widgets/call_controls.dart`: thêm nút **Reaction** (mở `reaction_bar`) và nút **Giơ tay** (toggle, đổi trạng thái active) + entry mở `raised_hands_sheet`. Giữ Row hiện có, gộp bớt vào menu "…" nếu chật.

**Checkpoint**: US1 hoạt động độc lập; T008/T009 xanh; kiểm tay reaction + giơ tay giữa 2 client đạt.

---

## Phase 4: User Story 2 - Active speaker & chế độ xem (Priority: P2)

**Goal**: Làm nổi bật tất cả người đang nói (viền sáng); chuyển chế độ **lưới** (mặc định) ↔ **người nói** (ô lớn + thumbnail), ô lớn theo người nói nổi trội.

**Independent Test**: cuộc gọi ≥3 người — người nói → ô viền sáng; nhiều người nói → nhiều ô sáng; bật chế độ người nói → người nói chiếm ô lớn, đổi theo người nói; về lưới → bố cục cũ; 1-1/nhóm không vỡ.

### Tests for User Story 2 (viết trước)

- [x] T017 [P] [US2] Widget test trong `chat_frontend/test/features/call/call_view_mode_test.dart`: đổi lưới↔người nói dựng đúng cây widget; `isSpeaking=true` → tile có viền sáng; ở chế độ người nói, đổi active speaker → ô lớn đổi (FR-013/014/015, SC-005). Đảm bảo FAIL trước impl.

### Implementation for User Story 2

- [x] T018 [US2] Sửa `chat_frontend/lib/services/call_media_service.dart`: `CallTileInfo` thêm `bool isSpeaking`; trong `_wireEvents()` đăng ký `listener.on<lk.ActiveSpeakersChangedEvent>(...)` cập nhật tập identity đang nói; `remoteParticipants()`/`localTile()` set `isSpeaking`. Ô lớn dùng speaker nổi trội (phần tử đầu danh sách active speakers).
- [x] T019 [US2] Mở rộng `chat_frontend/lib/features/call/call_state.dart`: thêm `enum CallViewMode { grid, speaker }` và field `viewMode` (mặc định `grid`) + `copyWith`; controller thêm `toggleViewMode()` trong `call_controller.dart`.
- [x] T020 [US2] Sửa `chat_frontend/lib/features/call/widgets/participant_tile.dart`: thêm **viền sáng** khi `participant.isSpeaking` (không phá overlay reaction/badge ✋ của US1).
- [x] T021 [US2] Refactor `_VideoLayout` trong `chat_frontend/lib/features/call/call_screen.dart` tách nhánh theo `viewMode`: **grid** giữ `GridView.count` + `_gridColumns` hiện có; **speaker** = 1 ô lớn (speaker nổi trội / mặc định người đầu) + `ListView` ngang thumbnail. Giữ nhánh grid mặc định để không vỡ 1-1/nhóm (FR-016).
- [x] T022 [US2] Sửa `chat_frontend/lib/features/call/widgets/call_controls.dart`: thêm nút **chuyển chế độ xem** (lưới ⇄ người nói) gọi `toggleViewMode`.

**Checkpoint**: US1 + US2 cùng chạy độc lập; T017 xanh; kiểm tay 1-1/3/4/8 người bố cục đúng.

---

## Phase 5: User Story 3 - Phân trang lưới (Priority: P3)

**Goal**: Khi số ô > `kTilesPerPage`, lưới chia trang có điều khiển lật; chuẩn bị chỗ cắm selective subscription (chưa bật).

**Independent Test**: hạ tạm `kTilesPerPage` để có >1 trang → lưới hiển thị đúng số ô/trang, có điều khiển lật, lật trang không trùng/sót; ≤ ngưỡng → không có điều khiển phân trang.

### Implementation for User Story 3

- [x] T023 [US3] Mở rộng `chat_frontend/lib/features/call/call_state.dart`: thêm `int currentPage` (mặc định 0) + `copyWith`; controller thêm điều hướng trang (`goToPage`/next/prev) trong `call_controller.dart`, reset khi số người thay đổi làm trang không hợp lệ.
- [x] T024 [US3] Thêm phân trang vào nhánh **grid** của `_VideoLayout` trong `chat_frontend/lib/features/call/call_screen.dart`: chỉ render tối đa `kTilesPerPage` ô/trang khi vượt ngưỡng, thêm chỉ báo + điều khiển lật (PageView hoặc nút ‹ ›); không hiển thị điều khiển khi ≤ ngưỡng (FR-017).
- [x] T025 [US3] Thêm hàm rỗng `// TODO(scale): setSubscribed(false) cho tile ngoài trang — bật khi nâng maxParticipants` trong `call_screen.dart`/`call_media_service.dart` (KHÔNG gọi — A7, FR giữ 8 người).

**Checkpoint**: US1 + US2 + US3 độc lập; phân trang đúng khi vượt ngưỡng, không đổi giới hạn 8.

---

## Phase 6: Polish & Cross-Cutting Concerns

- [x] T026 [P] Chạy `dart format .` trong `chat_frontend/` và sửa cảnh báo `flutter analyze` liên quan.
- [x] T027 [P] Cập nhật tài liệu chạm tới: đánh dấu GĐ0/1/2 trong [docs-app-chat/call-upgrade-plan.md](../../docs-app-chat/call-upgrade-plan.md) và [docs-app-chat/roadmap.md](../../docs-app-chat/roadmap.md) nếu có mục call.
- [x] T028 Chạy `flutter test` toàn bộ (`chat_frontend/`) — xanh.
- [ ] T029 Kiểm thử thủ công theo [quickstart.md](./quickstart.md) US1–US3 trên ≥2 client; đặc biệt smoke "cuộc gọi thứ 2 im lặng khi app nền" (làm trước khi chốt gỡ log) và xác minh không request backend khi reaction/giơ tay (SC-006).

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: không phụ thuộc — chạy ngay. T001, T002 song song.
- **Foundational (Phase 2)**: sau Setup — **BLOCKS US1**. Thứ tự nội bộ: T003 → T004 (test) → T005 → T006 → T007.
- **US1 (Phase 3)**: sau Foundational. Cần T001 (hằng số) + kênh data (T005–T007).
- **US2 (Phase 4)**: sau Setup; **độc lập data channel** (active speaker không dùng data channel) — về lý thuyết chạy song song US1, nhưng đụng chung `participant_tile.dart`, `call_controls.dart`, `call_screen.dart` với US1/US3 nên thực tế làm **tuần tự** P1 → P2 → P3.
- **US3 (Phase 5)**: sau US2 (dùng lại nhánh grid đã refactor ở T021).
- **Polish (Phase 6)**: sau khi các story mong muốn xong.

### Điểm cần lưu ý về file dùng chung (tránh xung đột)

- `participant_tile.dart`: T015 (US1) → T020 (US2). Làm tuần tự.
- `call_controls.dart`: T016 (US1) → T022 (US2). Làm tuần tự.
- `call_screen.dart`: T021 (US2) → T024/T025 (US3). Làm tuần tự.
- `call_state.dart`: T010 (US1) → T019 (US2) → T023 (US3). Làm tuần tự.
- `call_media_service.dart`: T006 (Found.) → T018 (US2). Làm tuần tự.

### Parallel Opportunities

- T001 ∥ T002 (Setup, khác file).
- Trong US1: T013 (reaction_bar) ∥ T014 (raised_hands_sheet) — file mới độc lập. T008 ∥ T009 (test khác file).
- Polish: T026 ∥ T027.

---

## Implementation Strategy

### MVP (chỉ US1)

1. Phase 1 Setup → 2. Phase 2 Foundational (data channel) → 3. Phase 3 US1 → **STOP & VALIDATE** reaction/giơ tay giữa 2 client → demo được (MVP GĐ0+1).

### Incremental

- Foundational xong → US1 (MVP) → US2 (active speaker/layout) → US3 (phân trang). Mỗi story test độc lập, không phá story trước.

---

## Notes

- `[P]` = khác file, không phụ thuộc. `[Story]` gắn task với user story để trace.
- Viết test (T004, T008, T009, T017) FAIL trước khi impl phần tương ứng.
- Commit sau mỗi task hoặc nhóm hợp lý.
- Tránh: task mơ hồ, sửa cùng file song song, phụ thuộc chéo phá tính độc lập của story.
- Toàn bộ ephemeral — không migration, không endpoint, giữ `maxParticipants=8`.
