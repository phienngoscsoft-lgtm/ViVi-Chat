# Research: Làm mờ nền trong cuộc gọi (chỉ Web)

**Feature**: 024-call-web-background-blur | **Date**: 2026-07-21

Tài liệu này chốt các quyết định kỹ thuật cho Phase 1 và **thiết kế spike (US1)** — cổng go/no-go của feature. Phần "Kết quả spike" ở cuối sẽ được điền sau khi chạy spike; nó quyết định có triển khai US2/US3 hay dừng.

---

## 1. Bài toán & rủi ro cần kiểm chứng

Làm mờ nền yêu cầu chèn một bước xử lý ảnh (phân tách người/nền + làm mờ nền) vào **giữa** nguồn camera và track được publish lên LiveKit. Trên nền tảng native, livekit/flutter_webrtc có processor chạy on-device; nhưng trên **Flutter web**, luồng video là `MediaStreamTrack` của trình duyệt và pipeline xử lý nằm ở tầng JS. Rủi ro chính:

- **R1 — Cầu nối JS↔Flutter web**: có lấy được `MediaStreamTrack` từ `LocalVideoTrack` của livekit trên web, gắn processor JS, rồi trả track đã xử lý lại cho livekit publish không?
- **R2 — Hiệu năng**: MediaPipe Selfie Segmentation + blur có giữ được **≥ 24 fps** trên máy tầm trung mà không đẩy CPU tới mức làm giật tiếng/video không?
- **R3 — Vòng đời**: bật/tắt, đổi camera, tắt/bật camera có gỡ/gắn processor sạch, không rò rỉ, không rớt call không?

Spike phải trả lời R1–R3 bằng **quan sát thực tế + số liệu**, không suy đoán.

## 2. Ứng viên kỹ thuật

### Quyết định: dùng `@livekit/track-processors` (MediaPipe) qua JS interop — *ưu tiên kiểm chứng ở spike*

- **Rationale**: đây là thư viện chính chủ LiveKit cho web, đã tích hợp sẵn MediaPipe Selfie Segmentation và cung cấp `BackgroundBlur()` processor gắn thẳng vào track của livekit-client JS. Giảm tối đa lượng code cầu nối và tránh tự viết pipeline segmentation. Khớp hướng đã ghi trong [call-upgrade-plan.md](../../docs-app-chat/call-upgrade-plan.md) GĐ5.
- **Cách tích hợp**: nạp thư viện JS trong `web/index.html`; qua `dart:js_interop` gọi tạo `BackgroundBlur` processor và áp vào `LocalVideoTrack` (livekit web SDK bên dưới Flutter dùng chung `MediaStreamTrack`). Đóng gói sau interface `BackgroundBlurProcessor` phía Dart.
- **Alternatives considered**:
  - **Tự viết pipeline canvas + `@mediapipe/selfie_segmentation`**: kiểm soát cao hơn nhưng nhiều code, tự lo vòng đời/hiệu năng. Chỉ chọn nếu thư viện livekit không gắn được vào track của Flutter-web wrapper.
  - **`Insertable Streams` (MediaStreamTrackProcessor/Generator) tự xử lý**: mạnh nhưng hỗ trợ trình duyệt hẹp và phức tạp; để dành nếu cần tối ưu.
  - **Xử lý phía native/mobile**: ngoài phạm vi (chỉ Web đợt này).

### Quyết định: cường độ làm mờ = một mức cố định

- **Rationale**: FR/clarification chốt không cần thanh trượt độ mờ. Một hằng số `blurRadius` có tên trong `call_interaction_constants.dart`. Giảm bề mặt UI và test.

### Quyết định: ghi nhớ preference bằng cơ chế lưu cục bộ sẵn có

- **Rationale**: FR-013 yêu cầu nhớ lựa chọn giữa các cuộc gọi trên cùng máy. Dùng cơ chế storage nhẹ đang có trong repo (`flutter_secure_storage` qua `services/`), lưu **một** boolean. Không thêm dependency mới. Đóng gói trong `blur_preference_store.dart` để tách khỏi service media.
- **Alternatives**: thêm `shared_preferences` — bị loại vì tránh dependency mới cho một boolean.

### Quyết định: không giám sát/tự-tắt runtime khi máy yếu

- **Rationale**: clarification chốt "giữ nguyên, người dùng tự tắt". Bỏ toàn bộ cơ chế theo dõi fps/CPU lúc chạy → đơn giản hơn, ít bất ngờ. (Việc đo fps/CPU chỉ diễn ra **trong spike**, thủ công, không phải tính năng runtime.)

## 3. Thiết kế spike (US1) — cổng go/no-go

**Mục tiêu**: chứng minh R1–R3 khả thi và **đo** hiệu năng, để ra quyết định.

**Phạm vi tối thiểu của spike** (không cần UI hoàn chỉnh):
1. Nạp `@livekit/track-processors` vào bản web.
2. Trong một cuộc gọi thử, gắn `BackgroundBlur` processor vào camera track của người phát; xác nhận **người ở máy thứ hai thấy nền bị làm mờ**.
3. Gỡ processor (tắt làm mờ) → camera rõ trở lại.

**Giao thức đo** (thực hiện trên ≥1 máy tầm trung đại diện):
- **FPS**: đọc FPS của luồng video phát đi — qua `getStats()` của WebRTC (framesPerSecond của outbound-rtp video) hoặc `chrome://webrtc-internals`. Đo **trước** và **sau** khi bật làm mờ.
- **CPU**: quan sát mức CPU tiến trình tab (Task Manager của trình duyệt) ở trạng thái tắt vs bật làm mờ.
- Ghi lại: cấu hình máy, FPS trước/sau, CPU trước/sau, cảm nhận độ mượt/độ trễ tiếng.

**Tiêu chí go/no-go**:
- **GO** nếu: gắn/gỡ processor hoạt động ổn định (R1, R3) **và** FPS luồng phát **≥ 24 fps** khi bật làm mờ trên máy tầm trung, CPU không tới mức gây giật tiếng/rớt call (R2).
- **NO-GO** nếu: không gắn được processor vào track của Flutter-web wrapper, **hoặc** FPS tụt < 24, **hoặc** bật làm mờ gây rớt call/mất tiếng không khắc phục được.

**Đầu ra spike**: điền mục "6. Kết quả spike" bên dưới + cập nhật quyết định trong plan; nếu GO, chốt thư viện + `blurRadius` + vị trí gắn processor để US2/US3 dùng.

## 4. Điểm tích hợp trong code hiện có

- [call_media_service.dart](../../chat_frontend/lib/services/call_media_service.dart): nơi bật camera (`setCameraEnabled`, `connect(enableCamera:)`, `restartLocalVideo`) — chèn gắn/gỡ processor tại đây, sau interface `BackgroundBlurProcessor`. `localVideoTrack()`/`_localVideoTrack()` là nơi lấy track camera.
- [call_controls.dart](../../chat_frontend/lib/features/call/widgets/call_controls.dart): đã có sẵn `kIsWeb`/`defaultTargetPlatform` để guard nút theo nền tảng → thêm nút "Làm mờ nền" chỉ hiện khi `kIsWeb`.
- Vòng đời camera: repo đã có `restartLocalVideo()` (republish video khi resume) — cần đảm bảo processor được **gắn lại** sau restart nếu preference đang bật.

## 5. Ràng buộc & lưu ý bảo mật

- Xử lý làm mờ chạy **on-device trong trình duyệt** (MediaPipe WASM/GPU). Spike phải xác nhận **không có khung hình nào bị gửi ra dịch vụ ngoài** (Nguyên tắc V).
- Thư viện JS + model MediaPipe nạp cục bộ/qua asset của bản web; ghi rõ nguồn tải trong `web/index.html`. Không log nội dung video.
- Không secret mới, không PII trong log.

## 6. Kết quả spike *(điền sau khi chạy — quyết định go/no-go)*

> **TRẠNG THÁI: CHƯA CHẠY.** Mục này được điền ở giai đoạn implement (task spike US1) trước khi làm US2/US3.

| Hạng mục | Kết quả |
|---|---|
| Máy đo (CPU/GPU/RAM) | _(điền)_ |
| Gắn/gỡ processor (R1, R3) | _(OK / không)_ |
| FPS trước / sau khi bật | _(vd 30 → __)_ |
| CPU trước / sau | _(vd __% → __%)_ |
| Độ mượt & độ trễ tiếng | _(cảm nhận)_ |
| **Quyết định** | **GO / NO-GO** — _(lý do + số liệu)_ |

- Nếu **GO**: thư viện chốt = _(…)_, `blurRadius` = _(…)_, vị trí gắn processor = _(…)_ → tiếp tục US2/US3.
- Nếu **NO-GO**: ghi lý do, cập nhật [roadmap.md](../../docs-app-chat/roadmap.md) + call-upgrade-plan (GĐ5 dừng), đóng feature ở đây.
