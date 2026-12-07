# Data Model: Làm mờ nền trong cuộc gọi (chỉ Web)

**Feature**: 024-call-web-background-blur | **Date**: 2026-07-21

Feature này **không có thực thể dữ liệu bền ở backend** (không entity JPA, không migration, không DTO REST). Toàn bộ trạng thái là **cục bộ phía client**: một cờ UI ephemeral trong phiên gọi và một preference boolean lưu trên máy. Dưới đây là mô hình trạng thái phía frontend.

## 1. Trạng thái phiên gọi (ephemeral, trong `CallState`)

| Trường | Kiểu | Ý nghĩa | Nguồn |
|---|---|---|---|
| `backgroundBlurEnabled` | `bool` | Người dùng đang bật làm mờ nền cho camera của mình hay không. | Toggle của người dùng; khởi tạo từ preference đã lưu khi vào call. |
| `backgroundBlurSupported` | `bool` (dẫn xuất) | Nền tảng + trình duyệt có hỗ trợ làm mờ không (dùng để hiện/ẩn hoặc vô hiệu nút). | `BackgroundBlurProcessor.isSupported()` — chỉ true trên Web đủ điều kiện. |

**Quy tắc chuyển trạng thái**:
- Vào call (Web) → đọc preference → nếu `true` và camera bật → gắn processor, `backgroundBlurEnabled = true`.
- Bấm nút toggle → đảo `backgroundBlurEnabled`; gắn/gỡ processor tương ứng; ghi preference.
- Bật làm mờ khi **camera đang tắt** → `backgroundBlurEnabled = true` nhưng chưa gắn processor; khi camera bật lại → gắn processor (FR-012).
- Tắt camera khi đang làm mờ → giữ `backgroundBlurEnabled` theo lựa chọn; gỡ processor cùng track camera; gắn lại khi bật camera.
- Nền tảng không hỗ trợ (`backgroundBlurSupported == false`) → không hiện nút; `backgroundBlurEnabled` không dùng đến.

**Bất biến (invariants)**:
- Processor chỉ được gắn khi `backgroundBlurEnabled == true` **và** camera đang bật.
- Không bao giờ tồn tại hai processor trên cùng một camera track (gắn phải idempotent/gỡ trước khi gắn lại).

## 2. Preference cục bộ (bền trên máy)

| Khoá | Kiểu | Ý nghĩa |
|---|---|---|
| `call.backgroundBlur.enabled` | `bool` (lưu dạng chuỗi qua storage sẵn có) | Lựa chọn làm mờ gần nhất của người dùng; đọc khi vào call để tự áp dụng lại (FR-013). |

- Lưu/đọc qua `blur_preference_store.dart` (bọc `flutter_secure_storage` sẵn có).
- Chỉ ghi khi người dùng chủ động toggle (không ghi trạng thái tạm khi camera tắt/bật).
- Không phải PII, không nhạy cảm.

## 3. Không có ở feature này

- **Không** entity backend, **không** bảng DB, **không** Flyway migration.
- **Không** endpoint REST, **không** DTO.
- **Không** sự kiện realtime/Centrifugo/data-channel — người xem thấy luồng đã làm mờ trực tiếp qua media, không cần tín hiệu.
- **Không** trạng thái chia sẻ giữa các máy (mỗi client tự quản làm mờ của chính mình).
