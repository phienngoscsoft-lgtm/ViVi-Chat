# Implementation Plan: Làm mờ nền trong cuộc gọi (chỉ Web)

**Branch**: `024-call-web-background-blur` | **Date**: 2026-07-21 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/024-call-web-background-blur/spec.md`

## Summary

Bổ sung **làm mờ nền (background blur)** cho luồng camera của người dùng **trên Web** trong tính năng gọi LiveKit hiện có. Xử lý diễn ra **phía người phát**, trước khi track được publish, nên mọi người xem (mọi nền tảng) đều thấy phiên bản đã làm mờ mà không cần thiết bị họ hỗ trợ gì.

Feature này **spike-first, go/no-go**. Rủi ro lớn nhất không phải UI mà là **hiệu năng + cầu nối JS↔Flutter web** để gắn một track processor (làm mờ nền bằng MediaPipe) vào `MediaStreamTrack` của camera. Vì vậy triển khai chia làm hai nhịp:

1. **Spike khả thi (US1, P1 — CỔNG)** — dựng một mạch nhỏ nhất gắn processor làm mờ vào camera trên Flutter web, publish luồng đã làm mờ, và **đo FPS + CPU** trước/sau khi bật trên máy tầm trung. Kết quả là **quyết định go/no-go bằng văn bản** kèm số liệu (ngưỡng "go": ≥ 24 fps). Nếu "no-go" → dừng feature, không làm US2/US3.
2. **Sản phẩm (US2 + US3, chỉ khi "go")** — nút "Làm mờ nền" trong thanh điều khiển (guard **chỉ Web**), toggle bật/tắt, ghi nhớ lựa chọn cục bộ giữa các cuộc gọi, xử lý bật-khi-camera-tắt (áp dụng khi bật lại).

**Đây là thay đổi HOÀN TOÀN FRONTEND + chỉ Web.** Không thêm entity DB, không endpoint backend, không sửa cấu hình LiveKit server, không đụng mobile/desktop, **không nâng `maxParticipants` (giữ 8)**. Trạng thái làm mờ là cờ cục bộ + một khoá lưu preference phía client; không có tín hiệu realtime nào cần trao đổi giữa các máy (người xem tự thấy qua luồng đã xử lý).

## Technical Context

**Language/Version**: Dart 3.x / Flutter 3.x (chỉ target Web cho phần điều khiển; các target khác chỉ "xem", không đổi).

**Primary Dependencies**:
- `livekit_client: ^2.8.0` (đang khoá 2.8.1) — dùng cơ chế **track processor** cho `LocalVideoTrack` (đính processor vào camera trước khi publish; SDK cho phép set processor lúc bật camera hoặc qua `setProcessor`). **Chưa dùng trong repo.**
- **Thư viện làm mờ nền** — ứng viên chính: [`@livekit/track-processors`](https://www.npmjs.com/package/@livekit/track-processors) (dựa trên MediaPipe Selfie Segmentation) chạy trong JS, gắn vào `MediaStreamTrack` của luồng web. Việc **chọn/loại thư viện này là mục tiêu của spike** (US1) — có thể thay bằng xử lý canvas tự viết nếu bridge quá nặng. Quyết định cuối ghi trong `research.md` sau spike.
- Cầu nối **JS↔Flutter web**: `dart:js_interop` (chuẩn Dart 3) để nạp và điều khiển thư viện JS, lấy `MediaStreamTrack` từ `LocalVideoTrack` của livekit trên web. Đây là điểm rủi ro chính spike phải kiểm chứng.
- `flutter_riverpod` — `StateNotifier`/`Provider` theo pattern repo (không codegen, không freezed).
- `flutter_secure_storage` (đã có, qua `services/`) **hoặc** một khoá `shared_preferences`-tương-đương sẵn có — để ghi nhớ preference bật/tắt làm mờ cục bộ (FR-013). Chọn cơ chế lưu nhẹ nhất đang dùng trong repo, không thêm dependency mới nếu tránh được.

**Storage**: N/A ở backend. Client lưu **một** giá trị boolean "ưu tiên làm mờ" cục bộ trên máy (preference). Không ghi DB, không gọi backend, không migration.

**Testing**: `flutter test` + `mocktail`. Vì phần lõi (track processor JS) chỉ chạy trong trình duyệt thật nên **không unit-test được luồng media**; test tự động phủ phần **suy luận được**: guard hiện/ẩn nút theo nền tảng, logic toggle + trạng thái nút, ghi nhớ/đọc preference, hành vi bật-khi-camera-tắt. Phần hiệu năng/hiển thị thực tế phủ bằng **spike + kiểm thử thủ công** (quickstart) — đây là bản chất go/no-go của feature.

**Target Platform**:
- **Điều khiển làm mờ**: **chỉ Web** (nút ẩn trên Android/iOS/desktop — FR-006).
- **Xem luồng đã làm mờ**: mọi target hiện có (không cần thay đổi gì phía người xem — FR-008).
- Guard nền tảng tái dùng pattern `kIsWeb` sẵn có trong [call_controls.dart](../../chat_frontend/lib/features/call/widgets/call_controls.dart) (đã import `kIsWeb`, `defaultTargetPlatform`).

**Project Type**: mobile-app (Flutter), thay đổi khu trú trong `chat_frontend/lib`; phần JS interop chỉ biên dịch/chạy trên web.

**Performance Goals** (là tiêu chí go/no-go, không phải mục tiêu tối ưu):
- Luồng camera đã làm mờ giữ **≥ 24 fps** trên máy tầm trung (SC-002, ngưỡng "go").
- Bật/tắt làm mờ phản ánh trên luồng ≤ ~2s (SC-003).
- Không rớt cuộc gọi/mất tiếng khi bật/tắt lặp lại (SC-004).

**Constraints**:
- KHÔNG chạm backend/DB/Centrifugo/LiveKit-server-config. Toàn bộ ephemeral + cục bộ.
- **Chỉ làm mờ**, không virtual background (FR-005).
- **Chỉ Web** đợt này (FR-006); không tối ưu mobile/desktop.
- Không tự-tắt runtime khi máy yếu — người dùng tự tắt (FR-014, clarification).
- Giữ `maxParticipants = 8` (FR-011).

**Scale/Scope**: ≤ 8 người/cuộc gọi. Phạm vi code: ~1 service mới (bridge làm mờ web) + sửa `call_media_service.dart` + `call_controller.dart`/`call_state.dart` + nút trong `call_controls.dart` + 1 khoá preference. **Spike (US1) là hạng mục đầu tiên và là cổng**; US2/US3 chỉ mở khi spike "go".

## Constitution Check

*GATE: Phải qua trước Phase 0. Re-check sau Phase 1.*

| Nguyên tắc | Đánh giá | Kết luận |
|---|---|---|
| **I. Code dễ đọc** | Hằng số có tên cho ngưỡng fps/độ mờ/khoá preference; tên hàm nói ý đồ (`enableBackgroundBlur`, `disableBackgroundBlur`, `isBackgroundBlurSupported`, `blurPreference`). Không magic string. | PASS |
| **II. Separation of concerns** | Bridge làm mờ (JS interop) là một service riêng trong `services/` (không import widget); `call_media_service.dart` gọi nó để gắn processor vào camera. State cục bộ ở `CallController`/`CallState`. UI ở `features/call/`. Phụ thuộc `features → services → core` một chiều. | PASS |
| **III. Dễ mở rộng** | Bridge đóng gói sau một interface hẹp (`BackgroundBlurProcessor`) → dễ thay thư viện JS bằng impl canvas nếu spike đổi hướng, không phá call_media_service. "Dễ xoá": nếu spike no-go, xoá gọn service + nút mà không gãy phần call còn lại. | PASS |
| **IV. Không over-engineer** | Không backend/DB cho thứ ephemeral. Không thanh trượt độ mờ (mức cố định). Không giám sát/tự-tắt runtime (clarification). Chỉ một boolean preference. Không dựng abstraction đa-processor khi mới có một nhu cầu. | PASS |
| **V. Bảo mật** | Không secret mới. Không log nội dung video/PII. Thư viện JS nạp cục bộ (không gửi khung hình ra ngoài) — spike phải xác nhận xử lý on-device, không upload. | PASS |
| **VI. Test ở biên (NON-NEGOTIABLE)** | Feature không có endpoint HTTP/DB. Biên kiểm thử được = guard nền tảng, toggle/preference, bật-khi-camera-tắt → phủ unit/widget test. Phần media/hiệu năng phủ bằng spike + kiểm thử thủ công (DoD #4, bản chất go/no-go). | PASS (đúng ngữ cảnh frontend web) |
| **VII. Vietnamese-first** | Spec, plan, research, quickstart, comment "vì sao" tiếng Việt; định danh code tiếng Anh. | PASS |

**Kết luận Gate**: PASS, không có vi phạm cần ghi Complexity Tracking.

> **Lưu ý go/no-go**: Đây là feature có thể **dừng sau spike**. Nếu US1 kết luận "no-go", plan này khép lại ở Phase 0 (research.md ghi số liệu + quyết định), không sinh code US2/US3. Điều đó **không** vi phạm hiến pháp — đúng nguyên tắc IV ("chọn cách dễ xoá") và tránh đổ công vào hướng bất khả thi.

## Project Structure

### Documentation (this feature)

```text
specs/024-call-web-background-blur/
├── plan.md              # File này
├── research.md          # Phase 0 — thiết kế spike + ứng viên thư viện + giao thức đo + tiêu chí go/no-go
├── data-model.md        # Phase 1 — state UI ephemeral + khoá preference cục bộ (không có entity DB)
├── quickstart.md        # Phase 1 — cách chạy spike, kịch bản đo FPS/CPU, kiểm thử thủ công đa nền tảng
├── contracts/
│   └── blur-bridge.md   # Phase 1 — contract cầu nối JS↔Flutter (bề mặt interface BackgroundBlurProcessor)
└── checklists/
    └── requirements.md  # (đã tạo ở /speckit-specify)
```

### Source Code (repository root)

Thay đổi khu trú trong `chat_frontend/lib`. Không đụng `chat-backend/`, `centrifugo/`, `livekit/`. Không đụng runner mobile/desktop.

```text
chat_frontend/
├── web/
│   └── index.html                          # (KHẢ NĂNG SỬA) — nạp thư viện JS làm mờ nếu chọn hướng
│                                           #   @livekit/track-processors (script/module). Xác định ở spike.
└── lib/
    ├── services/
    │   ├── background_blur_service.dart     # MỚI (chỉ web) — bridge JS interop: nạp thư viện,
    │   │                                    #   tạo/gắn/gỡ processor làm mờ cho MediaStreamTrack;
    │   │                                    #   isSupported(); ẩn sau interface BackgroundBlurProcessor.
    │   │                                    #   Có bản stub cho non-web (isSupported=false).
    │   ├── call_media_service.dart          # SỬA — enableBackgroundBlur()/disableBackgroundBlur()
    │   │                                    #   gắn/gỡ processor vào camera track; áp dụng lại khi
    │   │                                    #   camera bật lại; getter trạng thái đang-làm-mờ.
    │   └── blur_preference_store.dart        # MỚI — đọc/ghi 1 boolean preference cục bộ (FR-013)
    └── features/call/
        ├── call_controller.dart             # SỬA — toggleBackgroundBlur(); nạp preference khi vào call;
        │                                    #   xử lý bật-khi-camera-tắt (lưu ý áp dụng khi bật lại)
        ├── call_state.dart                  # SỬA — thêm cờ backgroundBlurEnabled (+ blurSupported dẫn xuất)
        ├── call_interaction_constants.dart  # SỬA — hằng số ngưỡng fps go, cường độ mờ, khoá preference
        └── widgets/
            └── call_controls.dart           # SỬA — nút "Làm mờ nền" (guard chỉ Web) + trạng thái bật/tắt

chat_frontend/test/
├── services/
│   └── background_blur_service_test.dart    # MỚI — isSupported theo nền tảng; stub non-web trả false
└── features/call/
    ├── background_blur_controls_test.dart    # MỚI — guard: hiện nút trên Web, ẩn mobile/desktop; toggle đổi trạng thái
    └── background_blur_preference_test.dart  # MỚI — ghi nhớ preference; bật khi camera tắt → áp dụng khi bật lại
```

**Structure Decision**: Giữ đúng phân tầng Flutter của repo (Nguyên tắc II). Toàn bộ tương tác JS làm mờ đóng gói trong **một** service web (`background_blur_service.dart`) sau interface hẹp `BackgroundBlurProcessor` — `call_media_service.dart` chỉ gọi interface, không biết chi tiết MediaPipe/JS. Điều này giữ cho phần "rủi ro cao, web-only" **cô lập và dễ xoá** nếu spike no-go (Nguyên tắc IV/V). Preference tách thành `blur_preference_store.dart` để không nhét state bền vào service media. Không tạo `utils.dart` chung.

## Complexity Tracking

Không có vi phạm Constitution Check → bảng để trống.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |
