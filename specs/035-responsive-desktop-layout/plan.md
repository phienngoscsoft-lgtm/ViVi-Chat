# Implementation Plan: Bố cục co giãn kiểu Zalo PC khi thu nhỏ cửa sổ desktop

**Branch**: `035-responsive-desktop-layout` | **Date**: 2026-09-15 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/035-responsive-desktop-layout/spec.md`

## Summary

Tách một ngưỡng 900px đang gánh hai việc thành hai trục:

1. **Tương tác** (`usesMobileUi`): máy tính (macOS/Windows/Linux, kể cả web trên các hệ đó) luôn là kiểu máy tính; Android/iOS giữ luật cũ `width < 900`.
2. **Bố cục** (`paneLayoutOf`, `sidePanelPresentationOf`): trên máy tính có 3 chế độ — một khung (< 800), danh sách + chat (800–1159, panel là ngăn kéo phủ), 4 cột (≥ 1160).

`ChatShell` dựng lại nhánh máy tính với khung có key cố định để `ChatScreen` không bị dựng lại khi đổi chế độ. Thêm widget `SidePanelDrawer`. Xoá `isWideLayout`, thay ~40 chỗ theo bảng phân loại trong [contracts/layout-contract.md](contracts/layout-contract.md). Chỉ frontend.

## Technical Context

**Language/Version**: Dart 3.x / Flutter 3.11+

**Primary Dependencies**: flutter_riverpod, go_router (có sẵn; không thêm package)

**Storage**: N/A

**Testing**: `flutter test` (widget test + `debugDefaultTargetPlatformOverride`)

**Target Platform**: macOS, Windows, Linux, Web (máy tính) — thay đổi hành vi; Android/iOS — không đổi

**Project Type**: ứng dụng Flutter đa nền tảng

**Performance Goals**: kéo cửa sổ qua ngưỡng không dựng lại `ChatScreen`; ngăn kéo trượt ~200ms, 60fps

**Constraints**: không đổi UI Android/iOS; không route mới; không đổi backend

**Scale/Scope**: 1 file core, ~24 file feature, 1 widget mới, 3 file test mới

## Constitution Check

| Nguyên tắc | Đánh giá |
|---|---|
| I. Dễ đọc | Đạt — 3 hàm tên nói ý đồ thay 1 cờ mơ hồ; ngưỡng thành hằng có tên. |
| II. Module | Đạt — logic chọn bố cục ở `core/layout`; ngăn kéo thuộc `features/chat/widgets`; không có chiều phụ thuộc ngược. |
| III. Mở rộng | Đạt — không cấu hình backend; ngưỡng tập trung một chỗ. |
| IV. Không over-engineer | Đạt — không route/package mới; 2 enum chỉ để thay các `if` lồng; `SidePanelDrawer` là widget cụ thể, không generic hoá. |
| V. Bảo mật | Không liên quan. |
| VI. Test | Đạt — test bảng hành vi hàm core, test ngăn kéo, test shell theo nền tảng × độ rộng. Không chạm biên HTTP/DB. |
| VII. Tiếng Việt | Đạt — artifact + comment tiếng Việt. |

Không vi phạm → không cần Complexity Tracking. Re-check sau Phase 1: vẫn đạt.

## Project Structure

### Documentation (this feature)

```text
specs/035-responsive-desktop-layout/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/layout-contract.md
├── checklists/requirements.md
└── tasks.md            # /speckit-tasks
```

### Source Code

```text
chat_frontend/lib/
├── core/
│   ├── layout/responsive.dart          # Breakpoints, usesDesktopInteraction, usesMobileUi, PaneLayout, SidePanelPresentation
│   └── router.dart                     # usesMobileUi cho page/overlay
├── features/
│   ├── chat/
│   │   ├── chat_shell.dart             # nhánh máy tính 3 chế độ, khung có key, ngăn kéo, Esc
│   │   ├── chat_screen.dart            # usesMobileUi; Esc đóng ngăn kéo
│   │   ├── conversations_screen.dart
│   │   ├── info/conversation_info_state.dart   # closeSidePanels
│   │   ├── info/conversation_info_panel.dart
│   │   ├── info/conversation_board_view.dart
│   │   ├── my_documents/my_documents_identity.dart
│   │   ├── room/{create_room_screen,room_add_members_screen}.dart
│   │   ├── room/widgets/room_info_body.dart
│   │   └── widgets/
│   │       ├── side_panel_drawer.dart  # MỚI
│   │       ├── chat_panes_layout.dart  # MỚI — sắp khung theo PaneLayout
│   │       ├── chat_header.dart
│   │       ├── conversations_header.dart
│   │       ├── message_bubble.dart
│   │       ├── message_composer.dart
│   │       ├── selectable_message_text.dart
│   │       ├── media_viewer.dart
│   │       ├── nav_rail.dart
│   │       ├── poll_dialog_shell.dart
│   │       └── reaction_users_sheet.dart
│   ├── bookmarks/widgets/bookmark_list_view.dart
│   ├── forward/forward_screen.dart
│   ├── profile/settings_dialog.dart
│   └── share_receiver/share_receiver_screen.dart
chat_frontend/test/
├── core/layout/responsive_test.dart            # MỚI
├── features/chat/widgets/side_panel_drawer_test.dart   # MỚI
├── features/chat/widgets/chat_panes_layout_test.dart   # MỚI
├── core/router_test.dart                       # sửa nếu cần
└── features/chat/info/conversation_info_panel_reminder_test.dart  # sửa comment/tên
```

**Structure Decision**: giữ cấu trúc `core/` → `features/` hiện có; không tạo thư mục mới ngoài test `core/layout/`.

## Thứ tự triển khai

1. `responsive.dart` + test bảng hành vi (nền cho mọi bước sau). Tạm giữ `isWideLayout` làm alias để code còn biên dịch.
2. Thay các chỗ **tương tác** bằng `usesMobileUi` (Android/iOS không đổi vì cùng công thức).
3. `closeSidePanels` + `SidePanelDrawer` + test.
4. `ChatShell` nhánh máy tính 3 chế độ; `ChatHeader` dùng `sidePanelPresentationOf`; Esc; test shell.
5. Xoá `isWideLayout` + `infoPanelMinWidth`, sửa test cũ; `dart format`; chạy toàn bộ test, so baseline.

## Complexity Tracking

Không có.
