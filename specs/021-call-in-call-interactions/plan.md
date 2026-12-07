# Implementation Plan: Nâng cấp tương tác trong cuộc gọi

**Branch**: `021-call-in-call-interactions` | **Date**: 2026-07-21 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/021-call-in-call-interactions/spec.md`

## Summary

Bổ sung lớp tương tác nhẹ trong cuộc gọi LiveKit hiện có (1-1 và nhóm ≤8), gồm 3 phần dựng trên một hạ tầng chung:

1. **Kênh sự kiện tức thời trong phòng gọi** (nền tảng) — một service mới bọc `room.localParticipant.publishData()` + lắng nghe `DataReceivedEvent`, encode/decode một envelope có đánh số phiên bản, phát ra `Stream` sự kiện cho UI. Không chạm backend, không DB.
2. **Reactions + Giơ tay** — nút thả emoji (bay ~2s trên ô người gửi) và nút giơ tay (badge ✋ trên ô + panel danh sách theo thứ tự thời gian), tất cả đi qua kênh ở (1).
3. **Gallery view động + Active speaker** — nghe `ActiveSpeakersChangedEvent` để làm nổi bật mọi người đang nói; refactor `_VideoLayout` thành 2 chế độ **lưới** (mặc định) / **người nói**, kèm phân trang khi số ô vượt ngưỡng (chuẩn bị nền tảng, giữ giới hạn 8).

Kèm dọn nợ: gỡ các dòng log chẩn đoán `[CALLPUSH]` trong `call_push_service.dart`.

**Đây là thay đổi CHỈ FRONTEND.** Không thêm entity DB, không thêm endpoint backend, không sửa cấu hình LiveKit/Centrifugo.

## Technical Context

**Language/Version**: Dart 3.x / Flutter 3.x

**Primary Dependencies**:
- `livekit_client: ^2.8.0` — dùng `LocalParticipant.publishData(bytes, reliable:)`, `DataReceivedEvent`, `ActiveSpeakersChangedEvent` (đã có trong SDK, chưa dùng trong repo).
- `flutter_riverpod` — `StateNotifier` + `StateNotifierProvider` (pattern hiện hành của repo; **không** dùng codegen `@riverpod`/`AsyncNotifier`, **không** freezed).
- `emoji_picker_flutter: ^4.4.0` — đã có sẵn (dùng ở composer chat); cân nhắc tái dùng hoặc dựng palette rút gọn 6–8 emoji.

**Storage**: N/A — dữ liệu ephemeral, chỉ tồn tại trong phiên gọi, không ghi DB, không gọi backend.

**Testing**: `flutter test` + `mocktail`. Unit test cho encode/decode envelope; widget test cho toggle giơ tay, nhận reaction, chuyển view mode.

**Target Platform**: các target hiện có của tính năng gọi — Flutter Android/iOS + Web (Chrome). Không thêm target mới.

**Project Type**: mobile-app (Flutter), thay đổi khu trú trong `chat_frontend/lib`.

**Performance Goals**:
- Reaction/giơ tay hiển thị trên máy khác ≤ 1s (SC-001/002); active speaker ≤ 1s (SC-003).
- Chuyển chế độ lưới↔người nói và lật trang phản hồi tức thời, không màn hình trống (SC-004).
- Emoji bay không tụt khung hình rõ rệt kể cả khi spam; giới hạn số emoji hiển thị đồng thời (SC-007).

**Constraints**:
- KHÔNG chạm backend/DB (Nguyên tắc "ephemeral vs bền" của plan gốc + A1 trong spec).
- Giữ `maxParticipants = 8`; phân trang chỉ chuẩn bị nền tảng (FR-018).
- Selective subscription chỉ để **sẵn chỗ cắm, chưa kích hoạt** (A7).

**Scale/Scope**: ≤ 8 người/cuộc gọi; ~1 service mới + 3–4 widget mới + sửa 5 file hiện có.

## Constitution Check

*GATE: Phải qua trước Phase 0. Re-check sau Phase 1.*

| Nguyên tắc | Đánh giá | Kết luận |
|---|---|---|
| **I. Code dễ đọc** | Hằng số có tên cho thời lượng reaction (~2s), page size, palette emoji, versionEnvelope; tên hàm nói ý đồ (`publishReaction`, `toggleRaisedHand`, `activeSpeakers`). | PASS |
| **II. Separation of concerns** | `call_data_channel.dart` đặt trong `services/` (IO wrapper cho LiveKit, không import widget). State ở `call_controller.dart`/`call_state.dart`. UI ở `features/call/`. Hướng phụ thuộc `features → services → core` giữ đúng một chiều. | PASS |
| **III. Dễ mở rộng** | Envelope versioned + `type` mở rộng được (reaction/hand/poll_* về sau) mà không sửa contract cũ (Open/Closed). Hằng số cấu hình (page size, palette) không hard-code rải rác. | PASS |
| **IV. Không over-engineer** | Không thêm abstraction thừa: chỉ 1 service kênh data, không tạo interface "provider" giả định. Selective subscription chỉ để chỗ cắm, không dựng sẵn máy móc. | PASS |
| **V. Bảo mật** | Không secret mới. Không log PII. Envelope chỉ chứa `userId`+emoji/hand-state — không nhạy cảm. Gỡ log `[CALLPUSH]` giảm rò rỉ chẩn đoán. | PASS |
| **VI. Test ở biên (NON-NEGOTIABLE)** | Feature không có endpoint HTTP/DB nên không có "boundary" theo nghĩa integration test backend. Biên ở đây là encode/decode envelope + hành vi UI → phủ bằng unit test (codec) + widget test (toggle/nhận sự kiện/đổi layout). | PASS (áp dụng đúng ngữ cảnh frontend) |
| **VII. Vietnamese-first** | Spec, plan, quickstart, comment "vì sao" bằng tiếng Việt; định danh code tiếng Anh. | PASS |

**Kết luận Gate**: PASS, không có vi phạm cần ghi Complexity Tracking.

## Project Structure

### Documentation (this feature)

```text
specs/021-call-in-call-interactions/
├── plan.md              # File này
├── research.md          # Phase 0 — quyết định kỹ thuật
├── data-model.md        # Phase 1 — thực thể ephemeral + state UI
├── quickstart.md        # Phase 1 — cách chạy & kiểm thử thủ công
├── contracts/
│   └── in-call-event-envelope.md   # Contract định dạng gói tin data channel
└── checklists/
    └── requirements.md  # (đã tạo ở /speckit-specify)
```

### Source Code (repository root)

Thay đổi khu trú trong `chat_frontend/lib`. Không đụng `chat-backend/`, `centrifugo/`, `livekit/`.

```text
chat_frontend/lib/
├── services/
│   ├── call_data_channel.dart          # MỚI — codec envelope + publish/stream sự kiện
│   ├── call_media_service.dart         # SỬA — thêm listener DataReceivedEvent +
│   │                                   #        ActiveSpeakersChangedEvent; publishData();
│   │                                   #        CallTileInfo thêm isSpeaking
│   └── call_push_service.dart          # SỬA — gỡ ~11 dòng log [CALLPUSH]
└── features/call/
    ├── call_controller.dart            # SỬA — raisedHands, reactions bay, viewMode, page
    ├── call_state.dart                 # SỬA — thêm field (copyWith thủ công, không freezed)
    ├── call_screen.dart                # SỬA — _VideoLayout → speaker/grid + phân trang
    └── widgets/
        ├── participant_tile.dart       # SỬA — viền speaking, badge ✋, overlay emoji bay
        ├── call_controls.dart          # SỬA — nút Reaction, nút Giơ tay, toggle chế độ xem
        ├── reaction_bar.dart           # MỚI — palette 6–8 emoji
        └── raised_hands_sheet.dart     # MỚI — panel danh sách người giơ tay

chat_frontend/test/
├── services/
│   └── call_data_channel_test.dart     # MỚI — unit test codec (round-trip, phiên bản lạ, thiếu field)
└── features/call/
    ├── raised_hands_test.dart          # MỚI — widget test toggle → badge + panel theo thứ tự
    ├── reaction_overlay_test.dart      # MỚI — nhận reaction → overlay hiện rồi tắt
    └── call_view_mode_test.dart        # MỚI — đổi lưới↔người nói, active speaker → ô lớn/viền
```

**Structure Decision**: Giữ đúng phân tầng Flutter của repo (Nguyên tắc II). `call_data_channel.dart` là **service** (IO wrapper cho LiveKit, không import widget), tách khỏi `call_media_service.dart` để "dễ xoá" độc lập nếu bỏ tính năng. State ephemeral nằm trong `CallState`/`CallController` sẵn có. Widget mới gói trong `features/call/widgets/`. Không tạo `utils.dart` chung.

## Complexity Tracking

Không có vi phạm Constitution Check → bảng để trống.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |
