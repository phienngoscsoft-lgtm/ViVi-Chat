# Data Model: Ảnh đại diện trên thông báo tin nhắn

Ngày: 2026-08-05 | Feature: [spec.md](spec.md)

Feature này KHÔNG thêm bảng/entity DB mới (xem Assumptions trong spec — tái dùng nguồn avatar hiện có). "Data model" ở đây là các cấu trúc dữ liệu truyền giữa các lớp/nền tảng.

## 1. FCM Data Payload (backend → mobile, đường push)

Field mới thêm vào `Map<String, String> data` mà `PushNotificationService.send()` gửi đi (không đổi field hiện có):

| Field | Kiểu | Bắt buộc | Mô tả |
|---|---|---|---|
| `avatarUrl` | String (URL) | Không (null nếu người gửi chưa có avatar) | URL public tới bản 64px (`AvatarDto.smallUrl`) của người gửi tin nhắn. Áp dụng cho cả push DM và push room — LUÔN là avatar người gửi cụ thể, không phải avatar nhóm (FR-003, FR-004). |

**Ràng buộc**:
- Chỉ set khi `type = "message"` (FR-009 — không áp dụng cho appointment/call/read-sync/room-joined).
- Không log giá trị `avatarUrl` cùng nội dung tin nhắn (giữ nguyên nguyên tắc SEC-06 hiện có trong `PushNotificationService`).

## 2. APNs Aps payload (backend → iOS, riêng cho push có avatar)

| Field | Kiểu | Điều kiện set |
|---|---|---|
| `mutable-content` | `1` (bool) | Set khi `data` có `avatarUrl` khác null — cho phép Notification Service Extension chạy trước khi hệ điều hành hiển thị alert. |

## 3. Notification Service Extension userInfo (APNs payload → iOS extension, native)

Extension đọc `avatarUrl` trực tiếp từ `request.content.userInfo["avatarUrl"]` (chính là field trong FCM data payload ở trên — APNs chuyển tiếp nguyên trạng `data` thành `userInfo`). Không cần transform thêm.

## 4. Tham số nội bộ `NotificationService.showLocalNotification()` (Dart, Android/macOS/Windows)

Mở rộng chữ ký hàm hiện có ([notification_service_io.dart:279](../../chat_frontend/lib/services/notification_service_io.dart)) với một tham số optional mới:

| Tham số | Kiểu | Mô tả |
|---|---|---|
| `avatarUrl` | `String?` | URL avatar người gửi. `null` → không gắn ảnh (giữ nguyên hành vi hiện tại, không phá tương thích ngược với các lời gọi cũ). |

**Nguồn giá trị theo nhánh gọi**:
- Android (app bị kill/nền, qua `_firebaseMessagingBackgroundHandler`): đọc từ `RemoteMessage.data['avatarUrl']`.
- macOS/Windows/Android (app đang chạy, qua `global_chat_listener.dart`): dùng `conv?.avatar` đã có sẵn trong state hội thoại (avatar của peer cho DM; cần đổi thành avatar người gửi cụ thể cho room — xem mục 5).

## 5. Điểm cần chú ý khi implement (room chat, app đang chạy)

`global_chat_listener.dart` hiện dùng `conv?.avatar` — với DM đây đúng là avatar người kia (đáp ứng FR-004). Với **room**, `conv?.avatar` là avatar NHÓM, không phải avatar người gửi — cần lấy avatar của `fromUserId` (người gửi tin nhắn cụ thể) thay vì avatar hội thoại, để nhất quán với đường Android-kill (nơi backend đã gửi đúng avatar người gửi qua `avatarUrl`). Nguồn avatar người gửi phía client: `senderProfilesProvider` (tra `userId → avatar`, đã có sẵn từ đợt tích hợp avatar toàn app trước đây).

## 6. Trạng thái tải ảnh (in-memory, không persist)

Không có state machine phức tạp — chỉ 2 kết quả cho mỗi lần tải:

```
tải avatarUrl (timeout ngắn, có cấu hình)
  ├─ thành công → file cục bộ → gắn vào NotificationDetails tương ứng nền tảng
  └─ lỗi/timeout → bỏ qua tham số ảnh → notification vẫn show() bình thường (FR-006)
```

`DefaultCacheManager` tự lo việc cache theo URL — không cần thêm bảng/Map cache thủ công ở tầng ứng dụng (ngoại trừ có thể tận dụng `_lastNotifiedMessageIdByChat` đã có để biết khi nào cần tải avatar mới do đổi người gửi trong hội thoại gộp — FR-005).
