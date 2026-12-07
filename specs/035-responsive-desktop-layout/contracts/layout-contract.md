# UI contract — phân loại quyết định bố cục / tương tác

Mọi chỗ trước dùng `isWideLayout` được thay theo bảng dưới (FR-014). `wide` = `isWideLayout` cũ.

## Bố cục — `paneLayoutOf` / `sidePanelPresentationOf`

| File | Chỗ | Thay bằng |
|---|---|---|
| `features/chat/chat_shell.dart` | `_buildShell`: nhánh mobile, nav rail, số khung, panel | `paneLayoutOf` + `sidePanelPresentationOf` |
| `features/chat/chat_shell.dart` | `infoPanelMinWidth` | Xoá; dùng `sidePanelPresentationOf` |
| `features/chat/widgets/chat_header.dart` | `canSideBySide` (toggle info, danh sách thành viên, tìm kiếm, icon active) | `sidePanelPresentationOf != fullscreenRoute` |
| `features/chat/widgets/chat_header.dart` | nút quay lại nhánh thứ hai (`else if (!wide)`, hiện là code chết) | `paneLayoutOf == singlePane` — nút quay lại kiểu desktop |
| `core/router.dart` | `/conversations`: `WelcomePane` vs `ConversationsScreen` | `usesMobileUi` (shell máy tính tự chọn khung hiện) |
| `features/chat/info/conversation_info_panel.dart` | `_openStorageView` (đổi view vs push route) | `sidePanelPresentationOf != fullscreenRoute` |
| `features/profile/settings_dialog.dart` | 2 cột vs 1 cột | width ≥ `Breakpoints.dialogTwoColumnFrom` |

## Tương tác / điều hướng — `usesMobileUi`

| File | Chỗ |
|---|---|
| `core/router.dart` | `_buildPage` (NoTransition vs Cupertino); `/rooms/new`, `/rooms/:id/members/add`, `/forward`, `/share-receiver` (overlay vs page) |
| `features/chat/conversations_screen.dart` | bottom nav; `go` vs `push` khi mở hội thoại |
| `features/chat/chat_screen.dart` | `isMobileLayout` (status bar, header xanh, tìm kiếm inline, tab kho cá nhân); nền `isWide` |
| `features/chat/my_documents/my_documents_identity.dart` | `go` vs `push` |
| `features/bookmarks/widgets/bookmark_list_view.dart` | `go` vs `push` |
| `features/chat/widgets/nav_rail.dart` | bookmarks: đổi tab vs `push` |
| `features/chat/room/create_room_screen.dart` | hộp thoại vs màn toàn cửa sổ |
| `features/chat/room/room_add_members_screen.dart` | như trên |
| `features/forward/forward_screen.dart` | như trên |
| `features/share_receiver/share_receiver_screen.dart` | như trên |
| `features/chat/widgets/poll_dialog_shell.dart` | hộp thoại vs sheet |
| `features/chat/widgets/reaction_users_sheet.dart` | hộp thoại vs sheet |
| `features/chat/room/widgets/room_info_body.dart` | `isMobile` |
| `features/chat/info/conversation_info_panel.dart` | `isMobile` (header panel) |
| `features/chat/info/conversation_board_view.dart` | pop route khi mobile |
| `features/chat/widgets/chat_header.dart` | `isMobileLayout` (màu, avatar, cỡ chữ) |
| `features/chat/widgets/message_composer.dart` | `isMobileLayout`; lệnh `/gif` |
| `features/chat/widgets/selectable_message_text.dart` | `SelectionArea` |
| `features/chat/widgets/message_bubble.dart` | nút ❤️ nhanh |
| `features/chat/widgets/media_viewer.dart` | sidebar, mũi tên, nút bật sidebar, thanh dưới |
| `features/profile/settings_dialog.dart` | tab Phím tắt |

## Hành vi bắt buộc của `ChatShell` trên máy tính

| `PaneLayout` | Cột | Khung chat | Panel info/search khi mở |
|---|---|---|---|
| `singlePane` | NavRail + 1 khung | Danh sách nếu `atConversationsRoot` hoặc chưa có hội thoại; ngược lại khung chat | Ngăn kéo phủ khung chat |
| `listAndChat` | NavRail + danh sách + chat | luôn | Ngăn kéo phủ khung chat |
| `listChatAndSidePanel` | NavRail + danh sách + chat + panel | luôn | Cột 330px bên phải |

- Tab admin: NavRail + pane admin chiếm phần còn lại ở mọi chế độ.
- Khung chat luôn là con có `ValueKey('chat-pane')`, đứng đầu `Stack` → không bị dựng lại khi đổi chế độ.
- Ngăn kéo: scrim chỉ phủ khung chat; tap scrim / Esc / bấm lại nút → `closeSidePanels`.
