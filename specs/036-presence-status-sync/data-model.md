# Data Model: Trạng thái hoạt động

**Feature**: 036-presence-status-sync · **Ngày**: 2026-09-22

**Không có thay đổi lược đồ cơ sở dữ liệu. Không có migration Flyway.** Toàn bộ dữ liệu của tính năng này là dữ liệu tạm trong bộ nhớ tiến trình backend (xem [research.md](research.md) R2).

---

## Backend

### `UserPresenceRegistry` — sổ ghi trong bộ nhớ

Một bean duy nhất giữ mốc "lần cuối còn hoạt động" của mọi người dùng từng được ghi nhận.

| Thành phần | Kiểu | Ý nghĩa |
|---|---|---|
| `lastActiveByUserId` | `ConcurrentHashMap<String, Instant>` | Khoá là `userId`, giá trị là thời điểm quét gần nhất còn thấy người đó online |

Thao tác:

| Thao tác | Chữ ký | Ghi chú |
|---|---|---|
| Ghi nhận đang online | `markOnline(Set<String> userIds, Instant at)` | Ghi đè mốc cho toàn bộ tập. **Không** xoá ai vắng mặt — vắng mặt tự trôi thành cũ dần (FR-026) |
| Đọc mốc | `lastActiveAt(String userId) → Instant \| null` | `null` = chưa từng ghi nhận |
| Dọn mục cũ | `evictOlderThan(Instant threshold)` | Gọi cuối mỗi chu kỳ quét, giữ bảng không phình |

**Bất biến**: `markOnline` chỉ bao giờ tiến mốc về phía trước. Một lần quét thất bại không được lùi hay xoá mốc nào.

### `UserPresence` — bản ghi miền

Giá trị suy ra từ sổ ghi tại thời điểm hỏi.

| Trường | Kiểu | Quy tắc |
|---|---|---|
| `userId` | `String` | |
| `online` | `boolean` | `true` khi `now - lastActiveAt ≤ khoảng ân hạn` (mặc định 60s) |
| `lastActiveAt` | `Instant \| null` | `null` khi chưa từng ghi nhận, hoặc khi người hỏi không có quyền xem (FR-022) |

**Quy tắc không phân biệt được (FR-022)**: người không có quan hệ trò chuyện trả về `{online: false, lastActiveAt: null}` — trùng khít với người chưa từng hoạt động. Không có mã lỗi riêng, không có trường nào lộ ra sự khác biệt.

### Nguồn dữ liệu quan hệ

Không phải bảng mới. Dùng `ConversationMemberRepository.findPeerUserIds(userId)` đã có (Feature 015), bọc thêm lớp nhớ tạm trong tiến trình sống 60 giây.

---

## Frontend

### `UserPresence` — mô hình ở tầng data

| Trường | Kiểu | Ghi chú |
|---|---|---|
| `online` | `bool` | Máy chủ quyết định, không tự suy |
| `lastActiveAt` | `DateTime?` | Giờ máy chủ; `null` = chưa từng ghi nhận |

Chuyển trạng thái hiển thị (thuần hàm, kiểm thử được độc lập):

```
online == true                      → "Đang hoạt động"
lastActiveAt == null                → "Không hoạt động"
now - lastActiveAt < 0              → "Đang hoạt động"     (đồng hồ thiết bị lệch, FR-010)
now - lastActiveAt < 60 phút        → "Truy cập N phút trước"
now - lastActiveAt < 24 giờ         → "Truy cập N giờ trước"
còn lại                             → "Truy cập N ngày trước"
```

### Trạng thái của notifier

| Thành phần | Kiểu | Ý nghĩa |
|---|---|---|
| `state` | `Map<String, UserPresence>` | Thay cho `Map<String, bool>` cũ |
| `_watchCountByUserId` | `Map<String, int>` | Đếm tham chiếu — bao nhiêu widget đang cần người này |
| `_timer` | `Timer?` | **Đúng một** timer cho cả ứng dụng (FR-011) |

Vòng đời:

| Sự kiện | Hành vi |
|---|---|
| Widget bắt đầu cần một userId | Tăng đếm; nếu là widget đầu tiên → hỏi ngay |
| Widget thôi cần | Giảm đếm; về 0 → bỏ khỏi tập theo dõi |
| Tập theo dõi rỗng | Dừng timer |
| Ứng dụng xuống nền | Dừng timer (FR-016) |
| Ứng dụng lên tiền cảnh | Hỏi ngay rồi khởi động lại timer (FR-013) |
| Đổi tài khoản / đăng xuất | Xoá sạch state và sổ đếm (FR-016) |
| Yêu cầu thất bại | Giữ nguyên state hiện có (FR-017) |
