# Contract: Method channel `app.chat/device_files` (Android)

Cài đặt native: `DeviceFilesChannel.kt`. Wrapper Dart: `lib/services/device_files_service.dart`. Chỉ Android; nền tảng khác không gọi.

Quyền KHÔNG xin qua kênh này (dùng `permission_handler`). Gọi `queryFiles` khi chưa có quyền trả danh sách thiếu (chỉ media) chứ không lỗi — Dart phải kiểm quyền trước.

## `queryFiles`

Đọc một trang tệp, mới sửa nhất trước.

**Arguments**

| Tên | Kiểu | Bắt buộc | Ghi chú |
|-----|------|----------|---------|
| `offset` | int | có | ≥ 0 |
| `limit` | int | có | 1..1000 |

**Result**: `Map` gồm
- `scanned` (int): số bản ghi MediaStore đã đọc trước khi lọc — offset trang sau = `offset + scanned`; hết khi `scanned < limit`.
- `files` (List<Map>): tệp sau khi lọc (có thể rỗng dù chưa hết), mỗi phần tử:

| Khoá | Kiểu | Ghi chú |
|------|------|---------|
| `uri` | String | `content://media/external/file/<id>` |
| `name` | String | |
| `mime` | String? | |
| `size` | int | > 0 |
| `modifiedMs` | int | epoch ms |

**Bảo đảm**
- Sắp `modifiedMs` giảm dần, ổn định theo `_ID` giảm dần khi trùng.
- Không có thư mục, tệp 0 byte, tệp/thư mục ẩn (đoạn đường dẫn bắt đầu bằng `.`), `Android/data`, `Android/obb`, tệp trong thùng rác/pending.
- Chạy trên luồng nền; kết quả trả về luồng chính.

**Errors**: `query_failed` (message = tên lớp exception, không có đường dẫn).

## `thumbnail`

Tạo (hoặc lấy từ cache) ảnh thu nhỏ JPEG.

**Arguments**

| Tên | Kiểu | Bắt buộc | Ghi chú |
|-----|------|----------|---------|
| `uri` | String | có | từ `queryFiles` |
| `mime` | String? | không | quyết định cách tạo (image/video/pdf) |
| `modifiedMs` | int | có | thành phần khoá cache |
| `sizePx` | int | có | cạnh dài tối đa, vd 256 |

**Result**: `String?` — đường dẫn tuyệt đối tệp JPEG trong `cacheDir/device_file_thumbs/`; `null` khi loại tệp không hỗ trợ hoặc tạo thất bại (không ném lỗi).

**Bảo đảm**
- Cùng `uri` + `modifiedMs` trả cùng tệp cache mà không tạo lại.
- Không bao giờ ghi log đường dẫn/tên tệp.

## `sdkInt`

**Arguments**: không. **Result**: `int` — `Build.VERSION.SDK_INT`. Dùng để chọn quyền: ≥ 30 → `manageExternalStorage`, < 30 → `storage`.

## Đọc nội dung tệp đã chọn

Không thuộc kênh này: dùng `app.chat/document_picker` → `copyToCache({uri, name, maxBytes})` (xem `DocumentPickerChannel.kt`), `uri` là content URI trả từ `queryFiles`.
