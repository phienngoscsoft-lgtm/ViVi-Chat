# Research: Màn chọn tệp gửi trong app trên Android

## R1. Quyền đọc mọi tệp

- **Decision**: Android 11+ dùng `MANAGE_EXTERNAL_STORAGE`, xin qua `permission_handler` (`Permission.manageExternalStorage.request()` mở trang Cài đặt "Truy cập tất cả tệp" của app và hoàn tất khi người dùng quay lại). Android ≤ 10 dùng `Permission.storage` (hộp thoại hệ thống, `READ_EXTERNAL_STORAGE` đã khai báo `maxSdkVersion=32`).
- **Rationale**: Scoped storage từ Android 11 chỉ cho app thấy tệp media (ảnh/video/âm thanh) hoặc tệp tự tạo; PDF/Word/ZIP của app khác chỉ liệt kê được khi có quyền này. `permission_handler` đã là dependency, xử lý sẵn vòng mở Cài đặt → quay lại → đọc trạng thái.
- **Alternatives considered**: `READ_MEDIA_*` (không thấy tài liệu — cách A đã bị loại); tự viết `ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION` trong Kotlin (trùng việc permission_handler làm sẵn). Google Play hạn chế quyền này — chấp nhận vì app phát hành APK tự ký (người dùng xác nhận).

## R2. Nguồn danh sách tệp

- **Decision**: Truy vấn `MediaStore.Files.getContentUri("external")` (Android 10+: `MediaStore.VOLUME_EXTERNAL` gồm cả thẻ SD) với cột `_ID, DISPLAY_NAME, MIME_TYPE, SIZE, DATE_MODIFIED, DATA`, điều kiện `SIZE > 0` và bỏ thư mục (`FORMAT != 0x3001` association / `MIME_TYPE IS NOT NULL OR` đuôi tệp), sắp `DATE_MODIFIED DESC`, phân trang bằng `QUERY_ARG_LIMIT/OFFSET` (API 26+) hoặc `LIMIT … OFFSET` trong sort order (API < 26). Lọc thêm phía native: đường dẫn chứa `/.` (thư mục/tệp ẩn) hoặc `/Android/data/`, `/Android/obb/`. MediaStore mặc định đã bỏ tệp trong thùng rác và tệp pending.
- **Rationale**: MediaStore là chỉ mục có sẵn, sắp xếp + phân trang ở SQLite → lô đầu vài chục ms với hàng chục nghìn tệp (SC-001). Có quyền all-files thì bảng `Files` trả cả tài liệu không phải media.
- **Alternatives considered**: Duyệt đệ quy `File(Environment.getExternalStorageDirectory())` — phải quét hết cây mới sắp theo ngày được, chậm hàng giây tới hàng chục giây trên máy nhiều tệp, và tốn pin; `DocumentsContract` — cần người dùng chọn thư mục gốc, không phù hợp. Nhược điểm chấp nhận: tệp vừa tạo mà MediaStore chưa quét có thể chưa hiện ngay (thường vài giây) — "Duyệt thêm…" vẫn lấy được.

## R3. Nạp và tìm kiếm

- **Decision**: Controller nạp lô đầu 60 tệp để hiện ngay, sau đó nạp tiếp các lô 500 tệp ở nền cho tới hết (dừng khi sheet đóng). Tìm kiếm lọc phía Dart trên toàn bộ tệp đã nạp bằng `foldVietnamese(name).contains(foldVietnamese(query))`. Danh sách hiển thị bằng `SliverGrid`/`SliverList` builder (chỉ dựng ô đang thấy).
- **Rationale**: Metadata 10.000 tệp ~ 1–2MB RAM — nhỏ. Lọc Dart cho phép bỏ dấu tiếng Việt đúng yêu cầu (FR-015); `LIKE` của SQLite MediaStore không bỏ dấu. Nạp dần giữ lô đầu nhanh.
- **Alternatives considered**: Tìm bằng query native `DISPLAY_NAME LIKE` — không bỏ dấu, phải gọi lại kênh mỗi phím gõ; chỉ lọc trên lô đã hiện — sai kết quả với tệp cũ.

## R4. Ảnh thu nhỏ

- **Decision**: Native tạo JPEG 256px, lưu `cacheDir/device_file_thumbs/<sha1(uri|modifiedMs)>.jpg`, trả đường dẫn; ảnh/video: `ContentResolver.loadThumbnail` (API 29+), `MediaStore.Images/Video.Thumbnails` hoặc `ThumbnailUtils.createVideoThumbnail(path)` + `BitmapFactory` inSampleSize (API < 29); PDF: `PdfRenderer` trang đầu. Executor 3 luồng. Dart cache `Future<String?>` theo uri trong phiên; ô chỉ xin thumbnail khi được dựng; lỗi/null → icon theo loại.
- **Rationale**: Tạo trên native tránh đẩy bytes ảnh lớn qua channel và tránh decode trên UI isolate; cache theo `modified` tự vô hiệu khi tệp đổi; `cacheDir` được hệ thống dọn khi thiếu chỗ.
- **Alternatives considered**: `pdfrx` trong Dart cho PDF — nạp PDFium cho từng ô, nặng khi cuộn; `photo_manager` — chỉ media, không có PDF, và mang quyền riêng.

## R5. Đọc bytes tệp đã chọn

- **Decision**: Tái dùng `AndroidDocumentPicker.readBytes(PickedDocument(uri: content://media/…, name, size))` — kênh `document_picker` mở `openInputStream` trên content URI của MediaStore, sao chép có trần 200MB rồi đọc.
- **Rationale**: Đã có, đã test, đã có trần dung lượng giữa chừng; content URI MediaStore đọc được khi có quyền. Không nhân bản logic đọc/giới hạn.
- **Alternatives considered**: Đọc thẳng `File(DATA)` — `DATA` bị deprecate và có ROM trả rỗng; thêm method đọc mới trong `device_files` — trùng lặp.

## R6. Hình thức hiển thị

- **Decision**: `showModalBottomSheet(isScrollControlled: true, useSafeArea: true)` cao ~94% màn hình, bo góc trên, header theo mẫu iOS: nút đóng trái, "Gần đây" giữa, nút lưới/danh sách và nút "Gửi (n)" phải; thanh dưới nổi hai nút "Chọn tất cả" / "Bỏ chọn"; "Duyệt thêm…" là ô cuối danh sách + trong trạng thái trống. Lưới 3 cột.
- **Rationale**: Khớp ảnh tham chiếu người dùng đưa; bottom sheet giữ ngữ cảnh khung chat phía sau, đóng bằng vuốt xuống/nút back.
- **Alternatives considered**: Route toàn màn hình qua go_router — mất cảm giác "sheet" và phải thêm route vào `router.dart` không cần thiết.

## R7. Tuỳ chọn thiết bị

- **Decision**: `SharedPreferences` trực tiếp với khoá `device_file_picker.view_mode` (`grid|list`, mặc định `grid`) và `device_file_picker.skip_access_prompt` (bool).
- **Rationale**: Là tuỳ chọn của thiết bị, không gắn tài khoản (khác `account_scoped_prefs`); đổi tài khoản vẫn giữ.
- **Alternatives considered**: `AccountScopedPrefs` — sai ngữ nghĩa (quyền hệ thống là của máy).
