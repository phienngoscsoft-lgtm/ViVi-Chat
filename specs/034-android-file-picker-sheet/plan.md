# Implementation Plan: Màn chọn tệp gửi trong app trên Android

**Branch**: `034-android-file-picker-sheet` | **Date**: 2026-09-15 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/034-android-file-picker-sheet/spec.md`

## Summary

Trên Android, "Tài liệu" mở một bottom sheet gần toàn màn hình kiểu trình chọn tệp iOS thay cho trình chọn hệ thống. Danh sách tệp lấy từ **MediaStore** (bảng `Files`, mọi volume) qua một method channel native mới `app.chat/device_files` — nhanh và phân trang được, không phải duyệt cây thư mục. Quyền xin qua `permission_handler` đã có (`manageExternalStorage` trên Android 11+, `storage` trên Android ≤ 10). Ảnh thu nhỏ (ảnh/video/PDF) tạo native và cache trong `cacheDir`. Bytes của tệp đã chọn đọc qua kênh `app.chat/document_picker` sẵn có (sao chép có trần 200MB), rồi gửi qua hàng đợi gửi (feature 033). Không đổi backend.

## Technical Context

**Language/Version**: Dart 3.11 / Flutter 3.41; Kotlin (Android, Kotlin Gradle Plugin hiện có)

**Primary Dependencies**: `flutter_riverpod` (state), `permission_handler` 11.x (quyền, đã có), `shared_preferences` (tuỳ chọn thiết bị, đã có), Android `MediaStore` / `ThumbnailUtils` / `PdfRenderer` (native SDK, không thêm thư viện)

**Storage**: Không có dữ liệu bền mới ngoài 2 khoá `shared_preferences` (dạng hiển thị, "Không hỏi lại") và cache ảnh thu nhỏ trong `cacheDir/device_file_thumbs`

**Testing**: `flutter test` + `mocktail` (controller, gập dấu tiếng Việt, widget màn chọn, luồng quyền với fake service); native Kotlin kiểm bằng smoke tay theo [quickstart.md](quickstart.md)

**Target Platform**: Android 7.0+ (minSdk của Flutter); iOS/web/desktop giữ nguyên

**Project Type**: mobile-app (Flutter, phần native Android)

**Performance Goals**: tệp đầu tiên hiện < 1s với 10.000 tệp (SC-001); cuộn mượt với 10.000 tệp (SC-003)

**Constraints**: không đọc nội dung tệp chưa chọn; không log tên/đường dẫn (FR-026); tối đa 20 tệp/lần (FR-018); trần 200MB (FR-024)

**Scale/Scope**: 1 kênh native mới (~250 dòng Kotlin), 1 service Dart, 1 thư mục feature ~6 file UI/state, sửa 1 điểm trong `chat_screen.dart`

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Nguyên tắc | Đánh giá | Ghi chú |
|------------|----------|---------|
| I. Code dễ đọc | ✅ | Hằng số có tên: `maxSelectableFiles = 20`, kích thước trang, kích thước ảnh thu nhỏ; controller tách khỏi widget |
| II. Module theo nghiệp vụ | ✅ | Kênh native bọc ở `services/device_files_service.dart` (không import widget); UI + state ở `features/chat/device_file_picker/`; phụ thuộc `features → services → core`. Gập dấu tiếng Việt đặt ở `core/text/` (thuộc domain văn bản, không phải utils chung) |
| III. Mở rộng / bảo trì | ✅ | Toàn bộ tính năng nằm sau một điểm vào (`showDeviceFilePickerFlow`) — xoá thư mục feature + 1 nhánh trong `chat_screen` là gỡ sạch |
| IV. Không over-engineer | ✅ | Không thêm package; tái dùng `permission_handler`, `shared_preferences`, kênh `document_picker` (đọc bytes có trần). Không làm duyệt thư mục/lọc loại (ngoài phạm vi) |
| V. Bảo mật | ✅ | Quyền do người dùng bật, có lối thoát "Dùng trình chọn của máy"; không gửi/log danh sách tệp; ảnh thu nhỏ chỉ ở `cacheDir` riêng của app |
| VI. Test ở biên | ✅ | Không có endpoint mới. Biên là method channel: có contract + test service với mock channel; controller/widget/flow có unit & widget test |
| VII. Vietnamese-first | ✅ | Spec, tài liệu, chuỗi giao diện tiếng Việt (có bản en trong arb) |

**Re-check sau Phase 1**: ✅ không vi phạm. Rủi ro chính: quyền `MANAGE_EXTERNAL_STORAGE` bị Google Play chặn — chấp nhận vì app phát hành APK tự ký (ghi trong research R1).

## Thiết kế

### Luồng

```
Bấm "Tài liệu" (Android)
  └─ DeviceFilePickerFlow
       ├─ có quyền ─────────────────────────────► DeviceFilePickerSheet
       ├─ chưa quyền + "Không hỏi lại" ─────────► trình chọn hệ thống (AndroidDocumentPicker)
       └─ chưa quyền ─► FileAccessExplainerSheet
                          ├─ Bật quyền → permission_handler.request → có quyền → DeviceFilePickerSheet
                          ├─ Dùng trình chọn của máy → trình chọn hệ thống
                          └─ Không hỏi lại (checkbox) → lưu cờ
DeviceFilePickerSheet trả về:
  • selected(List<DeviceFile>)  → chat_screen đọc bytes qua AndroidDocumentPicker.readBytes → hàng đợi gửi
  • browseSystem                → trình chọn hệ thống
  • cancelled                   → không làm gì
```

### Native (Kotlin)

`android/app/src/main/kotlin/com/sync/chat/DeviceFilesChannel.kt` — kênh `app.chat/device_files`, đăng ký trong `MainActivity.configureFlutterEngine` cạnh `DocumentPickerChannel`:

- `queryFiles({offset, limit})` → trang tệp từ `MediaStore.Files` (volume `external`), `SIZE > 0`, bỏ thư mục, bỏ đường dẫn chứa `/.` và `/Android/data|obb/`, sắp `DATE_MODIFIED DESC`. Chạy trên executor nền.
- `thumbnail({uri, mime, modifiedMs, sizePx})` → đường dẫn JPEG trong `cacheDir/device_file_thumbs/` (khoá = hash uri+modified), tạo bằng `ContentResolver.loadThumbnail` (API 29+) / `ThumbnailUtils` (cũ hơn) cho ảnh-video, `PdfRenderer` trang 1 cho PDF; null khi không tạo được.
- Manifest thêm `MANAGE_EXTERNAL_STORAGE` (`tools:ignore="ScopedStorage"`) và nâng `READ_EXTERNAL_STORAGE` giữ `maxSdkVersion=32`.

Chi tiết: [contracts/device-files-channel.md](contracts/device-files-channel.md).

### Frontend

```
lib/core/text/
└── vietnamese_fold.dart                  foldVietnamese(): bỏ dấu + đ→d + lowercase (tìm theo tên)

lib/services/
└── device_files_service.dart             DeviceFile, DeviceFilesService (queryFiles, thumbnailPath,
                                          hasAccess, requestAccess) + provider

lib/features/chat/device_file_picker/
├── device_file_kind.dart                 DeviceFileKind (image/video/pdf/word/excel/powerpoint/archive/audio/text/other) + icon/màu
├── device_file_picker_preferences.dart   dạng hiển thị, cờ "Không hỏi lại" (SharedPreferences)
├── device_file_picker_controller.dart    Notifier: nạp lô, lọc, lựa chọn có thứ tự, giới hạn 20, trần 200MB
├── device_file_picker_sheet.dart         bottom sheet: header (đóng · "Gần đây" · lưới/danh sách · Gửi (n)), tìm kiếm,
│                                         lưới/danh sách, thanh "Chọn tất cả / Bỏ chọn", "Duyệt thêm…", trạng thái trống
├── device_file_tile.dart                 ô lưới + hàng danh sách (thumbnail lazy, dấu tích, mờ khi quá cỡ)
├── file_access_explainer_sheet.dart      màn giải thích quyền
└── device_file_picker_flow.dart          showDeviceFilePickerFlow() → DeviceFilePickerOutcome
```

`chat_screen.dart`: `_pickAndSendAndroidDocuments` gọi flow trước; `selected` → đọc từng tệp bằng `AndroidDocumentPicker.readBytes(PickedDocument(uri,name,size))` rồi `_sendPickedFileBytes`; `browseSystem`/fallback → nhánh trình chọn hệ thống hiện tại.

## Project Structure

### Documentation (this feature)

```text
specs/034-android-file-picker-sheet/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── device-files-channel.md
└── tasks.md             # /speckit-tasks
```

### Source Code (repository root)

```text
chat_frontend/
├── android/app/src/main/
│   ├── AndroidManifest.xml                          + MANAGE_EXTERNAL_STORAGE
│   └── kotlin/com/sync/chat/
│       ├── DeviceFilesChannel.kt                    MỚI
│       └── MainActivity.kt                          đăng ký kênh
├── lib/
│   ├── core/text/vietnamese_fold.dart               MỚI
│   ├── services/device_files_service.dart           MỚI
│   ├── features/chat/device_file_picker/            MỚI (7 file)
│   ├── features/chat/chat_screen.dart               nối flow
│   └── l10n/app_vi.arb, app_en.arb                  chuỗi mới
└── test/
    ├── core/text/vietnamese_fold_test.dart
    ├── services/device_files_service_test.dart
    └── features/chat/device_file_picker/
        ├── device_file_picker_controller_test.dart
        ├── device_file_picker_sheet_test.dart
        └── device_file_picker_flow_test.dart
```

**Structure Decision**: Mobile app Flutter một project; phần native chỉ Android. Feature đặt dưới `features/chat/` vì chỉ khung chat dùng.

## Complexity Tracking

Không có vi phạm cần biện minh.
