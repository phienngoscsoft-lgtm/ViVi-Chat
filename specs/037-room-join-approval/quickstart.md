# Quickstart — kiểm thử tay 037

Cần 3 tài khoản: **T** (trưởng nhóm), **P** (phó nhóm), **M** (thành viên thường), và một tài khoản **X** chưa ở trong nhóm. Nên dùng ít nhất 2 thiết bị (hoặc web + desktop).

```bash
make up
make backend
make frontend
```

## Kịch bản 1: Đề xuất và duyệt (US1, FR-008/012)

1. T tạo nhóm với P, M. Nâng P lên phó nhóm.
2. Mở Quản lý nhóm bằng T: "Chế độ phê duyệt thành viên mới" phải **đang bật**, không còn nhãn "Sắp có".
3. M bấm "Thêm thành viên" (nút không mờ), chọn X, Xác nhận. M thấy toast "đã gửi yêu cầu, chờ trưởng/phó nhóm duyệt".
4. X: danh sách hội thoại **không** có nhóm, không có thông báo.
5. T (đang mở nhóm): trong ≤3 giây thấy dải "1 yêu cầu tham gia đang chờ duyệt". M **không** thấy dải này.
6. T chạm dải → danh sách duyệt hiện X, người đề xuất M, thời điểm.
7. T bấm "Duyệt". X thấy nhóm xuất hiện trong ≤3 giây, có push "được thêm vào nhóm". Hàng tin có "T đã duyệt X vào nhóm theo đề xuất của M". Dải báo biến mất ở T và P.

## Kịch bản 2: Từ chối (FR-013)

1. M đề xuất X lần nữa (X đã rời nhóm từ trước, hoặc dùng tài khoản khác).
2. P bấm "Từ chối". Yêu cầu biến mất ở cả T và P, X không nhận gì, hàng tin không có tin hệ thống.

## Kịch bản 3: Tắt phê duyệt (US2)

1. T tắt công tắc. Kiểm trên thiết bị khác của T: công tắc đã tắt.
2. M thêm Y → Y vào thẳng, tin hệ thống "M đã thêm Y".
3. T bật lại → M thêm Z → Z vào hàng chờ.
4. Để Z đang chờ, T tắt công tắc: Z **không** tự vào nhóm, mục "Duyệt thành viên (1)" vẫn hiện, duyệt vẫn được.

## Kịch bản 4: Màn thêm thành viên đánh dấu người chờ (FR-008c)

1. Có yêu cầu chờ cho Z. M mở "Thêm thành viên", tìm Z: hiện "Đang chờ duyệt", không tick được.

## Kịch bản 5: Hai quản trị viên cùng duyệt (US3)

1. T và P cùng mở danh sách duyệt.
2. T duyệt Z. Trên máy P, Z biến mất trong ≤3 giây.
3. Lặp lại, lần này tắt mạng máy P trước khi T duyệt, rồi P bấm "Từ chối" khi đã có mạng lại: P nhận thông báo "yêu cầu đã được xử lý", Z vẫn là thành viên.

## Kịch bản 6: Chặn và nhóm đầy (FR-017/018/019)

1. T chặn W khỏi nhóm. M thêm W → toast "1 người không thể thêm", không nêu lý do.
2. Z đang chờ, T chặn Z → yêu cầu của Z biến mất.
3. (Tuỳ chọn, đặt `APP_ROOM_MAX_MEMBERS` nhỏ) Nhóm đầy: T bấm duyệt → báo nhóm đã đủ thành viên, yêu cầu vẫn còn.

## Kịch bản 7: Bản app cũ (FR-005, edge case)

1. Dùng bản build trước 037 đăng nhập T, gạt "Ghim tin nhắn".
2. Trên bản mới: "Chế độ phê duyệt" vẫn **bật**.
3. Bản cũ đăng nhập M: nút "Thêm thành viên" vẫn mờ, không có đường vượt phê duyệt.

## Kịch bản 8: Lịch sử theo mốc duyệt (FR-021)

1. T tắt "Cho phép thành viên mới đọc tin nhắn gần nhất".
2. M đề xuất X, gửi vài tin, rồi T mới duyệt X.
3. X chỉ thấy tin từ lúc được duyệt trở đi, không thấy tin gửi trong lúc chờ.
