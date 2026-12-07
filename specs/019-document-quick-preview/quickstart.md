# Quickstart: Xem nhanh tài liệu đính kèm

**Feature**: 019-document-quick-preview

Hướng dẫn chạy & kiểm thử tay tính năng xem nhanh (PDF + ảnh/video).

## Chuẩn bị

1. Backend + Centrifugo + MinIO chạy như thường lệ: `make up && make backend`.
2. Frontend: thêm phụ thuộc PDF rồi lấy package.
   ```bash
   cd chat_frontend
   flutter pub get
   ```
3. **Web (chỉ khi test trên Chrome)**: bật CORS cho bucket `chat-attachments` trên MinIO để viewer fetch được bytes PDF (cho phép origin dev, method GET, header Range). Nếu không bật, trên web tính năng suy biến về "tải về" — vẫn đúng theo FR-010, nhưng sẽ không xem nhanh PDF được.

## Kịch bản kiểm thử tay

### US1 — PDF preview (P1)
1. Gửi một file PDF vào một hội thoại (DM hoặc nhóm).
2. Ở phía người nhận, chạm vào thẻ PDF trong khung chat.
   - ✅ Nội dung PDF mở **ngay trong app**, cuộn được nhiều trang, pinch/zoom được.
   - ✅ Kiểm tra bộ nhớ máy: **không** có file PDF nào được lưu.
3. Trong màn xem nhanh, bấm **"Tải về máy"**.
   - ✅ File được lưu (mobile: share sheet; desktop: chọn thư mục; web: tải blob) và có phản hồi.
4. Đóng màn xem nhanh.
   - ✅ Quay về đúng vị trí khung chat, không còn file rác.

### US2 — Ảnh & video (P2)
1. Gửi 1 ảnh và 1 video, ở phía người nhận chạm vào từng cái.
   - ✅ Mở viewer in-app (ảnh: zoom/xoay; video: play/pause/seek).
   - ✅ Có nút **"Tải về máy"** hoạt động.
   - ✅ Không tự lưu file khi chỉ xem.

### US3 — Định dạng không xem nhanh (P3)
1. Gửi một file `.docx` (hoặc `.xlsx`, `.zip`), chạm vào ở phía người nhận.
   - ✅ App tải về / mở app ngoài như trước (không cố mở preview rồi lỗi).
   - ✅ Thẻ file không gợi ý sai rằng xem nhanh được.

### Edge cases
- **Link hết hạn**: đợi > TTL link presigned rồi mới chạm PDF → app tự refresh và vẫn mở được.
- **Mất quyền**: rời nhóm rồi chạm lại file cũ → thông báo "không có quyền xem", không màn trắng.
- **Mất mạng khi đang nạp PDF**: tắt mạng giữa chừng → thông báo lỗi + nút "Thử lại".
- **Đa nền tảng**: lặp US1 trên mobile, desktop, và web (với CORS bật).

## Kiểm thử tự động

```bash
cd chat_frontend
flutter test
dart format .
```

- Unit test cho `previewKindOf` phủ các dòng C1–C8 của [contract dispatch](contracts/preview-dispatch.md).
- Widget test: chạm bubble PDF → mở `DocumentViewer`; chạm bubble `.docx` → gọi luồng tải về (không mở viewer).
