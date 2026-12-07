# Quickstart: Kiểm thử ảnh đại diện trên thông báo tin nhắn

Feature: [spec.md](spec.md) | Không có REST endpoint mới nên không có `contracts/` OpenAPI — xem `data-model.md` cho hợp đồng payload push nội bộ (backend ⇄ 4 client).

## Chuẩn bị

1. `make backend` (hoặc `./mvnw spring-boot:run` trong `chat-backend/`) với Firebase project thật (không phải Mock Mode) nếu muốn kiểm push thật trên mobile.
2. Đảm bảo ít nhất 2 tài khoản test đã có avatar khác nhau (`POST /api/me/avatar`), và 1 tài khoản chưa có avatar (để kiểm fallback FR-007).
3. `make frontend` hoặc build riêng từng nền tảng theo `docs-app-chat/setup.md`.

## Kịch bản kiểm — Android (P1)

1. Đăng nhập tài khoản A trên máy Android thật, đóng hẳn ứng dụng (swipe khỏi recent apps).
2. Từ tài khoản B (thiết bị khác/web), gửi tin nhắn DM cho A.
3. **Kỳ vọng**: thông báo hiện trên A có `largeIcon` = avatar của B, tiêu đề = tên B, đúng nội dung tin nhắn, không trễ hơn hành vi hiện tại quá 3s (SC-003).
4. Lặp lại trong hội thoại nhóm với người gửi C — **kỳ vọng**: tiêu đề = tên nhóm, avatar = avatar của C (không phải avatar nhóm) — FR-003.
5. Gửi liên tiếp 2 tin từ 2 người khác nhau (C rồi D) trong cùng nhóm khi A vẫn đóng app — **kỳ vọng**: thông báo cuối cùng hiện avatar của D (người gửi mới nhất) — FR-005.
6. Gửi tin từ tài khoản chưa có avatar — **kỳ vọng**: thông báo hiện ảnh mặc định chung (không phải icon "chữ cái đầu"), không lỗi/crash — FR-007 theo quyết định Clarification.

## Kịch bản kiểm — iOS (P1)

Yêu cầu: build với Notification Service Extension đã thêm (target Xcode mới), Apple Developer account để test push thật trên thiết bị (theo ghi chú trong bộ nhớ dự án về giới hạn Apple ID miễn phí).

1. Lặp lại các bước như Android ở trên (đóng app hẳn, gửi DM/room).
2. **Kỳ vọng riêng iOS**: alert thông báo có ảnh đính kèm hiển thị bên cạnh nội dung (thumbnail trong Notification Center).
3. Giả lập avatarUrl lỗi (đổi tạm URL avatar test thành 404) — **kỳ vọng**: thông báo vẫn hiện đúng tiêu đề/nội dung, không có ảnh, không mất thông báo — extension phải gọi `contentHandler` trong mọi trường hợp kể cả lỗi tải ảnh (FR-006).

## Kịch bản kiểm — macOS / Windows (P2)

1. Mở ứng dụng trên máy, thu nhỏ cửa sổ / ẩn xuống khay hệ thống (KHÔNG quit hẳn — xem giới hạn đã biết trong Assumptions).
2. Từ tài khoản khác, gửi tin nhắn DM và tin nhắn nhóm.
3. **Kỳ vọng**: thông báo hệ thống (macOS Notification Center / Windows Toast) hiện kèm avatar đúng người gửi.
4. Quit hẳn ứng dụng, gửi tin nhắn — **kỳ vọng đã biết trước và chấp nhận**: không có thông báo nào (ngoài phạm vi feature, xem Assumptions trong spec).

## Kịch bản kiểm — Timeout/Fallback (P1, mọi nền tảng)

1. Chặn tạm domain MinIO/avatar (vd sửa `/etc/hosts` trỏ sai, hoặc rate-limit) để giả lập mạng chậm.
2. Gửi tin nhắn từ người có avatar.
3. **Kỳ vọng**: thông báo vẫn hiện đúng thời điểm (không đợi ảnh) với tiêu đề/nội dung đầy đủ, ảnh mặc định thay avatar — đo thời gian hiển thị không vượt SC-003.

## Kiểm tra tự động (bổ sung khi implement)

- Backend: `mvn test -pl chat-backend -Dtest=MessagePushHandlerTest,PushNotificationServiceTest` — case avatarUrl có/không, DM/room, mutable-content bật đúng lúc.
- Frontend: `flutter test` cho `NotificationService` — mock `DefaultCacheManager` trả file/lỗi/timeout, xác nhận `NotificationDetails` được build đúng tham số ảnh theo từng nhánh.
