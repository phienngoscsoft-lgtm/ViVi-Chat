# Quickstart: Làm mờ nền trong cuộc gọi (chỉ Web)

**Feature**: 024-call-web-background-blur | **Date**: 2026-07-21

Hướng dẫn chạy **spike** (cổng go/no-go) và **kiểm thử thủ công** khi đã "go". Feature chỉ frontend, chỉ Web.

## 0. Chuẩn bị

```bash
cd chat_frontend
flutter pub get
# Cần backend + centrifugo + livekit đang chạy để có cuộc gọi thật:
make up            # từ repo root (centrifugo/redis...)
make backend       # spring boot :8080
```

Cần **2 thiết bị/tab** để kiểm chứng người xem thấy nền đã làm mờ: 1 máy Web (người phát) + 1 máy bất kỳ (người xem).

## 1. Chạy spike (US1) — đo FPS/CPU, quyết go/no-go

> Mục tiêu: chứng minh gắn được processor làm mờ + đo hiệu năng. Xem giao thức đầy đủ ở [research.md](./research.md) §3.

1. Chạy bản web: `flutter run -d chrome` (người phát) trên một **máy tầm trung đại diện**.
2. Từ máy thứ hai, tham gia cùng cuộc gọi video.
3. Bật làm mờ (qua nút spike hoặc lệnh tạm) trên máy người phát.
4. **Xác nhận hiển thị**: máy người xem thấy nền của người phát bị làm mờ, tiền cảnh vẫn rõ.
5. **Đo FPS**: mở `chrome://webrtc-internals` (hoặc dùng `getStats()`), đọc `framesPerSecond` của outbound-rtp video — ghi **trước** và **sau** khi bật làm mờ.
6. **Đo CPU**: mở Task Manager của Chrome (Shift+Esc), ghi mức CPU tab ở trạng thái tắt vs bật.
7. Tắt làm mờ → xác nhận camera rõ trở lại, không rớt call/mất tiếng.
8. Điền bảng "Kết quả spike" ([research.md](./research.md) §6) và ra **quyết định**:
   - **GO** nếu FPS ≥ 24 khi bật + gắn/gỡ ổn định + không rớt call.
   - **NO-GO** nếu ngược lại → dừng feature, cập nhật roadmap, KHÔNG làm US2/US3.

## 2. Kiểm thử thủ công (US2 + US3) — chỉ khi spike "go"

### Bật/tắt làm mờ trên Web (US2)

1. Vào cuộc gọi video trên Chrome (người phát) + 1 máy xem.
2. Bấm nút **"Làm mờ nền"** → nền người phát bị làm mờ trên máy xem; nút hiện trạng thái **đang bật**.
3. Bấm lại → camera rõ hoàn toàn; nút về **đang tắt**.
4. **Bật khi camera tắt** (FR-012): tắt camera → bấm "Làm mờ nền" (lưu lựa chọn) → bật camera lại → nền đã làm mờ ngay.
5. **Ghi nhớ giữa cuộc gọi** (FR-013): bật làm mờ → rời call → vào cuộc gọi mới trên cùng máy → làm mờ **tự bật lại**.
6. **Bật/tắt lặp lại nhiều lần** (FR-009): không rớt call, không mất tiếng, không phình bộ nhớ.

### Guard nền tảng (US3)

7. Mở cùng cuộc gọi trên **điện thoại** (Android/iOS) và **desktop** → **không** thấy nút "Làm mờ nền".
8. Người phát Web bật làm mờ → điện thoại vẫn **xem được** nền đã làm mờ bình thường (FR-008).

## 3. Test tự động

```bash
cd chat_frontend
flutter test test/services/background_blur_service_test.dart \
             test/features/call/background_blur_controls_test.dart \
             test/features/call/background_blur_preference_test.dart
# hoặc chạy toàn bộ:
flutter test
dart format .
```

Test tự động phủ phần **suy luận được**: `isSupported()` theo nền tảng, guard hiện/ẩn nút, toggle đổi trạng thái, ghi nhớ preference, bật-khi-camera-tắt. Phần media/hiệu năng thực tế phủ bằng spike + kiểm thử thủ công ở trên (bản chất go/no-go).

## 4. Definition of Done (đối chiếu constitution)

- [ ] Spike có kết luận go/no-go bằng văn bản kèm số liệu (SC-001).
- [ ] (Nếu go) `flutter test` xanh; `dart format .` sạch.
- [ ] Kiểm thử thủ công US2/US3 đạt trên Web + 1 thiết bị xem mobile.
- [ ] Nút "Làm mờ nền" hiện 100% phiên Web, 0% mobile/desktop (SC-005).
- [ ] Cập nhật tài liệu chạm tới: [roadmap.md](../../docs-app-chat/roadmap.md), [call-upgrade-plan.md](../../docs-app-chat/call-upgrade-plan.md) (trạng thái GĐ5).
- [ ] Không secret/log nhạy cảm; xác nhận xử lý làm mờ chạy on-device (không upload khung hình).
