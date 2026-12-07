---
description: "Task list — màn chọn tệp gửi trong app trên Android"
---

# Tasks: Màn chọn tệp gửi trong app trên Android

**Input**: Design documents from `/specs/034-android-file-picker-sheet/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/device-files-channel.md, quickstart.md

**Tests**: Không có endpoint HTTP/DB mới. Biên là method channel → có test service với mock channel; controller/flow/sheet có unit & widget test để khoá hành vi chọn (thứ tự, giới hạn, quá cỡ) theo Nguyên tắc VI.

**Organization**: Theo user story; mọi đường dẫn tương đối `chat_frontend/`.

## Format: `[ID] [P?] [Story] Description`

---

## Phase 1: Setup

- [X] T001 Khai báo `MANAGE_EXTERNAL_STORAGE` (kèm `tools:ignore="ScopedStorage"`, namespace `tools` nếu thiếu) trong `android/app/src/main/AndroidManifest.xml`; giữ `READ_EXTERNAL_STORAGE maxSdkVersion=32`
- [X] T002 [P] Thêm chuỗi l10n vào `lib/l10n/app_vi.arb` và `lib/l10n/app_en.arb` (tiêu đề "Gần đây", "Tìm kiếm", "Gửi ({count})", "Chọn tất cả", "Bỏ chọn", "Duyệt thêm…", "Chưa có tệp nào", "Không tìm thấy tệp", "Không tải được danh sách tệp", "Chỉ gửi tối đa {max} tệp mỗi lần", màn giải thích: tiêu đề, mô tả, "Bật quyền", "Dùng trình chọn của máy", "Không hỏi lại"), chạy `flutter gen-l10n`

---

## Phase 2: Foundational (blocking)

- [X] T003 [P] Viết `foldVietnamese(String)` (bỏ dấu, đ→d, lowercase) trong `lib/core/text/vietnamese_fold.dart`
- [X] T004 [P] Test `test/core/text/vietnamese_fold_test.dart`: "Hợp Đồng" → "hop dong", chuỗi ASCII giữ nguyên, rỗng
- [X] T005 Cài đặt kênh native `DeviceFilesChannel.kt` (`queryFiles`, `thumbnail`) theo `specs/034-android-file-picker-sheet/contracts/device-files-channel.md` trong `android/app/src/main/kotlin/com/sync/chat/DeviceFilesChannel.kt`; đăng ký + dispose trong `MainActivity.kt`
- [X] T006 Viết `DeviceFile`, `DeviceFilesService` (`isSupported`, `queryFiles(offset, limit)`, `thumbnailPath(file, sizePx)`, `hasAccess()`, `requestAccess()` qua permission_handler: `manageExternalStorage` Android 11+, `storage` ≤ 10) + `deviceFilesServiceProvider` trong `lib/services/device_files_service.dart`
- [X] T007 [P] Test `test/services/device_files_service_test.dart` với mock channel: parse trang tệp (mime null, size, modifiedMs), trang rỗng, thumbnail null
- [X] T008 [P] Viết `DeviceFileKind` + suy loại từ mime/đuôi + icon/màu + `hasThumbnail` trong `lib/features/chat/device_file_picker/device_file_kind.dart`
- [X] T009 [P] Viết `DeviceFilePickerPreferences` (view mode, skipAccessPrompt) trên SharedPreferences trong `lib/features/chat/device_file_picker/device_file_picker_preferences.dart`

**Checkpoint**: nền tảng xong — các story dùng chung service/kind/prefs.

---

## Phase 3: User Story 1 — Chọn nhanh tệp gần đây và gửi (P1) 🎯 MVP

**Goal**: Có quyền → sheet "Gần đây" liệt kê tệp mới nhất, chọn nhiều theo thứ tự, "Gửi (n)" gửi đúng thứ tự.

**Independent Test**: Quickstart #6.

- [X] T010 [US1] Viết `DeviceFilePickerController` (Notifier autoDispose): nạp lô đầu 60 rồi lô 500 ở nền tới hết, `toggle` có thứ tự + giới hạn 20, `selectedFiles`, `canSend`, trạng thái loading/error/empty trong `lib/features/chat/device_file_picker/device_file_picker_controller.dart`
- [X] T011 [P] [US1] Test controller `test/features/chat/device_file_picker/device_file_picker_controller_test.dart`: lô đầu hiện trước khi nạp hết; toggle thêm/bỏ giữ thứ tự; tệp thứ 21 bị từ chối; lỗi nạp → loadError
- [X] T012 [US1] Viết ô lưới + hàng danh sách (thumbnail lazy qua service, rơi về icon, tên rút gọn giữa, ngày, dung lượng, dấu tích) trong `lib/features/chat/device_file_picker/device_file_tile.dart`
- [X] T013 [US1] Viết `DeviceFilePickerSheet` (bottom sheet ~94%: nút đóng, "Gần đây", nút "Gửi (n)" vô hiệu khi 0, lưới 3 cột, trạng thái loading/trống/lỗi) trả `DeviceFilePickerOutcome` trong `lib/features/chat/device_file_picker/device_file_picker_sheet.dart`
- [X] T014 [US1] Viết `showDeviceFilePickerFlow` (nhánh có quyền → sheet) và `DeviceFilePickerOutcome` trong `lib/features/chat/device_file_picker/device_file_picker_flow.dart`
- [X] T015 [US1] Nối flow vào `_pickAndSendAndroidDocuments` trong `lib/features/chat/chat_screen.dart`: `selected` → đọc bytes từng tệp bằng `AndroidDocumentPicker.readBytes(PickedDocument(uri,name,size))` + hộp chờ + `_sendPickedFileBytes` theo thứ tự; `browseSystem` → nhánh trình chọn hệ thống cũ; `cancelled` → thoát
- [X] T016 [P] [US1] Widget test `test/features/chat/device_file_picker/device_file_picker_sheet_test.dart`: hiện tệp mới nhất đầu, nút gửi vô hiệu khi chưa chọn, chạm → "Gửi (1)", gửi trả selected đúng thứ tự, đóng → cancelled

**Checkpoint**: MVP dùng được khi đã có quyền.

---

## Phase 4: User Story 2 — Bật quyền hoặc dùng cách cũ (P1)

**Goal**: Chưa có quyền → màn giải thích; bật quyền → sheet tự hiện; từ chối/không hỏi lại → trình chọn hệ thống.

**Independent Test**: Quickstart #1–5.

- [X] T017 [US2] Viết `FileAccessExplainerSheet` ("Bật quyền", "Dùng trình chọn của máy", checkbox "Không hỏi lại") trả lựa chọn trong `lib/features/chat/device_file_picker/file_access_explainer_sheet.dart`
- [X] T018 [US2] Mở rộng `showDeviceFilePickerFlow`: kiểm quyền mỗi lần; skipAccessPrompt → browseSystem; explainer → requestAccess → có quyền mở sheet, không có thì giữ explainer; lưu cờ "Không hỏi lại" trong `lib/features/chat/device_file_picker/device_file_picker_flow.dart`
- [X] T019 [P] [US2] Test flow `test/features/chat/device_file_picker/device_file_picker_flow_test.dart` với fake service/prefs: có quyền → sheet; chưa quyền → explainer; bật được → sheet; bật không được → vẫn explainer; "Dùng trình chọn của máy" → browseSystem; cờ skip → browseSystem không hiện explainer; đã có quyền dù có cờ skip → sheet

---

## Phase 5: User Story 3 — Chặn tệp quá cỡ (P2)

**Independent Test**: Quickstart #7.

- [X] T020 [US3] Controller: `toggle` tệp quá `AttachmentRepository.maxGenericFileBytes` trả `oversize` không chọn trong `lib/features/chat/device_file_picker/device_file_picker_controller.dart`
- [X] T021 [US3] Ô mờ khi quá cỡ; chạm hiện `AppToast` với `errFileTooLarge` trong `lib/features/chat/device_file_picker/device_file_tile.dart` và `device_file_picker_sheet.dart`
- [X] T022 [P] [US3] Test: tệp quá cỡ không được chọn (controller) + ô hiển thị mờ (sheet) trong các file test controller/sheet

---

## Phase 6: User Story 4 — Tìm kiếm, lưới/danh sách, chọn tất cả (P2)

**Independent Test**: Quickstart #8–10.

- [X] T023 [US4] Controller: `setQuery` (lọc theo `foldVietnamese`), `visibleFiles`, `selectAllVisible` (bỏ quá cỡ, cắt ở 20 báo limitReached), `clearSelection`, `setViewMode` lưu prefs; lựa chọn giữ khi đổi query/view trong `device_file_picker_controller.dart`
- [X] T024 [US4] Sheet: ô tìm kiếm, nút lưới/danh sách, thanh nổi "Chọn tất cả / Bỏ chọn", trạng thái "Không tìm thấy tệp", dạng danh sách trong `device_file_picker_sheet.dart`
- [X] T025 [P] [US4] Test controller: "hop dong" khớp "Hợp đồng A.pdf"; selectAllVisible chỉ tích kết quả lọc và hợp lệ; cắt ở 20; tệp đã chọn bị ẩn bởi lọc vẫn nằm trong selectedFiles; clearSelection
- [X] T026 [P] [US4] Widget test: chuyển danh sách giữ lựa chọn; tìm không ra → trạng thái trống

---

## Phase 7: User Story 5 — Duyệt thêm (P3)

**Independent Test**: Quickstart #11.

- [X] T027 [US5] Nút "Duyệt thêm…" (cuối danh sách + trạng thái trống/lỗi) trả `browseSystem` trong `device_file_picker_sheet.dart`
- [X] T028 [P] [US5] Widget test: bấm "Duyệt thêm…" → outcome browseSystem

---

## Phase 8: Polish

- [X] T029 Log chẩn đoán `[FILEPICKER]` chỉ số lượng tệp, ms tới lô đầu, số tệp gửi (không tên/đường dẫn) trong controller/flow
- [X] T030 `dart format`, `flutter analyze` các file mới/sửa; chạy toàn bộ test mới + `test/features/chat/outbox` + `test/services/android_document_picker_test.dart`
- [ ] T031 Build APK debug, cài máy Android thật, smoke theo `specs/034-android-file-picker-sheet/quickstart.md`
- [ ] T032 Cập nhật memory trạng thái feature 034

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 → US1 → (US2, US3, US4, US5 độc lập nhau, đều dựa US1) → Polish.
- T005 (native) chặn smoke tay nhưng không chặn test Dart (mock channel).
- T015 phụ thuộc T014; T018 sửa cùng file T014 (tuần tự).
- Controller (T010, T020, T023) cùng file → tuần tự; sheet (T013, T021, T024, T027) cùng file → tuần tự.

## Parallel Example

```text
Phase 2: T003 + T004 + T007 + T008 + T009 song song sau khi T006 định nghĩa DeviceFile (T007 cần T006).
US1: T011 và T016 (test) song song với nhau sau T010/T013.
```

## Implementation Strategy

1. MVP = Phase 1 + 2 + US1 (+ US2 vì không có quyền thì không vào được sheet — cùng P1).
2. Thêm US3 (an toàn dung lượng) → US4 (tìm/chọn tất cả) → US5.
3. Polish + smoke tay trên máy thật.
