# Quickstart: My Documents

**Feature**: 030-my-documents | **Date**: 2026-08-02

## Chạy môi trường

```bash
make up
```

```bash
make backend
```

```bash
make frontend
```

Cần Centrifugo đã nạp namespace kênh của kho (xem "Cấu hình Centrifugo" bên dưới), MinIO chạy để thử phần tệp.

## Chạy test

```bash
cd chat-backend && ./mvnw test
```

```bash
cd chat_frontend && flutter test
```

## Cấu hình Centrifugo

Kênh của kho là `chat:self:<userId>`, nằm dưới namespace `chat` đang có nên **không cần thêm namespace mới**. Kiểm tra namespace `chat` vẫn bật `history` và `recovery` như với `chat:dm:*` — nếu tắt, nội dung kho sẽ không được replay khi client kết nối lại.

## Kịch bản kiểm thử tay

Cần hai thiết bị (hoặc một trình duyệt + một app) đăng nhập **cùng một tài khoản**.

### 1. Khởi tạo kho (FR-001, FR-002, SC-006)

1. Tài khoản chưa từng mở kho → mở My Documents lần đầu.
2. Kỳ vọng: kho hiện ra ngay, không có bước thiết lập nào.
3. Mở tiếp trên thiết bị thứ hai → phải là **cùng một kho**, không phải kho mới.
4. Đăng xuất, đăng nhập lại → nội dung còn nguyên.

### 2. Gửi trực tiếp (FR-012, FR-014, SC-002)

1. Gửi một dòng chữ vào kho ở thiết bị A.
2. Kỳ vọng: thiết bị B thấy nội dung trong vòng ~3 giây mà không cần tải lại.
3. Lặp lại với ảnh, tệp, tin nhắn thoại.
4. **Trên máy tính**: kéo một tệp từ Finder/Explorer thả vào cửa sổ kho (FR-013).

### 3. Không thông báo, không badge (FR-006, FR-007, SC-005)

1. Đưa app ở thiết bị B về nền (hoặc tắt hẳn).
2. Ở thiết bị A, gửi 5 nội dung vào kho.
3. Kỳ vọng ở thiết bị B: **không** có thông báo đẩy nào, **không** có badge chưa đọc trên My Documents, số badge tổng không đổi.
4. Lặp lại trên cả Android, iOS, web và desktop — đây là bốn đường vẽ thông báo khác nhau.

### 4. Lưu một chạm và tính độc lập (FR-008, FR-009, FR-010, SC-001, SC-003)

1. Ở một hội thoại bất kỳ, mở lớp hành động của một tin có tệp đính kèm → chọn "Lưu vào My Documents".
2. Kỳ vọng: có xác nhận ngắn, không hiện màn chọn đích, không rời khỏi hội thoại đang đọc.
3. Mở kho → thấy nội dung, tải tệp về được.
4. Quay lại hội thoại gốc, **thu hồi** tin đó.
5. Kỳ vọng: bản trong kho **không đổi**, vẫn tải tệp được.
6. Xoá luôn cả hội thoại gốc → bản trong kho vẫn còn.
7. Lưu lại chính một tin đã lưu → kho có thêm một mục mới, không báo lỗi.

### 5. Loại nội dung không lưu được (FR-011)

Mở lớp hành động trên từng loại sau và xác nhận **không thấy** mục "Lưu vào My Documents":

- Tin hệ thống (ví dụ "Nhóm đã được tạo")
- Nhật ký cuộc gọi
- Bình chọn
- Nhắc hẹn
- Tin đã bị thu hồi

### 6. Duyệt theo tab (FR-015 → FR-018, SC-004)

1. Nạp vào kho mỗi loại vài mục: ảnh, tệp, một tin có link, vài dòng chữ.
2. Tab mặc định: thấy tất cả theo dòng thời gian.
3. Chuyển lần lượt Photos / Files / Links / Texts: mỗi tab chỉ đúng loại của nó, có mốc thời gian, cuộn tới cuối thì tải thêm.
4. Mở một tab chưa có gì → thấy trạng thái rỗng có chữ, không phải màn trắng.

### 7. Lối vào (FR-020 → FR-023)

**Máy tính**: biểu tượng kho ở thanh điều hướng dọc, mở được từ mọi màn hình. Panel thông tin bên phải liệt kê Ảnh/Video, Tệp, Liên kết.

**Điện thoại**:
1. Mở kho lần đầu → thấy thẻ giới thiệu kèm nút ghim.
2. Bấm nút ghim → quay lại danh sách trò chuyện, kho nằm ở nhóm ghim trên đầu.
3. Tắt hẳn app rồi mở lại → vẫn ghim.
4. Gửi thêm nội dung vào kho → thẻ giới thiệu **vẫn hiển thị** ở đầu dòng thời gian (FR-023).

### 8. Ranh giới (FR-004, FR-027)

1. Thử xoá / ẩn / rời kho từ danh sách trò chuyện → không có lối vào nào cho các thao tác này.
2. Trong kho, xác nhận **không thấy** lối vào: ghim tin, tạo bình chọn, tạo nhắc hẹn, gọi, thả cảm xúc.
3. Xoá một mục trong kho bằng "xoá ở phía tôi" → mục biến mất, các mục khác còn nguyên.

## Điểm dễ sai khi kiểm thử

- **Thông báo đẩy trên Android khi app bị kill**: đường vẽ thông báo lúc này là handler nền, khác đường lúc app đang mở. Phải thử cả hai.
- **Badge tổng**: kiểm tra cả số trên icon app, không chỉ số trong danh sách hội thoại.
- **Kéo thả trên desktop**: thử cả tệp lớn hơn ngưỡng đính kèm thường để xem lỗi hiện ra có rõ ràng không.
- **Kho rỗng**: mở tab lọc khi chưa có nội dung nào là trường hợp dễ ra màn trắng nhất.
