# Implementation Plan: Trình xem ảnh/video trong cửa sổ riêng (desktop)

**Branch**: `038-media-viewer-window` | **Date**: 2026-09-28 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/038-media-viewer-window/spec.md`

## Summary

Trên Windows/macOS/Linux, trình xem ảnh/video chuyển từ lớp phủ trong cửa sổ chính sang **một** cửa sổ hệ điều hành riêng, tạo bằng `desktop_multi_window` 0.3.1. Cửa sổ phụ là khung nhìn mỏng: không token, không API, không Riverpod của app. Nó nhận "phiên xem ảnh" qua `WindowMethodChannel` và chuyển mọi hành động về cửa sổ chính, nơi `MediaViewerWindowHost` thực thi bằng đúng `InAppMediaViewerActions` mà lớp phủ cũ dùng. Bấm X chỉ **ẩn** cửa sổ phụ (giữ ấm để lần sau mở < 0,5 s); đổi tài khoản thì huỷ thật. Web/mobile không đổi. Không đụng backend.

## Technical Context

**Language/Version**: Dart 3.11 / Flutter 3.41 (frontend). C++ (runner Windows/Linux), Swift (runner macOS) cho phần đăng ký plugin.

**Primary Dependencies**: thêm `desktop_multi_window: ^0.3.1`. Dùng lại `window_manager ^0.5.1`, `cached_network_image`, `flutter_cache_manager`, `video_player`/`video_player_win`, `chewie`, `pasteboard`, `go_router`, `flutter_riverpod`.

**Storage**: N/A. Cache ảnh riêng `mediaViewerWindowCache` cho engine phụ (research QĐ-5).

**Testing**: `flutter test` + `mocktail`. Unit test cho codec phiên, host (IPC giả lập), `RemoteMediaViewerActions`, widget test `MediaViewer` ở hai chế độ trình bày. Kiểm tay theo [quickstart.md](quickstart.md) trên Windows + macOS.

**Target Platform**: Windows 10+, macOS 11+, Linux (GTK) desktop. Web/Android/iOS giữ nguyên.

**Project Type**: ứng dụng Flutter đa nền tảng (chỉ `chat_frontend`).

**Performance Goals**: Mở ảnh khi cửa sổ phụ đã ấm < 0,5 s; lần đầu < 1,5 s (SC-003).

**Constraints**:
- Không bao giờ gọi `windowManager.destroy()` trong engine phụ (thoát cả app — research QĐ-3).
- Không đăng ký plugin có trạng thái toàn cục (thông báo, khay, WebRTC) cho engine phụ (QĐ-4).
- Engine phụ không chạm `DefaultCacheManager` (QĐ-5).
- Không token nào qua IPC (FR-010).

**Scale/Scope**: 1 cửa sổ phụ. Khoảng 6 file Dart mới, 5 file Dart sửa, 3 runner native sửa.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Nguyên tắc | Trạng thái | Ghi chú |
|---|---|---|
| **I. Dễ đọc** | PASS | Tên theo ý đồ: `MediaViewerWindowHost.open`, `RemoteMediaViewerActions`, `MediaViewerPresentation.standaloneWindow`. Tên method IPC là hằng/enum trong protocol, không chuỗi rời. |
| **II. Module theo nghiệp vụ** | PASS | Sub-package `features/chat/media_window/` tự chứa host, app cửa sổ phụ, protocol, codec, remote actions. Hướng phụ thuộc: `media_window → chat/widgets(media_viewer) → data/services/core`. Không có chiều ngược: `media_viewer.dart` không import `media_window`. Nơi mở ảnh gọi `openMediaViewer()` (launcher) — điểm rẽ duy nhất. |
| **III. Dễ mở rộng** | PASS | `MediaViewerActions` là biên: thêm cách trình bày khác chỉ cần impl mới. Hằng kích thước cửa sổ, tên kênh, tên cache đặt tên rõ. |
| **IV. Không over-engineer** | PASS | `MediaViewerActions` có đúng 2 impl thật (in-app, remote). Không làm nhiều cửa sổ, không nhớ vị trí qua các lần khởi động. |
| **V. Bảo mật** | PASS | Engine phụ không có token; huỷ khi đổi tài khoản (FR-009/010). Lỗi qua IPC chỉ mang câu thân thiện. |
| **VI. Test ở biên** | PASS | Biên ở đây là IPC: test codec round-trip, host xử lý từng method + phiên cũ (`STALE_VIEWER_SESSION`), remote actions ánh xạ lỗi. Không có endpoint backend mới. |
| **VII. Vietnamese-first** | PASS | Spec, toast, comment tiếng Việt. |

**Re-check sau Phase 1**: PASS. Abstraction duy nhất thêm vào (`MediaViewerActions`) đã biện minh ở QĐ-6.

## Project Structure

### Documentation (this feature)

```text
specs/038-media-viewer-window/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/window-ipc.md
├── checklists/requirements.md
└── tasks.md
```

### Source Code

```text
chat_frontend/
├── pubspec.yaml                                   # + desktop_multi_window ^0.3.1
├── lib/
│   ├── main.dart                                  # phân nhánh engine phụ sớm (QĐ-11)
│   ├── app.dart                                   # onWindowClose → host.hideWithMainWindow()
│   └── features/chat/
│       ├── chat_screen.dart                       # _openImageGallery → openMediaViewer; thu hồi → host.dropItem
│       ├── info/media_item_viewer.dart            # → openMediaViewer
│       ├── widgets/
│       │   ├── media_viewer.dart                  # nhận MediaViewerActions + MediaViewerPresentation
│       │   ├── media_gallery_models.dart          # MỚI: tách MediaGalleryItem/Page/Reactions khỏi media_viewer.dart (re-export)
│       │   ├── media_viewer_actions.dart          # MỚI: abstract MediaViewerActions + Capabilities + Presentation
│       │   ├── in_app_media_viewer_actions.dart   # MỚI: bản chạy trong cửa sổ chính
│       │   ├── message_bubble_image.dart          # → openMediaViewer (single)
│       │   └── message_bubble_video.dart          # desktop → openMediaViewer (single video)
│       └── media_window/                          # MỚI — xoá cả thư mục là gỡ tính năng
│           ├── media_window_protocol.dart         # tên kênh, enum method, khoá args, mã lỗi
│           ├── media_window_codec.dart            # MediaViewerSession + item ↔ Map
│           ├── media_viewer_session.dart          # model phiên
│           ├── media_viewer_open_request.dart     # yêu cầu mở (chung cho lớp phủ và cửa sổ)
│           ├── media_viewer_launcher.dart         # openMediaViewer() — desktop→cửa sổ, còn lại/lỗi→lớp phủ
│           ├── media_window_platform.dart         # cổng tới plugin (giả được trong test)
│           ├── viewer_window_placement.dart       # vị trí lần đầu, kẹp trong màn hình
│           ├── media_viewer_window_host.dart      # phía cửa sổ chính + provider
│           ├── remote_media_viewer_actions.dart   # phía cửa sổ phụ
│           └── media_viewer_window_app.dart       # runMediaViewerWindow + widget gốc cửa sổ phụ
├── windows/runner/flutter_window.cpp              # callback đăng ký plugin chọn lọc
├── macos/Runner/MainFlutterWindow.swift           # như trên + disableCursorRects
├── linux/runner/my_application.cc                 # như trên
└── test/features/chat/media_window/               # codec, host, remote actions
    └── ../widgets/media_viewer_presentation_test.dart
```

**Structure Decision**: Sub-package `features/chat/media_window/` vì cửa sổ ảnh là một phần của tính năng chat (dùng lại `MediaViewer`, `chatInteractionsProvider`), nhưng tách thư mục để gỡ được trọn gói. `media_window/media_viewer_launcher.dart` là chỗ duy nhất biết cả hai cách trình bày.

## Thiết kế chính

### Luồng mở ảnh

```text
bấm ảnh ─▶ openMediaViewer(context, request)
             ├─ web/mobile ─▶ MediaViewer lớp phủ (InAppMediaViewerActions, presentation: overlay)
             └─ desktop ─▶ host.open(session, origin)
                             ├─ none     ─▶ WindowController.create(hidden) → đợi `ready` → `show(session)`
                             ├─ creating ─▶ ghi đè pendingSession
                             └─ visible/hidden ─▶ invoke `show(session)`
                             (create/invoke lỗi ─▶ fallback lớp phủ, FR-011)
```

### Cửa sổ phụ

`runMediaViewerWindow`: `windowManager.ensureInitialized()` → `setPreventClose(true)`, `setMinimumSize(640×480)`, lần đầu phủ kín vùng làm việc của màn hình chứa cửa sổ chính (host gửi `anchorBounds` trong `show` lần đầu — cửa sổ phụ chọn màn hình chứa tâm đó; macOS đặt khung = vùng làm việc, Windows/Linux đặt cỡ thường quanh cửa sổ chính rồi `maximize()` vì viền co giãn vô hình của Windows). `CachedNetworkImageProvider.defaultCacheManager = mediaViewerWindowCache`. `MaterialApp` (theme + l10n của app, không router) → `ValueListenableBuilder<MediaViewerSession?>` → `KeyedSubtree(ValueKey(sessionId), MediaViewer(... presentation: standaloneWindow, actions: RemoteMediaViewerActions))`. Đổi phiên = State mới → video cũ dispose (FR-005). `onWindowClose`/Esc → `session = null` + `hide()` + báo `hidden`.

### MediaViewer sau refactor

- Thay `ProviderScope.containerOf`, `ref.watch(chatInteractionsProvider)`, `context.push('/forward')`, `copyAttachmentImage` bằng `widget.actions`.
- `_ViewerReactions` chuyển từ `ConsumerWidget` sang `ListenableBuilder(actions.reactions)`.
- `presentation.closesOnBackgroundTap` / `.dragToDismiss` / `.showsCloseButton` đọc từ enum; `onClose` do launcher/app cửa sổ phụ cấp.
- Các API tĩnh `MediaViewer.open/openGallery` giữ làm lối vào lớp phủ (launcher gọi chúng), để diff nơi khác nhỏ.

## Complexity Tracking

| Điểm phức tạp | Vì sao cần | Phương án đơn giản hơn bị loại vì |
|---|---|---|
| Đăng ký plugin chọn lọc ở 3 runner | Đăng ký hết phá thông báo/khay/WebRTC của cửa sổ chính | Đăng ký toàn bộ theo README: macOS mất delegate thông báo |
| Giữ ấm cửa sổ phụ (ẩn thay vì huỷ) | SC-003 < 0,5 s cho lần mở sau | Huỷ mỗi lần đóng: mỗi lần mở chờ 0,5–1,5 s khởi động engine |
