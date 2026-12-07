# Implementation Plan: Chia sẻ màn hình trong cuộc gọi

**Branch**: `023-call-screen-share` | **Date**: 2026-07-21 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/023-call-screen-share/spec.md`

## Summary

Bổ sung **chia sẻ màn hình** cho tính năng gọi LiveKit hiện có (1-1 và nhóm ≤8), tận dụng track source `screenShareVideo` của LiveKit + bố cục speaker/thumbnail đã dựng ở feature 021:

1. **Chia sẻ từ Web (US1, P1)** — nút "Chia sẻ màn hình" gọi `setScreenShareEnabled(true)`; trình duyệt tự mở `getDisplayMedia` (chọn màn hình/cửa sổ/tab). Gần như cắm-là-chạy.
2. **Chia sẻ từ desktop native Windows/macOS (US2, P2)** — vì desktop không có hộp thoại chọn nguồn của trình duyệt, ứng dụng tự dựng **UI chọn nguồn** từ `desktopCapturer.getSources()` (màn hình/cửa sổ + thumbnail jpeg), rồi publish với `ScreenShareCaptureOptions(sourceId: ...)`. macOS cần quyền **Screen Recording** (TCC) + entitlement; hướng dẫn cấp quyền thay vì thất bại im lặng.
3. **Bố cục trình bày + một-người-trình-bày (US3, P3)** — phát hiện remote track có `source == screenShareVideo` → tự chuyển bố cục "presentation" (track chia sẻ ở ô lớn, camera xuống thumbnail); người xem override cục bộ về lưới/người-nói. Quy tắc "một người tại một thời điểm" (theo Zoom): người mới nhận **xác nhận thay thế** → gửi tín hiệu qua **kênh data channel 021** cho người đang chia sẻ tự dừng.

**Đây là thay đổi CHỦ YẾU FRONTEND + cấu hình target desktop.** Không thêm entity DB, không thêm endpoint backend, không sửa cấu hình LiveKit server, **không nâng `maxParticipants` (giữ 8)**. Tín hiệu "thay thế người trình bày" là ephemeral, đi qua kênh data channel sẵn có (feature 021) — không chạm backend/Centrifugo.

## Technical Context

**Language/Version**: Dart 3.x / Flutter 3.x

**Primary Dependencies**:
- `livekit_client: ^2.8.0` (đang khoá 2.8.1) — dùng `LocalParticipant.setScreenShareEnabled(bool, {ScreenShareCaptureOptions})`, `ScreenShareCaptureOptions(sourceId:)`, `TrackSource.screenShareVideo` (để publish + phát hiện remote share). **Chưa dùng trong repo.**
- `flutter_webrtc: 1.4.0` — đã có (transitive qua livekit_client). Dùng `desktopCapturer.getSources(types:, thumbnailSize:)` trả `List<DesktopCapturerSource>` với `.id`, `.name`, `.type` (screen/window), `.thumbnail` (Uint8List JPEG) để dựng UI chọn nguồn desktop.
- `flutter_riverpod` — `StateNotifier`/`Provider` theo pattern repo (không codegen, không freezed).
- `call_data_channel.dart` (feature 021) — tái dùng envelope versioned; **thêm** một `CallDataType.screenShareTakeover` (reliable) để báo người đang share dừng khi bị thay thế.

**Storage**: N/A — trạng thái chia sẻ là ephemeral, suy ra từ track publications của LiveKit + cờ cục bộ. Không ghi DB, không gọi backend.

**Testing**: `flutter test` + `mocktail`. Unit test cho: phát hiện remote screen-share track, codec envelope takeover, chọn ô lớn ở bố cục presentation. Widget test cho: guard hiện/ẩn nút theo nền tảng, UI chọn nguồn desktop, tự chuyển & override bố cục.

**Target Platform**:
- **Xem** (mọi track chia sẻ): tất cả target hiện có — Flutter Android/iOS + Web + desktop.
- **Chia sẻ**: **Web + Windows + macOS**. Ẩn nút trên Android/iOS.
- Runner desktop (`windows/`, `macos/`, `linux/`) **đã scaffold sẵn** trong repo → không cần dựng target từ đầu; chỉ cần bổ sung entitlement macOS + xác minh build/đóng gói.

**Project Type**: mobile-app (Flutter), thay đổi khu trú trong `chat_frontend/lib` + cấu hình `macos/` (entitlements).

**Performance Goals**:
- Người xem (kể cả điện thoại) thấy nội dung chia sẻ ở ô lớn ≤ 3s sau khi người trình bày chọn nguồn (SC-002).
- Dừng chia sẻ → mọi người quay lại bố cục thường ≤ 3s, không tàn dư (SC-003).
- Không bao giờ >1 luồng chia sẻ hiển thị đồng thời (SC-006).

**Constraints**:
- KHÔNG chạm backend/DB/Centrifugo — chia sẻ màn hình và tín hiệu thay-thế đều ephemeral (nguyên tắc "ephemeral vs bền").
- Giữ `maxParticipants = 8` (FR-011). Screen share ~1 Mbps/luồng, chấp nhận ở quy mô ≤8 với 1 node.
- Chỉ chia sẻ hình, **không** audio hệ thống đợt này (clarification 2026-07-21).
- Nút chia sẻ chỉ hiện Web/desktop; ẩn iOS/Android (FR-004) — theo pattern `kIsWeb` + `defaultTargetPlatform` sẵn có trong `call_controls.dart`.

**Scale/Scope**: ≤8 người/cuộc gọi; ~1 service mới (source picker helper) + 2 widget mới + sửa ~5 file hiện có + 1 entitlement macOS. US1 (Web) độc lập, giao trước; US2 (desktop) là cột mốc bổ sung entitlement/build.

## Constitution Check

*GATE: Phải qua trước Phase 0. Re-check sau Phase 1.*

| Nguyên tắc | Đánh giá | Kết luận |
|---|---|---|
| **I. Code dễ đọc** | Hằng số có tên cho bitrate/thumbnail size/ngưỡng; tên hàm nói ý đồ (`startScreenShare`, `stopScreenShare`, `screenShareTile`, `remoteScreenShare`). Không magic string cho track source (dùng enum SDK). | PASS |
| **II. Separation of concerns** | Logic capture/publish nằm trong `call_media_service.dart` (IO wrapper LiveKit) + helper chọn nguồn desktop trong `services/` (không import widget). State cục bộ ở `CallController`/`CallState`. UI ở `features/call/`. Phụ thuộc `features → services → core` một chiều. | PASS |
| **III. Dễ mở rộng** | Tái dùng envelope versioned 021 — thêm `type` mới (`screen_share_takeover`) không phá contract cũ (Open/Closed). Bố cục presentation dựng trên `_SpeakerLayout` sẵn có, không viết lại. | PASS |
| **IV. Không over-engineer** | Không thêm backend/DB/endpoint cho thứ ephemeral. Không dựng abstraction "provider chia sẻ" — chỉ mở rộng service hiện có. Quy tắc một-người-share xử lý bằng 1 tín hiệu data channel, không state machine thừa. | PASS |
| **V. Bảo mật** | Không secret mới. Không log nội dung màn hình/PII. Entitlement macOS chỉ mở đúng quyền Screen Recording/camera cần thiết. | PASS |
| **VI. Test ở biên (NON-NEGOTIABLE)** | Feature không có endpoint HTTP/DB. Biên = phát hiện track share, codec takeover, guard nền tảng, chuyển bố cục → phủ bằng unit + widget test (như 021). Test thủ công đa thiết bị bắt buộc (DoD #4). | PASS (đúng ngữ cảnh frontend) |
| **VII. Vietnamese-first** | Spec, plan, research, quickstart, comment "vì sao" tiếng Việt; định danh code tiếng Anh. | PASS |

**Kết luận Gate**: PASS, không có vi phạm cần ghi Complexity Tracking.

> **Lưu ý cột mốc desktop (US2)**: Việc "bật target desktop" từng bị đánh dấu rủi ro cao trong call-upgrade-plan. Khảo sát thực tế cho thấy **runner Windows/macOS đã tồn tại** trong repo (feature 019/020 đã bật cho pdf/office preview desktop) → rủi ro giảm mạnh, chỉ còn entitlement macOS + đóng gói/ký. Không phát sinh vi phạm hiến pháp.

## Project Structure

### Documentation (this feature)

```text
specs/023-call-screen-share/
├── plan.md              # File này
├── research.md          # Phase 0 — quyết định kỹ thuật (API capture, quyền OS, quy tắc share)
├── data-model.md        # Phase 1 — thực thể ephemeral + state UI
├── quickstart.md        # Phase 1 — cách chạy & kịch bản kiểm thử thủ công đa thiết bị
├── contracts/
│   └── screen-share-signaling.md   # Contract: track source + envelope takeover data channel
└── checklists/
    └── requirements.md  # (đã tạo ở /speckit-specify)
```

### Source Code (repository root)

Thay đổi khu trú trong `chat_frontend/lib` + `chat_frontend/macos/` (entitlement). Không đụng `chat-backend/`, `centrifugo/`, `livekit/` (config server).

```text
chat_frontend/lib/
├── services/
│   ├── call_media_service.dart          # SỬA — startScreenShare/stopScreenShare;
│   │                                    #        CallTileInfo.isScreenShare; tách camera vs share
│   │                                    #        khi lấy videoTrack; getter remoteScreenShare()
│   ├── screen_source_picker_service.dart # MỚI — bọc desktopCapturer.getSources() (chỉ desktop)
│   └── call_data_channel.dart           # SỬA — thêm CallDataType.screenShareTakeover
└── features/call/
    ├── call_controller.dart             # SỬA — startShare()/stopShare(), xử lý takeover đến/đi,
    │                                    #        cờ isSharing, đồng bộ viewMode → presentation
    ├── call_state.dart                  # SỬA — thêm cờ isSharing + (nếu cần) sharingIdentity dẫn xuất
    ├── call_screen.dart                 # SỬA — bố cục "presentation" (ưu tiên ô lớn = track share)
    ├── call_interaction_constants.dart  # SỬA — hằng số thumbnail size, ngưỡng share
    └── widgets/
        ├── call_controls.dart           # SỬA — nút Chia sẻ màn hình (guard Web/desktop) + trạng thái
        └── screen_source_picker.dart    # MỚI (desktop) — sheet chọn màn hình/cửa sổ kèm thumbnail

chat_frontend/macos/
└── Runner/
    ├── DebugProfile.entitlements        # SỬA — quyền cần cho screen capture (nếu thiếu)
    └── Release.entitlements             # SỬA — như trên

chat_frontend/test/
├── services/
│   ├── call_screen_share_test.dart      # MỚI — phát hiện remote screenShareVideo track → ô lớn
│   └── call_data_channel_test.dart      # SỬA — round-trip type screen_share_takeover
└── features/call/
    ├── screen_share_controls_test.dart  # MỚI — guard nền tảng: ẩn nút iOS/Android, hiện Web/desktop
    ├── screen_source_picker_test.dart   # MỚI — render danh sách nguồn + chọn → callback sourceId
    └── presentation_layout_test.dart    # MỚI — có share → auto presentation; override về grid cục bộ
```

**Structure Decision**: Giữ đúng phân tầng Flutter của repo (Nguyên tắc II). Capture/publish nằm trong `call_media_service.dart` (đã là wrapper LiveKit duy nhất). Helper `screen_source_picker_service.dart` tách riêng vì chỉ chạy desktop và "dễ xoá" nếu bỏ US2. Bố cục presentation mở rộng `_SpeakerLayout` sẵn có trong `call_screen.dart`. Tín hiệu thay-thế tái dùng `call_data_channel.dart` (021) thay vì dựng kênh mới. Không tạo `utils.dart` chung.

## Complexity Tracking

Không có vi phạm Constitution Check → bảng để trống.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |
