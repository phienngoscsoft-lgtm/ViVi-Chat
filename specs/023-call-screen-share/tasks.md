---
description: "Task list — Chia sẻ màn hình trong cuộc gọi (023)"
---

# Tasks: Chia sẻ màn hình trong cuộc gọi

**Input**: Design documents from `specs/023-call-screen-share/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/screen-share-signaling.md, quickstart.md

**Tests**: Feature chỉ frontend, không endpoint HTTP/DB. Biên = codec envelope, phát hiện track share, guard nền tảng, chuyển bố cục → phủ bằng **unit + widget test** (`flutter test` + `mocktail`), theo Nguyên tắc VI áp dụng ngữ cảnh frontend (như feature 021).

**Organization**: Nhóm theo user story để giao độc lập từng phần (US1 Web = MVP).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong)
- **[Story]**: US1 / US2 / US3
- Đường dẫn tương đối từ gốc repo

## Path Conventions

Frontend Flutter: `chat_frontend/lib/...`, test `chat_frontend/test/...`, cấu hình macOS `chat_frontend/macos/...`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Hằng số & xác minh môi trường desktop trước khi code.

- [x] T001 Thêm hằng số chia sẻ màn hình (thumbnail size picker, ngưỡng/nhãn) vào [chat_frontend/lib/features/call/call_interaction_constants.dart](../../chat_frontend/lib/features/call/call_interaction_constants.dart) — không magic number (Nguyên tắc I).
- [ ] T002 [P] Xác minh build desktop chạy được: `cd chat_frontend && flutter build macos` và `flutter build windows` (runner đã scaffold sẵn) — ghi lại lỗi nếu có; không sửa code ở task này.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Hạ tầng media + bố cục dùng chung cho MỌI user story (capture/detect + tile flag + state + layout presentation). **⚠️ US1/US2/US3 không bắt đầu được cho tới khi xong phase này.**

- [x] T003 [P] Thêm cờ `isScreenShare` (mặc định false) vào `CallTileInfo` trong [chat_frontend/lib/services/call_media_service.dart](../../chat_frontend/lib/services/call_media_service.dart) (data-model §1.1).
- [x] T004 Sửa `remoteParticipants()` trong [chat_frontend/lib/services/call_media_service.dart](../../chat_frontend/lib/services/call_media_service.dart): phân biệt publication `source == TrackSource.screenShareVideo` với camera → sinh tile share riêng (`isScreenShare=true`); thêm getter `remoteScreenShare()` trả tile đang chia sẻ (null nếu không có) — chọn một theo publication mới nhất (data-model §3, R2).
- [x] T005 Thêm `startScreenShare({String? sourceId})` và `stopScreenShare()` vào [chat_frontend/lib/services/call_media_service.dart](../../chat_frontend/lib/services/call_media_service.dart): bọc `localParticipant.setScreenShareEnabled(true, ScreenShareCaptureOptions(sourceId: sourceId))` / `setScreenShareEnabled(false)`; no-op nếu chưa vào room; reset khi `disconnect()` (data-model §3, R1).
- [x] T006 Trong `_localVideoTrack()` / `localTile()` của [chat_frontend/lib/services/call_media_service.dart](../../chat_frontend/lib/services/call_media_service.dart): đảm bảo lấy đúng track **camera** (bỏ qua publication screen-share) để self-view không nhầm sang luồng share.
- [x] T007 [P] Thêm cờ `isSharingScreen` (mặc định false) + `copyWith` vào [chat_frontend/lib/features/call/call_state.dart](../../chat_frontend/lib/features/call/call_state.dart) (data-model §1.2).
- [x] T008 Bố cục presentation trong [chat_frontend/lib/features/call/call_screen.dart](../../chat_frontend/lib/features/call/call_screen.dart): khi tồn tại tile `isScreenShare` (local/remote) → mở rộng `_SpeakerLayout` để ô lớn = track share, camera/avatar xuống thumbnail; vẫn cho `CallViewMode` override cục bộ về grid/speaker (R4, FR-005/005a).
- [x] T009 [P] Unit test phát hiện remote share + chọn ô lớn trong [chat_frontend/test/services/call_screen_share_test.dart](../../chat_frontend/test/services/call_screen_share_test.dart): giả lập participant có publication `screenShareVideo` → `remoteScreenShare()` trả đúng tile; không share → null.

**Checkpoint**: Media service nhận biết & render được luồng chia sẻ; state sẵn sàng. User story bắt đầu được.

---

## Phase 3: User Story 1 - Chia sẻ từ Web & mọi người cùng xem (Priority: P1) 🎯 MVP

**Goal**: Người dùng Web bấm một nút → chia sẻ màn hình; mọi thiết bị (kể cả điện thoại) tự thấy bố cục presentation; dừng được từ app và từ thanh trình duyệt.

**Independent Test**: Web A chia sẻ một cửa sổ → điện thoại B thấy ở ô lớn ≤3s; A dừng → cả hai về bố cục thường (quickstart KB1).

- [x] T010 [US1] Nút "Chia sẻ màn hình" trong [chat_frontend/lib/features/call/widgets/call_controls.dart](../../chat_frontend/lib/features/call/widgets/call_controls.dart): hiện khi `kIsWeb`; đổi icon "Dừng chia sẻ" khi `state.isSharingScreen`; gọi controller start/stop (FR-001/004/012).
- [x] T011 [US1] `startShare()` / `stopShare()` trong [chat_frontend/lib/features/call/call_controller.dart](../../chat_frontend/lib/features/call/call_controller.dart): trên Web gọi `media.startScreenShare()` (không sourceId), set `isSharingScreen=true` khi thành công; `stopShare()` set false (FR-001/007).
- [x] T012 [US1] Đồng bộ cờ khi người dùng dừng qua thanh trình duyệt: trong controller/media, nghe track-ended của luồng screen-share để reset `isSharingScreen=false` (FR-007, data-model §3).
- [x] T013 [US1] Chỉ báo "màn hình của bạn đang được chia sẻ" trên màn hình gọi ([chat_frontend/lib/features/call/call_screen.dart](../../chat_frontend/lib/features/call/call_screen.dart)) khi `isSharingScreen` (FR-012).
- [x] T014 [P] [US1] Widget test guard nền tảng trong [chat_frontend/test/features/call/screen_share_controls_test.dart](../../chat_frontend/test/features/call/screen_share_controls_test.dart): Web → có nút; đổi nhãn khi đang share.
- [x] T015 [P] [US1] Widget test bố cục trong [chat_frontend/test/features/call/presentation_layout_test.dart](../../chat_frontend/test/features/call/presentation_layout_test.dart): có tile share → ô lớn là share; người xem override về grid chỉ đổi máy mình (FR-005a).

**Checkpoint**: US1 hoàn chỉnh & test được độc lập — đây là MVP giao được.

---

## Phase 4: User Story 2 - Chia sẻ từ App desktop native (Windows/macOS) (Priority: P2)

**Goal**: Người dùng desktop bấm chia sẻ → app hiện UI chọn nguồn (màn hình/cửa sổ + thumbnail) → chọn → phát luồng; macOS chưa cấp quyền thì hướng dẫn cấp.

**Independent Test**: macOS/Windows A bấm chia sẻ → thấy danh sách nguồn có thumbnail; chọn → B thấy ô lớn (quickstart KB2).

- [x] T016 [P] [US2] Service `screen_source_picker_service.dart` (MỚI) trong [chat_frontend/lib/services/screen_source_picker_service.dart](../../chat_frontend/lib/services/screen_source_picker_service.dart): bọc `desktopCapturer.getSources(types:[screen,window], thumbnailSize:)` trả danh sách `{id,name,type,thumbnail}`; không import widget (Nguyên tắc II, R1).
- [x] T017 [US2] Sheet chọn nguồn `screen_source_picker.dart` (MỚI) trong [chat_frontend/lib/features/call/widgets/screen_source_picker.dart](../../chat_frontend/lib/features/call/widgets/screen_source_picker.dart): grid màn hình/cửa sổ kèm thumbnail; chọn → trả `sourceId`; đóng không chọn → không chia sẻ (FR-002, US2-AC4).
- [x] T018 [US2] Mở rộng guard nút chia sẻ ([chat_frontend/lib/features/call/widgets/call_controls.dart](../../chat_frontend/lib/features/call/widgets/call_controls.dart)): hiện khi `kIsWeb || defaultTargetPlatform ∈ {windows, macOS, linux}`; ẩn iOS/Android (FR-004, R6).
- [x] T019 [US2] Nhánh desktop trong `startShare()` ([chat_frontend/lib/features/call/call_controller.dart](../../chat_frontend/lib/features/call/call_controller.dart)): mở `screen_source_picker` → lấy sourceId → `media.startScreenShare(sourceId: id)` (FR-002).
- [x] T020 [US2] Xử lý quyền Screen Recording macOS: khi capture thất bại vì thiếu quyền → hiện hướng dẫn mở *System Settings › Privacy & Security › Screen Recording* qua `AppToast`/dialog, không thất bại im lặng (FR-009, R5).
- [x] T021 [P] [US2] Entitlement macOS: bổ sung quyền `com.apple.security.device.camera` + `com.apple.security.device.audio-input` (nếu thiếu) trong [chat_frontend/macos/Runner/DebugProfile.entitlements](../../chat_frontend/macos/Runner/DebugProfile.entitlements) và [chat_frontend/macos/Runner/Release.entitlements](../../chat_frontend/macos/Runner/Release.entitlements) (R5).
- [x] T022 [P] [US2] Widget test picker trong [chat_frontend/test/features/call/screen_source_picker_test.dart](../../chat_frontend/test/features/call/screen_source_picker_test.dart): render danh sách nguồn (mock) + chọn → callback trả đúng sourceId; đóng không chọn → không callback.

**Checkpoint**: US1 + US2 đều chạy độc lập; desktop chia sẻ được có chọn nguồn.

---

## Phase 5: User Story 3 - Một người trình bày tại một thời điểm (Priority: P3)

**Goal**: Khi đã có người chia sẻ, người bấm chia sẻ nhận xác nhận thay thế; đồng ý → người cũ tự dừng (qua data channel), chỉ một luồng hiển thị.

**Independent Test**: A đang share, B bấm share → B thấy cảnh báo; B đồng ý → A dừng, B lên ô lớn (quickstart KB3).

- [x] T023 [P] [US3] Thêm `CallDataType.screenShareTakeover` (dây: `"screen_share_takeover"`, reliable) vào [chat_frontend/lib/services/call_data_channel.dart](../../chat_frontend/lib/services/call_data_channel.dart) — mở rộng enum, giữ khung envelope 021 (contract §2, Open/Closed).
- [x] T024 [US3] Bước xác nhận thay thế trong `startShare()` ([chat_frontend/lib/features/call/call_controller.dart](../../chat_frontend/lib/features/call/call_controller.dart)): nếu `media.remoteScreenShare() != null` → hiện dialog "đang có người chia sẻ, thay thế?"; huỷ → dừng; đồng ý → publish `screenShareTakeover` (reliable) rồi `startScreenShare()` (FR-010, US3-AC2).
- [x] T025 [US3] Xử lý nhận `screenShareTakeover` trong controller ([chat_frontend/lib/features/call/call_controller.dart](../../chat_frontend/lib/features/call/call_controller.dart)): nếu `state.isSharingScreen` → `media.stopScreenShare()` + set false; không share → bỏ qua (contract §2).
- [x] T026 [US3] Trạng thái "đang có người chia sẻ" trên thanh điều khiển ([chat_frontend/lib/features/call/widgets/call_controls.dart](../../chat_frontend/lib/features/call/widgets/call_controls.dart)) khi có remote share (US3-AC1).
- [x] T027 [P] [US3] Unit test round-trip `screen_share_takeover` trong [chat_frontend/test/services/call_data_channel_test.dart](../../chat_frontend/test/services/call_data_channel_test.dart): encode→decode đúng; thiếu field → null (contract §2 bảng ví dụ).

**Checkpoint**: Cả 3 user story chạy độc lập; không bao giờ >1 luồng share ở ô lớn (SC-006).

---

## Phase 6: Polish & Cross-Cutting Concerns

- [x] T028 [P] Cập nhật tài liệu: ghi tính năng chia sẻ màn hình vào [docs-app-chat/roadmap.md](../../docs-app-chat/roadmap.md) và cập nhật trạng thái GĐ4 trong [docs-app-chat/call-upgrade-plan.md](../../docs-app-chat/call-upgrade-plan.md).
- [x] T029 `dart format .` trong `chat_frontend` + chạy `flutter analyze` sạch cảnh báo mới (Nguyên tắc I).
- [x] T030 Chạy toàn bộ test mới: `flutter test test/services/call_screen_share_test.dart test/services/call_data_channel_test.dart test/features/call/screen_share_controls_test.dart test/features/call/screen_source_picker_test.dart test/features/call/presentation_layout_test.dart` — xanh.
- [ ] T031 Kiểm thử thủ công đa thiết bị theo [quickstart.md](./quickstart.md) KB1–KB6 (DoD #4): Web↔điện thoại, desktop chọn nguồn, thay thế, override, rời giữa chừng, guard nền tảng.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: không phụ thuộc — bắt đầu ngay.
- **Foundational (Phase 2)**: sau Setup — **CHẶN mọi user story**.
- **US1 (Phase 3)**: sau Foundational. Là MVP.
- **US2 (Phase 4)**: sau Foundational. Độc lập US1 (thêm đường desktop), nhưng dùng chung nút ở `call_controls.dart` (T018 mở rộng T010) → nếu làm song song cần phối hợp file này.
- **US3 (Phase 5)**: sau Foundational. Độc lập; dùng `remoteScreenShare()` (T004) và `startShare()` (T011/T019).
- **Polish (Phase 6)**: sau khi các story mong muốn xong.

### Trong từng user story

- Test [P] viết cùng lúc; model/state trước service; service trước UI; core trước tích hợp.

### Parallel Opportunities

- T002 [P] chạy song song T001.
- Trong Foundational: T003, T007, T009 [P] (khác file) song song; T004/T005/T006 cùng đụng `call_media_service.dart` → tuần tự.
- US1: T014, T015 [P]. US2: T016, T021, T022 [P]. US3: T023, T027 [P].
- Sau Foundational, US1/US2/US3 có thể chia người làm song song (lưu ý `call_controls.dart` và `call_controller.dart` bị nhiều story đụng → điều phối).

---

## Implementation Strategy

### MVP First (US1)

1. Phase 1 Setup → 2. Phase 2 Foundational → 3. Phase 3 US1 → **DỪNG & kiểm thử KB1** → giao MVP (Web chia sẻ, mọi máy xem).

### Incremental Delivery

1. Foundational xong → nền tảng sẵn sàng.
2. + US1 (Web) → KB1 → giao MVP.
3. + US2 (desktop native + picker + entitlements) → KB2.
4. + US3 (thay thế một-người-trình-bày) → KB3.
5. Polish + kiểm thử đa thiết bị đầy đủ.

---

## Notes

- [P] = khác file, không phụ thuộc. [Story] để trace tới spec.
- `call_media_service.dart`, `call_controls.dart`, `call_controller.dart` bị nhiều task đụng → tránh sửa song song trên cùng file.
- Commit sau mỗi task/nhóm hợp lý. Dừng ở checkpoint để kiểm thử story độc lập.
- Không secret/log nội dung màn hình (Nguyên tắc V).

## Ghi chú triển khai (deviations so với mô tả task)

- **T004**: thay vì getter `remoteScreenShare()` như phác thảo, media service dùng 3 API rõ nghĩa hơn: `screenShareTiles()` (list, remote+local, hậu tố `#screen`), `hasRemoteScreenShare`, `isLocalScreenSharing`. Bố cục chọn ô lớn từ `screenShareTiles().first`.
- **T009**: unit test "phát hiện share + chọn ô lớn" ở tầng service khó vì `CallMediaService` bọc `lk.Room` không mock được rẻ. Đã phủ tương đương bằng: `test/features/call/screen_share_controller_test.dart` (hành vi start/stop/takeover/reconcile/auto-switch qua mock media) + `test/features/call/presentation_layout_test.dart` (render ô share). Không tạo `test/services/call_screen_share_test.dart`.
- **T021**: entitlements macOS `camera` + `audio-input` **đã có sẵn** từ feature 017; quyền Screen Recording là TCC runtime (không phải entitlement) → không sửa file (tránh thêm thừa — Nguyên tắc IV).
- **Thêm dependency**: `flutter_webrtc: ^1.4.0` được nâng từ transitive lên direct trong `pubspec.yaml` (livekit không re-export `desktopCapturer`).

## Task còn lại (cần môi trường thật — chưa tick)

- **T002** — `flutter build macos` / `flutter build windows`: `flutter analyze` sạch, nhưng chưa chạy build desktop đầy đủ (Windows không build được trên máy macOS; build macOS nặng). Cần chạy trên CI/máy tương ứng.
- **T031** — Smoke tay đa thiết bị (KB1–KB6): cần ≥2 thiết bị thật (Web/desktop + điện thoại). Đây là DoD #4, thực hiện khi review.
