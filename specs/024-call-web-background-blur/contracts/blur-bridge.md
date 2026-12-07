# Contract: Cầu nối làm mờ nền (JS↔Flutter web)

**Feature**: 024-call-web-background-blur | **Date**: 2026-07-21

Feature không có contract HTTP/backend. "Contract" duy nhất là **bề mặt interface phía Dart** che giấu cầu nối JS làm mờ nền, để `call_media_service.dart` phụ thuộc vào một interface hẹp thay vì biết chi tiết MediaPipe/JS (Nguyên tắc II, III). Đây là hợp đồng nội bộ giữa tầng service media và tầng xử lý web.

## 1. Interface Dart: `BackgroundBlurProcessor`

```dart
/// Bọc thư viện làm mờ nền chạy trong trình duyệt. Chỉ có tác dụng thật trên Web;
/// các nền tảng khác dùng bản stub trả về không-hỗ-trợ.
abstract interface class BackgroundBlurProcessor {
  /// Nền tảng + trình duyệt hiện tại có chạy được làm mờ nền không.
  /// Dùng để hiện/ẩn (hoặc vô hiệu) nút "Làm mờ nền". Non-web luôn false.
  bool isSupported();

  /// Gắn xử lý làm mờ vào track camera đang publish. Idempotent: gọi khi đã
  /// gắn thì không tạo processor thứ hai. Ném/không-op tường minh nếu không hỗ trợ.
  Future<void> attach(lk.LocalVideoTrack cameraTrack);

  /// Gỡ xử lý làm mờ, trả camera về luồng gốc. An toàn khi chưa gắn (no-op).
  Future<void> detach();
}
```

**Ràng buộc hành vi (được test hoặc kiểm thử thủ công phủ)**:
- `isSupported()` == `false` trên iOS/Android/desktop và trên trình duyệt thiếu khả năng cần thiết → nút không hiển thị (FR-006, FR-010).
- `attach()` idempotent: gọi hai lần liên tiếp không tạo hai processor (invariant data-model §1).
- `detach()` an toàn khi chưa từng `attach()` (no-op), phục vụ dọn dẹp khi rời call / đổi track.
- Không thao tác nào được ném lỗi làm **rớt cuộc gọi**; thất bại gắn processor phải suy biến về "không làm mờ" + trạng thái nút phản ánh đúng (FR-009).

## 2. Bề mặt JS (chỉ web) — ẩn sau interface trên

- Nạp thư viện làm mờ (ứng viên: `@livekit/track-processors`) trong `web/index.html`.
- Qua `dart:js_interop`: tạo processor làm mờ với `blurRadius` cố định (hằng số trong `call_interaction_constants.dart`) và áp vào `MediaStreamTrack` của camera mà livekit-web đang dùng.
- **Chi tiết API JS cụ thể (tên hàm, cách lấy MediaStreamTrack từ `LocalVideoTrack` trên Flutter-web) được chốt trong spike (US1)** và ghi lại ở [research.md](../research.md) §6. Contract Dart ở trên **không đổi** dù chi tiết JS thay đổi.

## 3. Không thuộc contract này

- Không có tín hiệu gửi qua LiveKit data channel hay Centrifugo (người xem thấy luồng đã xử lý trực tiếp).
- Không có định dạng gói tin liên-máy nào cần versioning.
- Không có thay đổi contract token LiveKit / backend.
