# Data Model: Màn chọn tệp gửi trong app trên Android

Không có dữ liệu server. Mọi mô hình dưới đây sống trong RAM (trừ 2 tuỳ chọn thiết bị).

## DeviceFile

Một tệp trong bộ nhớ dùng chung, lấy từ MediaStore.

| Trường | Kiểu | Ghi chú |
|--------|------|---------|
| `uri` | String | content URI MediaStore — khoá duy nhất, dùng để đọc bytes và tạo thumbnail |
| `name` | String | tên hiển thị (có đuôi) |
| `mime` | String? | null khi MediaStore không biết — suy loại từ đuôi |
| `sizeBytes` | int | > 0 (tệp 0 byte đã bị lọc ở native) |
| `modifiedAt` | DateTime | từ `DATE_MODIFIED` (giây → ms) |

Suy diễn:
- `kind: DeviceFileKind` — từ mime, rơi về đuôi tệp.
- `isOversize` — `sizeBytes > AttachmentRepository.maxGenericFileBytes` (FR-024).
- `foldedName` — `foldVietnamese(name)`, tính một lần khi nạp (FR-015).

## DeviceFileKind

`image`, `video`, `pdf`, `word`, `excel`, `powerpoint`, `archive`, `audio`, `text`, `other`.
- Có thumbnail: `image`, `video`, `pdf` (FR-012).
- Mỗi kind có icon + màu riêng.

## DeviceFilePickerState (controller)

| Trường | Kiểu | Ghi chú |
|--------|------|---------|
| `files` | List<DeviceFile> | toàn bộ đã nạp, thứ tự `modifiedAt` giảm dần |
| `loadingFirstPage` | bool | true tới khi lô đầu về |
| `loadedAll` | bool | đã nạp hết |
| `loadError` | bool | lỗi nạp (hiện trạng thái lỗi + "Duyệt thêm…") |
| `query` | String | từ khoá tìm kiếm |
| `selectedUris` | List<String> | thứ tự tích (FR-017), tối đa 20 (FR-018) |
| `viewMode` | `grid` \| `list` | FR-014 |

Suy diễn:
- `visibleFiles` = `files` lọc theo `query` (so khớp `foldedName`).
- `canSend` = `selectedUris.isNotEmpty` (FR-021).
- `selectedFiles` = `selectedUris` → DeviceFile theo đúng thứ tự tích (FR-022).

Chuyển trạng thái lựa chọn:
- `toggle(file)`: quá cỡ → từ chối `oversize`; đã chọn → bỏ; đủ 20 → từ chối `limitReached`; ngược lại thêm cuối.
- `selectAllVisible()`: thêm các tệp hợp lệ trong `visibleFiles` chưa chọn, theo thứ tự hiển thị, tới khi đủ 20 (báo `limitReached` nếu bị cắt) (FR-019).
- `clearSelection()`: rỗng.
- Đổi `query` / `viewMode` KHÔNG đổi `selectedUris` (FR-020).

## DeviceFilePickerOutcome (kết quả flow)

- `selected(List<DeviceFile>)` — gửi theo thứ tự.
- `browseSystem` — mở trình chọn hệ thống (từ "Duyệt thêm…", "Dùng trình chọn của máy", hoặc cờ "Không hỏi lại").
- `cancelled`.

## Tuỳ chọn thiết bị (SharedPreferences)

| Khoá | Kiểu | Mặc định |
|------|------|----------|
| `device_file_picker.view_mode` | `grid` \| `list` | `grid` |
| `device_file_picker.skip_access_prompt` | bool | false |
