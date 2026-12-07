# Tasks: Bố cục co giãn kiểu Zalo PC khi thu nhỏ cửa sổ desktop

**Input**: `specs/035-responsive-desktop-layout/` — plan.md, spec.md, research.md, data-model.md, contracts/layout-contract.md, quickstart.md

**Tests**: có (constitution VI + research R9).

Mọi đường dẫn tương đối với `chat_frontend/`.

## Phase 1: Setup

- [X] T001 Ghi baseline số test đỏ: chạy `flutter test` và lưu tóm tắt vào scratchpad để so sánh cuối (kỳ vọng ~77 đỏ sẵn)

## Phase 2: Foundational

- [X] T002 Thêm `Breakpoints` mới (`touchWide`, `touchSidePanel`, `desktopSinglePaneBelow`, `desktopSidePanelFrom`, `dialogTwoColumnFrom`), getter `usesDesktopInteraction`, `usesMobileUi(context)`, `enum PaneLayout`, `paneLayoutOf(context)`, `enum SidePanelPresentation`, `sidePanelPresentationOf(context)` trong lib/core/layout/responsive.dart; tạm giữ `isWideLayout` với công thức cũ (`width >= touchWide`) để code còn biên dịch trong lúc thay dần
- [X] T003 [P] Test bảng hành vi nền tảng × độ rộng cho 3 hàm trong test/core/layout/responsive_test.dart (macOS/windows/linux/android/iOS × 360/600/800/950/1100/1200)
- [X] T004 [P] Thêm `closeSidePanels(WidgetRef ref)` trả `bool` trong lib/features/chat/info/conversation_info_state.dart

## Phase 3: US1 — Cửa sổ hẹp vẫn thao tác kiểu máy tính (P1)

**Goal**: mọi quyết định tương tác dùng `usesMobileUi`. **Independent test**: macOS 600px — hover action, bôi đen, hộp thoại cảm xúc; Android không đổi.

- [X] T005 [P] [US1] Thay `isWideLayout` bằng `usesMobileUi` trong lib/core/router.dart (`_buildPage`, `/conversations`, `/rooms/new`, `/rooms/:roomId/members/add`, `/forward`, `/share-receiver`)
- [X] T006 [P] [US1] lib/features/chat/conversations_screen.dart: bottom nav và `go`/`push`
- [X] T007 [P] [US1] lib/features/chat/chat_screen.dart: `isMobileLayout`, nền `isWide`
- [X] T008 [P] [US1] lib/features/chat/my_documents/my_documents_identity.dart, lib/features/bookmarks/widgets/bookmark_list_view.dart, lib/features/chat/widgets/nav_rail.dart: `go`/`push`/đổi tab
- [X] T009 [P] [US1] lib/features/chat/room/create_room_screen.dart, lib/features/chat/room/room_add_members_screen.dart, lib/features/forward/forward_screen.dart, lib/features/share_receiver/share_receiver_screen.dart: hộp thoại vs màn toàn cửa sổ
- [X] T010 [P] [US1] lib/features/chat/widgets/poll_dialog_shell.dart, lib/features/chat/widgets/reaction_users_sheet.dart: hộp thoại vs sheet
- [X] T011 [P] [US1] lib/features/chat/room/widgets/room_info_body.dart, lib/features/chat/info/conversation_info_panel.dart (`isMobile`), lib/features/chat/info/conversation_board_view.dart
- [X] T012 [P] [US1] lib/features/chat/widgets/message_composer.dart (`isMobileLayout`, lệnh `/gif`), lib/features/chat/widgets/selectable_message_text.dart, lib/features/chat/widgets/message_bubble.dart
- [X] T013 [P] [US1] lib/features/chat/widgets/media_viewer.dart (sidebar, mũi tên, toggle, thanh dưới), lib/features/chat/widgets/conversations_header.dart
- [X] T014 [P] [US1] lib/features/profile/settings_dialog.dart: 2 cột theo `Breakpoints.dialogTwoColumnFrom`, tab Phím tắt theo `usesMobileUi`
- [X] T015 [US1] lib/features/chat/widgets/chat_header.dart: `isMobileLayout` → `usesMobileUi`; `canSideBySide` → `sidePanelPresentationOf != fullscreenRoute`; nhánh nút quay lại thứ hai → `paneLayoutOf == singlePane`

## Phase 4: US2 — Một khung danh sách ↔ chat (P1)

**Goal**: `ChatShell` máy tính luôn có NavRail; < 800 hiện một khung. **Independent test**: macOS 600px mở/quay lại hội thoại, kéo rộng giữ tin gõ dở.

- [X] T016 [US2] Viết lại `_buildShell` trong lib/features/chat/chat_shell.dart: nhánh `PaneLayout.mobile` giữ nguyên; nhánh máy tính dựng `Row` [NavRail, KeyedSubtree('list')?, Expanded(Stack[KeyedSubtree('chat-pane')])] theo contract; tab admin chiếm phần còn lại; tách hàm con ≤ 30 dòng
- [X] T017 [US2] Test widget trong test/features/chat/widgets/chat_panes_layout_test.dart (layout tách thành `ChatPanesLayout` để test không cần dựng toàn bộ provider): macOS 600px có NavRail + một khung (danh sách khi atConversationsRoot, chat khi có hội thoại); 900px có danh sách + chat; đổi 900→600→900 giữ nguyên `State` của khung chat (dùng child stateful giả)

## Phase 5: US3 — Ngăn kéo panel (P2)

**Goal**: 800–1159 và < 800 panel là ngăn kéo; ≥ 1160 nằm cạnh. **Independent test**: macOS 1000px mở/đóng thông tin bằng nút, scrim, Esc.

- [X] T018 [P] [US3] Tạo lib/features/chat/widgets/side_panel_drawer.dart: scrim chỉ phủ vùng cha, bấm scrim gọi `onDismiss`, panel neo phải rộng `min(panelWidth, 90% vùng)`, trượt vào ~200ms
- [X] T019 [P] [US3] Test test/features/chat/widgets/side_panel_drawer_test.dart: tap scrim gọi onDismiss; tap trong panel không gọi; độ rộng panel bị kẹp ở vùng hẹp
- [X] T020 [US3] lib/features/chat/chat_shell.dart: chèn `SidePanelDrawer` vào `Stack` khung chat khi `drawer` + info/search mở; cột 330px khi `sideBySide`; `CallbackShortcuts` Esc → `closeSidePanels`; xoá `infoPanelMinWidth`
- [X] T021 [US3] lib/features/chat/chat_screen.dart: binding Esc sẵn có gọi thêm `closeSidePanels` khi `sidePanelPresentationOf == drawer` và tìm kiếm không mở
- [X] T022 [US3] lib/features/chat/info/conversation_info_panel.dart: `_openStorageView` dùng `sidePanelPresentationOf != fullscreenRoute`
- [X] T023 [US3] Bổ sung test ngăn kéo vào test/features/chat/widgets/chat_panes_layout_test.dart (layout tách thành `ChatPanesLayout` để test không cần dựng toàn bộ provider): macOS 1000px info mở → có scrim + panel phủ; 1300px → cột cạnh, không scrim; tap scrim đóng

## Phase 6: Polish

- [X] T024 Xoá `isWideLayout` và `Breakpoints.wide` trong lib/core/layout/responsive.dart; sửa mọi chỗ còn sót (compiler), gồm test/features/chat/info/conversation_info_panel_reminder_test.dart và test/core/router_test.dart
- [X] T025 Cập nhật doc comment đầu lib/features/chat/chat_shell.dart và lib/features/chat/widgets/chat_header.dart theo bố cục mới
- [X] T026 `dart format lib test`, `flutter analyze` các file đụng tới
- [X] T027 Chạy `flutter test`, so với baseline T001 — không tăng số đỏ
- [X] T028 Cập nhật docs-app-chat/dev-guide.md (mục responsive) nếu có nhắc `isWideLayout`

## Dependencies

- T002 → mọi task sau. T004 → T020/T021.
- US1 (T005–T015) độc lập với US2/US3 về file, trừ T015 cần T002.
- US2 T016 → T017, T020 (cùng file chat_shell).
- US3 T018 → T020 → T023.
- T024 cuối cùng (sau khi mọi chỗ đã thay).

## Parallel

- Sau T002: T003, T004, T005–T014 song song (khác file).
- T018 + T019 song song với T016.

## Implementation Strategy

MVP = Phase 2 + US1 + US2 (hai story P1): máy tính hẹp không còn thành giao diện điện thoại. US3 thêm ngăn kéo. Polish dọn tên cũ.
