# Quickstart: kiểm tra màn chọn tệp trên Android

## Chuẩn bị

```bash
cd chat_frontend
flutter build apk --debug --dart-define-from-file=env/megavietnam.json
adb install -r build/app/outputs/flutter-apk/app-debug.apk
# tệp mẫu
adb push some.pdf /sdcard/Download/Hợp\ đồng\ A.pdf
adb shell appops set com.novachat.app MANAGE_EXTERNAL_STORAGE default   # gỡ quyền để thử luồng xin quyền
```

Tạo tệp quá cỡ: `head -c 262144000 /dev/urandom > big.bin && adb push big.bin /sdcard/Download/`.

## Test tự động

```bash
cd chat_frontend
flutter test test/core/text/vietnamese_fold_test.dart test/services/device_files_service_test.dart test/features/chat/device_file_picker
```

## Smoke tay (Android thật)

| # | Kịch bản | Kỳ vọng | Spec |
|---|----------|---------|------|
| 1 | Chưa có quyền → ⋯ → Tài liệu | Màn giải thích với "Bật quyền", "Dùng trình chọn của máy", "Không hỏi lại" | US2-1 |
| 2 | Bật quyền → bật trong Cài đặt → quay lại | Màn chọn tự hiện, tệp mới nhất ở đầu | US2-2, US1-1 |
| 3 | Quay lại từ Cài đặt mà không bật | Vẫn ở màn giải thích, không lỗi | US2-3 |
| 4 | "Dùng trình chọn của máy" | Trình chọn hệ thống mở, gửi được | US2-4 |
| 5 | Tích "Không hỏi lại" rồi bấm Tài liệu lần nữa | Trình chọn hệ thống mở thẳng | US2-5 |
| 6 | Có quyền, chọn A, B, C → Gửi (3) | 3 tin theo thứ tự A, B, C | US1-4 |
| 7 | Tệp 250MB | Ô mờ; chạm → thông báo vượt 200MB; Chọn tất cả bỏ qua | US3 |
| 8 | Gõ "hop dong" | Chỉ còn "Hợp đồng A.pdf" | US4-1 |
| 9 | Chuyển danh sách, đóng, mở lại | Vẫn dạng danh sách; lựa chọn giữ khi chuyển | US4-3 |
| 10 | Chọn 21 tệp / Chọn tất cả với > 20 tệp | Dừng ở 20 + thông báo giới hạn | FR-018/019 |
| 11 | "Duyệt thêm…" → chọn tệp Drive | Gửi được, hộp chờ tải hiện | US5 |
| 12 | Máy có ≥ 10.000 tệp | Tệp đầu hiện < 1s, cuộn mượt | SC-001/003 |
| 13 | iPhone / web / desktop bấm Tài liệu | Trình chọn cũ, không đổi | FR-002 |
