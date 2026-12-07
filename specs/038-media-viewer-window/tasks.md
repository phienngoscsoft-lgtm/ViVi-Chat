# Tasks: Trình xem ảnh/video trong cửa sổ riêng (desktop)

**Input**: Design documents from `specs/038-media-viewer-window/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/window-ipc.md, quickstart.md

**Tests**: Có — constitution VI yêu cầu test ở biên; biên của tính năng này là IPC (codec, host, remote actions) và hai chế độ trình bày của `MediaViewer`.

Đường dẫn tương đối theo `chat_frontend/`.

## Phase 1: Setup

- [X] T001 Thêm `desktop_multi_window: ^0.3.1` vào `pubspec.yaml`, chạy `flutter pub get`
- [X] T002 Tạo thư mục `lib/features/chat/media_window/` và `test/features/chat/media_window/`

---

## Phase 2: Foundational (chặn mọi user story)

- [X] T003 Tạo `lib/features/chat/media_window/media_window_protocol.dart`: tên kênh `app.novachat/media_viewer_window`, `enum MediaWindowMethod` (show, reactionsChanged, itemsRemoved, hide, dispose, ready, hidden, loadPage, toggleReaction, reactionUsers, deleteForMe, recall, freshUrl, share, viewOriginalMessage), khoá args, mã lỗi (`STALE_VIEWER_SESSION`, `ACTION_FAILED`, `STALE_ACCOUNT`), `mediaViewerWindowArguments` JSON và hàm `isMediaViewerWindowArguments(String)`
- [X] T004 Tạo `lib/features/chat/widgets/media_viewer_actions.dart`: `MediaViewerCapabilities`, abstract `MediaViewerActions` (capabilities, `Listenable reactions`, `ChatInteractionsState reactionState`, toggleReaction, reactionUsers, deleteForMe, recall, imageBytes/copyImage, share, viewOriginalMessage, loadPage), `MediaViewerPresentation` enum (overlay / standaloneWindow) với getter `closesOnBackgroundTap`, `dragToDismiss`, `showsCloseButton`
- [X] T005 Cài `InAppMediaViewerActions` trong `lib/features/chat/widgets/media_viewer_actions.dart` bằng đúng logic hiện có (ChatInteractionsNotifier, `copyAttachmentImage`, `context.push('/forward')`, `onViewOriginalMessage`, loader trang kho) — nhận `ProviderContainer` + `GoRouter`/context thay vì đọc lúc build
- [X] T006 Refactor `lib/features/chat/widgets/media_viewer.dart`: nhận `actions` + `presentation` + `onClose`; bỏ `ProviderScope.containerOf`, `ref.watch(chatInteractionsProvider)`, `context.push`; `_ViewerReactions` → `ListenableBuilder`; bấm nền/kéo dọc/nút đóng header theo presentation; `MediaViewer.open/openGallery` dựng `InAppMediaViewerActions` + overlay (hành vi cũ không đổi)
- [X] T007 [P] Widget test `test/features/chat/widgets/media_viewer_presentation_test.dart`: overlay — bấm nền đóng; standaloneWindow — bấm nền/kéo dọc không đóng, Esc gọi onClose, header không có nút đóng; hành động gọi đúng `MediaViewerActions` giả

**Checkpoint**: Web/mobile/desktop vẫn chạy lớp phủ như cũ qua `MediaViewerActions`.

---

## Phase 3: User Story 1 — Xem ảnh trong cửa sổ riêng, tắt bằng X của cửa sổ (P1) 🎯 MVP

**Goal**: Bấm ảnh trên desktop → cửa sổ riêng; X chỉ đóng cửa sổ đó.

**Independent Test**: quickstart bước 1, 2, 14, 15.

- [X] T008 [P] [US1] Tạo `lib/features/chat/media_window/media_viewer_session.dart` (MediaViewerSession theo data-model)
- [X] T009 [P] [US1] Tạo `lib/features/chat/media_window/media_window_codec.dart`: MediaGalleryItem/MediaViewerSession/MediaGalleryPage/ReactionUser ↔ Map (ts qua epoch ms UTC)
- [X] T010 [P] [US1] Test `test/features/chat/media_window/media_window_codec_test.dart`: round-trip đủ trường, avatar null, item single (senderId rỗng), session thiếu items → lỗi
- [X] T011 [US1] Tạo `lib/features/chat/media_window/media_viewer_window_app.dart`: `runMediaViewerWindow(WindowController)` — window_manager (preventClose, min 640×480, mặc định 1100×760, căn theo `anchorBounds`), cache riêng `mediaViewerWindowCache` gán vào `CachedNetworkImageProvider.defaultCacheManager`, MaterialApp (AppTheme + l10n), `ValueNotifier<MediaViewerSession?>`, `KeyedSubtree(sessionId)`, xử lý `show/hide/dispose`, `onWindowClose`/Esc → xoá phiên + hide + báo `hidden`; gửi `ready` khi handler sẵn sàng. KHÔNG gọi `windowManager.destroy()`
- [X] T012 [US1] Tạo `lib/features/chat/media_window/remote_media_viewer_actions.dart`: mỗi hành động = `invokeMethod` kèm sessionId; ánh xạ `ACTION_FAILED` → toast `"<hành động> lỗi: <message>"`, `STALE_*` → im lặng
- [X] T013 [US1] Tạo `lib/features/chat/media_window/media_viewer_window_host.dart`: máy trạng thái none/creating/visible/hidden, `open(session, origin)`, `hideWithMainWindow()`, xử lý method từ cửa sổ phụ bằng `InAppMediaViewerActions` của origin, kiểm sessionId, `onWindowsChanged` → none; provider `mediaViewerWindowHostProvider`
- [X] T014 [US1] Tạo `lib/features/chat/widgets/media_viewer_launcher.dart`: `openMediaViewer(...)`/`openMediaViewerSingle(...)` — desktop → host.open, còn lại/ lỗi → `MediaViewer.openGallery/open` (FR-011, FR-012)
- [X] T015 [US1] Sửa `lib/main.dart`: trên desktop gọi `WindowController.fromCurrentEngine()` đầu `main()`; nếu là cửa sổ ảnh → `runMediaViewerWindow` và return trước mọi khởi tạo khác
- [X] T016 [US1] Sửa `lib/app.dart` `onWindowClose`: trước khi ẩn cửa sổ chính gọi `host.hideWithMainWindow()`
- [X] T017 [US1] Chuyển nơi mở sang launcher: `lib/features/chat/chat_screen.dart` (`_openImageGallery`), `lib/features/chat/info/media_item_viewer.dart`, `lib/features/chat/widgets/message_bubble_image.dart`, `lib/features/chat/widgets/message_bubble_video.dart` (desktop)
- [X] T018 [P] [US1] Runner Windows `windows/runner/flutter_window.cpp`: `DesktopMultiWindowSetWindowCreatedCallback` đăng ký plugin chọn lọc (research QĐ-4)
- [X] T019 [P] [US1] Runner macOS `macos/Runner/MainFlutterWindow.swift`: `FlutterMultiWindowPlugin.setOnWindowCreatedCallback` đăng ký plugin chọn lọc + `disableCursorRects` cho cửa sổ phụ
- [X] T020 [P] [US1] Runner Linux `linux/runner/my_application.cc`: `desktop_multi_window_plugin_set_window_created_callback` đăng ký plugin chọn lọc

**Checkpoint**: MVP — cửa sổ riêng mở/đóng đúng.

---

## Phase 4: User Story 2 — Một cửa sổ duy nhất, mở ảnh khác thì thay nội dung (P1)

**Independent Test**: quickstart bước 3–6, 13.

- [X] T021 [US2] Host: hàng đợi "mới nhất thắng" khi `creating`; khi visible/hidden gửi `show` + `WindowController.show()`; cửa sổ phụ `restore()` nếu thu nhỏ + `focus()` — trong `media_viewer_window_host.dart` và `media_viewer_window_app.dart`
- [X] T022 [US2] Test `test/features/chat/media_window/media_viewer_window_host_test.dart`: 5 lần open dồn khi creating → gửi 1 `show` với phiên cuối; open khi hidden → không tạo cửa sổ mới; `hidden` từ phụ → origin bị bỏ; method với sessionId cũ → `STALE_VIEWER_SESSION`; cửa sổ mất (`onWindowsChanged`) → open kế tạo lại. Host nhận `WindowGateway` giả (bọc create/invoke/show) để test không cần plugin

---

## Phase 5: User Story 3 — Giữ đủ chức năng (P2)

**Independent Test**: quickstart bước 7–12, 18.

- [X] T023 [US3] Host đồng bộ cảm xúc/xoá: `container.listen(chatInteractionsProvider(channel))` → `reactionsChanged` + `itemsRemoved` (locallyDeletedIds mới); huỷ listen khi đổi phiên/ẩn — `media_viewer_window_host.dart`
- [X] T024 [US3] Host xử lý `viewOriginalMessage` (hiện + focus cửa sổ chính, `highlightedMessageIdProvider`, `router.go('/chat/$peerId')`) và `share` (hiện cửa sổ chính, `router.push('/forward')`) — `media_viewer_window_host.dart`
- [X] T025 [US3] Cửa sổ phụ: `RemoteMediaViewerActions.reactions` cập nhật từ `reactionsChanged`; `itemsRemoved` gỡ item (hết ảnh → ẩn); copy ảnh = bytes từ cache riêng hoặc tải lại bằng `freshUrl`
- [X] T026 [US3] `chat_screen.dart`: khi nhận sự kiện thu hồi tin → `host.dropItem(messageId)` (chỉ desktop)
- [X] T027 [P] [US3] Test `test/features/chat/media_window/remote_media_viewer_actions_test.dart`: mỗi hành động gửi đúng method + args; `ACTION_FAILED` ném lỗi mang message thân thiện; `STALE_VIEWER_SESSION` không ném ra UI

---

## Phase 6: User Story 4 — Đóng khi phiên kết thúc (P2)

**Independent Test**: quickstart bước 16–17.

- [X] T028 [US4] `mediaViewerWindowHostProvider` watch `currentAccountIdProvider`; `onDispose` → gửi `dispose` (cửa sổ phụ tắt preventClose rồi `close()`), bỏ tham chiếu — `media_viewer_window_host.dart`
- [X] T029 [US4] Test trong `media_viewer_window_host_test.dart`: đổi account id → gửi `dispose`, trạng thái none

---

## Phase 7: User Story 5 — Web/mobile giữ nguyên (P3)

- [X] T030 [US5] Kiểm launcher: `kIsWeb`/Android/iOS luôn lớp phủ; `main.dart` không gọi `desktop_multi_window` ngoài desktop

---

## Phase 8: Polish

- [X] T031 `dart format` các file đụng tới; `flutter analyze` sạch trên file mới/sửa
- [X] T032 `flutter test` — so danh sách đỏ với baseline (memory: test FE đỏ sẵn ~74–77) bằng worktree tại HEAD
- [X] T033 `flutter build macos` (và Windows nếu có máy) để xác nhận runner biên dịch — macOS ✓; Windows/Linux chưa build (không có máy)
- [X] T034 Cập nhật `docs-app-chat/dev-guide.md` (mục desktop: cửa sổ ảnh riêng, bẫy `destroy()`, danh sách plugin cửa sổ phụ)

## Dependencies

- Phase 2 chặn mọi story. US1 chặn US2–US4 (cùng host/app cửa sổ phụ). US5 độc lập sau Phase 2.
- T011 ↔ T012 ↔ T013 cùng hợp đồng `contracts/window-ipc.md`; làm T013 trước T021/T023/T024/T028.

## Parallel

- T007, T008, T009, T010 song song sau T006.
- T018, T019, T020 (3 runner) song song.
- T022, T027 song song khi host/remote actions xong.

## Implementation Strategy

MVP = Phase 1–3 (mở/đóng cửa sổ riêng). Tiếp US2 (một cửa sổ) vì là yêu cầu chốt của khách, rồi US3/US4, cuối cùng polish.
