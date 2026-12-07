# Contract: Lớp phủ "Chi tiết bình chọn" (UI)

**Feature**: 026-room-poll

Hợp đồng giao diện giữa `chat_screen` (chủ dữ liệu) và `poll_detail_sheet` (hiển thị).

## Điểm vào

```dart
Future<void> showPollDetail(
  BuildContext context, {
  required ValueListenable<Poll?> poll,   // nguồn cập nhật realtime (R4)
  required List<PollVoter> Function(List<String> userIds) resolveVoters,
  required List<PollVoter> Function(Set<String> votedUserIds) resolveNonVoters,
  String? scrollToOptionId,               // cuộn tới nhóm này khi mở (FR-001a)
})
```

- Màn hẹp → `showModalBottomSheet`; màn rộng → `showDialog` (FR-020), theo đúng nhánh `isWideLayout` mà `showReactionUsers` đang dùng.
- Lớp phủ **chỉ đọc** — không nhận callback bỏ phiếu nào (FR-021).
- `poll.value == null` (bình chọn biến mất khỏi tin) → tự đóng.

## Hai hàm resolve do `chat_screen` cung cấp

Widget không tự tra danh tính — nó nhận hàm từ màn cha, giữ đúng hướng phụ thuộc `features → data` và giữ widget không biết gì về `RoomMember`.

| Hàm | Trách nhiệm |
|---|---|
| `resolveVoters(userIds)` | Ánh xạ id → `PollVoter`, **giữ nguyên thứ tự đầu vào**, đặt `hasLeft = true` khi không tra được người trong nhóm |
| `resolveNonVoters(votedUserIds)` | Thành viên hiện tại trừ đi những người đã bỏ phiếu |

`resolveVoters` **phải** giữ thứ tự vì thứ tự đó chính là đảm bảo từ server (xem [poll-voter-order.md](poll-voter-order.md)); đảo thứ tự ở bước này là làm hỏng FR-007a một cách âm thầm.

## Cấu trúc hiển thị

```
┌────────────────────────────────────────┐
│  ‹   Chi tiết bình chọn            ✕   │   FR-008
├────────────────────────────────────────┤
│  [chỉ khi chọn nhiều] N người · M lượt │   FR-011
│                                        │
│  <Phương án nhiều phiếu nhất>  (4)     │   FR-003, FR-004
│    (◕) Bạn          (◕) Anh Hiếu       │   FR-006, FR-007b
│    (◕) Vượng        (◕) Toàn Thắng     │
│                                        │
│  <Phương án tiếp theo>  (3)            │
│    …                                   │
│                                        │
│  Chưa bình chọn  (2)                   │   FR-017 — luôn cuối cùng
│    (○) Minh Anh     (○) Thu Hà         │   FR-019 — ảnh mờ hơn
└────────────────────────────────────────┘
```

## Bất biến hiển thị

| # | Bất biến | FR |
|---|---|---|
| 1 | Nhóm phương án sắp giảm dần theo số phiếu; bằng phiếu → theo thứ tự gốc | FR-003 |
| 2 | Phương án 0 phiếu không xuất hiện | FR-005 |
| 3 | Số người liệt kê trong nhóm == số ghi ở tiêu đề nhóm | FR-015a |
| 4 | "Bạn" đứng đầu nhóm mình có mặt, kể cả nhóm "Chưa bình chọn" | FR-007b |
| 5 | Nhóm "Chưa bình chọn" luôn cuối, ẩn khi rỗng, ảnh đại diện `opacity 0.5` + tiêu đề màu chữ phụ | FR-017/018/019 |
| 6 | Người đã rời nhóm hiện trong nhóm phương án, không hiện ở "Chưa bình chọn" | FR-015/015b |
| 7 | Không có phần tử nào bỏ phiếu được | FR-021 |

## Thay đổi ở `MessageBubblePoll`

| Thay đổi | FR |
|---|---|
| Hàng ảnh đại diện dùng ảnh thật (`AvatarWithPresence`) thay ảnh màu chung chung | FR-013 |
| Hàng ảnh đại diện + "+N" bọc `GestureDetector` **tách khỏi** `InkWell` bỏ phiếu | FR-001, FR-001b |
| Khi chưa ai bỏ phiếu: hiện dòng **"Xem ai đã bình chọn"** chạm được (khác chuỗi trạng thái rỗng bên trong màn chi tiết) | FR-001c |
| Props mới: `onShowDetail(String optionId)`, `resolveVoters` | — |

**Bất biến quan trọng nhất**: chạm vào hàng ảnh đại diện **không bao giờ** làm thay đổi phiếu của người dùng (FR-001b). Đây là hồi quy dễ xảy ra nhất của feature — bắt buộc có test riêng.
