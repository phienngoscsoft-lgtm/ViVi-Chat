# Quickstart: Kiểm chứng trạng thái hoạt động

**Feature**: 036-presence-status-sync

## Chạy hệ thống

```bash
make up          # centrifugo + redis
make backend     # :8080
make frontend    # chrome
```

Không cần đổi cấu hình Centrifugo và không cần deploy lại — namespace `system` đã bật `presence` sẵn.

## Kiểm nhanh bằng dòng lệnh

**1. Xem Centrifugo đang thấy ai online** (thay `<API_KEY>` bằng `CENTRIFUGO_API_KEY` trong `.env`):

```bash
curl -s -X POST http://localhost:8000/api/channels -H "X-API-Key: <API_KEY>" -H "Content-Type: application/json" -d '{"pattern":"system:*"}'
```

Mỗi kênh `system:<userId>` trả về là một người đang mở ứng dụng. Mở thêm một tab web sẽ thấy `num_clients` của kênh đó tăng, nhưng **số kênh không đổi** — đây chính là lý do đóng một thiết bị không còn làm người dùng bị coi là đã rời đi.

**2. Hỏi trạng thái qua backend** (thay `<JWT>` bằng token lấy từ đăng nhập):

```bash
curl -s "http://localhost:8080/api/presence?userIds=u_01K8A,u_01K8B" -H "Authorization: Bearer <JWT>"
```

## Kịch bản kiểm tay bắt buộc

Đây là những thứ test tự động không bắt được. Chạy đủ trước khi coi là xong.

| # | Kịch bản | Kỳ vọng | Truy vết |
|---|---|---|---|
| 1 | Mở tài khoản A trên điện thoại. Xem A từ tài khoản B trên PC, web và điện thoại cùng lúc | Cả ba nơi đều hiện "Đang hoạt động" trong vòng 20 giây | SC-001, SC-002 |
| 2 | A mở trên cả điện thoại lẫn PC. Đóng hẳn bản PC | B **vẫn** thấy A đang hoạt động, không nhấp nháy | SC-003 — đây là lỗi gốc người dùng báo |
| 3 | A bấm home 30 giây rồi quay lại | B không thấy trạng thái đổi | SC-004 |
| 4 | A đóng hẳn ứng dụng, chờ 5 phút | B thấy "Truy cập 5 phút trước" ở cả tiêu đề khung chat lẫn bảng thông tin | SC-005 |
| 5 | Mở một nhóm 20 thành viên, xem tab mạng | Đúng **1** yêu cầu `/api/presence` mỗi 20 giây, không phải 20 | SC-006 |
| 6 | Tắt Centrifugo (`docker compose stop centrifugo`), chờ 2 phút | Không ai đột ngột bị chuyển thành đã rời đi; trạng thái trôi dần | SC-009, FR-026 |
| 7 | Hỏi `/api/presence` với userId của người hoàn toàn không quen | Trả `online: false, lastActiveAt: null` — giống hệt người chưa từng hoạt động | SC-010, FR-022 |
| 8 | Đổi sang tài khoản khác trên cùng một máy | Trạng thái của tài khoản cũ biến mất sạch, không rò sang | FR-016 |
| 9 | Ngắt mạng máy đang xem 1 phút rồi nối lại | Trạng thái không nhảy loạn; làm mới ngay khi có mạng | FR-017 |
| 10 | Xem nhóm trò chuyện | Vẫn hiện số thành viên, **không** hiện trạng thái hoạt động | FR-020 |

## Chạy test

```bash
make backend-test
```

```bash
cd chat_frontend && flutter test
```

**Baseline cần biết trước khi đọc kết quả**:
- Frontend có sẵn ~77 test đỏ trên `main` (license/poll/board/typing/sticker renderSize) — không phải do thay đổi này gây ra. So với baseline, đừng so với số 0.
- Backend dùng chung một DB test sống qua nhiều lần chạy. Một lần chạy bị kill giữa chừng làm lần sau đỏ giả ở khoá ngoại `conversations_created_by`. Gặp thì dựng lại DB test rồi chạy lại.
