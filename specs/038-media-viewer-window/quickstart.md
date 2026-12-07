# Quickstart: Kiểm tay trình xem ảnh cửa sổ riêng

## Chạy

```bash
cd chat_frontend && flutter pub get && flutter run -d macos   # hoặc -d windows / -d linux
```

Sửa runner native (Windows/macOS/Linux) cần **build lại hoàn toàn** — hot restart không nạp callback đăng ký plugin mới.

## Kiểm nhanh (theo thứ tự)

1. Mở hội thoại có ≥3 ảnh + 1 video. Bấm một ảnh → cửa sổ riêng hiện ra phía trước, đúng ảnh, có danh sách ảnh bên phải.
2. Bấm X của cửa sổ ảnh → chỉ cửa sổ ảnh biến mất, cửa sổ chat vẫn hiện (SC-001).
3. Bấm ảnh khác → cửa sổ ảnh hiện lại **nhanh** (< 0,5 s), đúng ảnh mới. Trên Windows kiểm Task Manager / taskbar: chỉ 1 cửa sổ ảnh (SC-002).
4. Để cửa sổ ảnh mở, bấm vào cửa sổ chính, chuyển sang hội thoại khác, bấm ảnh → cửa sổ ảnh đổi sang ảnh + tiêu đề của hội thoại mới, không sót ảnh cũ.
5. Thu nhỏ cửa sổ ảnh, bấm ảnh khác → cửa sổ bung lên, có focus (Esc đóng được ngay).
6. Bấm liên tục 5 ảnh thật nhanh → vẫn 1 cửa sổ, hiện ảnh bấm cuối.
7. Trong cửa sổ ảnh: mũi tên trái/phải, phím ←/→, cuộn danh sách tới cuối (nạp thêm ảnh cũ), xoay, phóng to/thu nhỏ.
8. Thả cảm xúc trong cửa sổ ảnh → bong bóng tin ở cửa sổ chính cập nhật ngay. Thả từ cửa sổ chính → cửa sổ ảnh cập nhật. Bấm badge → danh sách người thả.
9. Copy hình ảnh (dán vào Paint/Preview), Chép liên kết, Tải xuống (hộp thoại lưu) — toast hiện trong cửa sổ ảnh.
10. Chia sẻ → cửa sổ chính lên trước, màn chọn nơi chuyển tiếp mở với ảnh đó.
11. Xem tin nhắn gốc (chuột phải trên ảnh) → cửa sổ ảnh ẩn, cửa sổ chính lên trước, cuộn tới tin và nháy sáng. Lặp lại khi cửa sổ chính đang ở hội thoại khác và khi đang ẩn dưới khay.
12. Xoá ở phía tôi / Thu hồi (ảnh của mình) → ảnh biến mất ở cả hai cửa sổ; ảnh cuối cùng → cửa sổ ảnh tự ẩn.
13. Video: phát, rồi bấm X → hết tiếng. Phát, rồi bấm ảnh khác từ cửa sổ chính → video cũ dừng.
14. Bấm nền đen / kéo dọc ảnh → cửa sổ KHÔNG đóng.
15. Cửa sổ ảnh đang mở, bấm X của **cửa sổ chính** → cả hai cùng ẩn; mở lại từ khay chỉ hiện cửa sổ chính.
16. Cửa sổ ảnh đang mở → Đăng xuất → cửa sổ ảnh biến mất (SC-005). Đăng nhập tài khoản khác, bấm ảnh → cửa sổ tạo lại bình thường.
17. Khay → Thoát → không còn tiến trình nào.
18. Panel Thông tin / Kho lưu trữ → bấm ảnh, bấm video → mở trong cùng cửa sổ riêng, không có cảm xúc / xem tin gốc.
19. Web (`flutter run -d chrome`) và Android: bấm ảnh → lớp phủ như cũ.
20. macOS: rê chuột trên nút trong cửa sổ ảnh → con trỏ bàn tay (QĐ-12). Thông báo tin nhắn mới vẫn đổ chuông/bấm vào được khi cửa sổ ảnh đang mở (QĐ-4).
21. Tài liệu (US6): bấm một PDF → mở trong cửa sổ riêng; cửa sổ đang hiện ảnh thì chuyển sang PDF, không thêm cửa sổ. Bấm X / Esc → quay về khung chat.
22. Bấm tệp .txt / .csv → cửa sổ riêng hiện nội dung. Nút "Tải về máy" trong cửa sổ riêng lưu được tệp.
23. Production (link công khai): bấm .docx / .xlsx → cửa sổ riêng hiện Office Online (macOS/Windows). Dev (localhost) → tải tệp về như cũ.
24. Tài liệu của nhóm đã rời → cửa sổ riêng hiện "không có quyền".

## Giới hạn đã biết

- Thu hồi từ máy khác chỉ gỡ ảnh khỏi cửa sổ ảnh khi hội thoại gốc còn mở ở cửa sổ chính.
- Lần mở ảnh đầu tiên của mỗi lần chạy app chậm hơn (khởi động engine phụ); cửa sổ ảnh ẩn giữ ~60–100 MB RAM.
- Linux: video chưa phát được (không có `video_player` cho Linux — như trình xem cũ).
- Linux: Word/Excel/PowerPoint vẫn mở trình duyệt (flutter_inappwebview chưa có bản Linux).
