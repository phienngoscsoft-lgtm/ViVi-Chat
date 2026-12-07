# Research: Trình xem ảnh/video trong cửa sổ riêng (desktop)

Ngày: 2026-09-28. Mọi quyết định dưới đây đã được kiểm chứng trên mã nguồn thật của gói (tải về, đọc trực tiếp) và mã của app.

## QĐ-1 — Cơ chế tạo cửa sổ thứ hai: `desktop_multi_window` 0.3.1

**Decision**: Dùng `desktop_multi_window: ^0.3.1` (MixinNetwork, bản viết lại 0.3.0, phát hành 2026-08-26). API: `WindowController.create(WindowConfiguration(arguments, hiddenAtLaunch))`, `WindowController.fromCurrentEngine()`, `onWindowsChanged`, `WindowMethodChannel` (hai chiều giữa hai engine).

**Rationale**:
- Hỗ trợ Windows, macOS, Linux, cùng tác giả và cùng mô hình với `window_manager` mà app đang dùng.
- Mỗi cửa sổ phụ có engine Flutter riêng, runner native gọi callback cho phép **chọn** plugin đăng ký cho engine đó (xem QĐ-4).
- `window_manager` 0.5.x đã sửa lỗi crash khi dùng đa engine trên Windows (changelog 0.5.0, #546); plugin tự gắn vào cửa sổ gốc của **view của engine đăng ký nó** (`GetAncestor(registrar->GetView()->GetNativeWindow(), GA_ROOT)` trên Windows, `registrar.view?.window` trên macOS). Vậy trong engine phụ, `windowManager` điều khiển đúng cửa sổ phụ.
- Cửa sổ phụ trên Windows tự lấy icon từ file exe (`ExtractIcon`) → đúng FR-013 không cần làm gì thêm.

**Alternatives considered**:
- *Multi-window API thử nghiệm của Flutter 3.41* (`RegularWindowController`): còn sau cờ thử nghiệm, chưa có Linux — loại.
- *Chạy tiến trình thứ hai* (exe với tham số riêng): va với `single_instance` của runner Windows (tiến trình mới tự thoát và kích hoạt cửa sổ cũ), phải tự dựng IPC socket, khởi động chậm hơn — loại.
- *Giữ lớp phủ trong app, chặn nút X* (phương án B đã trình bày): khách hàng từ chối — loại.

## QĐ-2 — Cửa sổ phụ là "khung nhìn mỏng", mọi tác dụng phụ chạy ở cửa sổ chính

**Decision**: Engine phụ KHÔNG có token, KHÔNG gọi API, KHÔNG kết nối Centrifugo, KHÔNG dùng Riverpod của app. Nó chỉ hiển thị phiên xem ảnh nhận qua IPC và chuyển mọi hành động (thả cảm xúc, xoá, thu hồi, nạp thêm ảnh, xin link mới, chia sẻ, xem tin gốc, xem danh sách người thả) về cửa sổ chính qua `WindowMethodChannel`.

**Rationale**:
- FR-010: không có thông tin đăng nhập nào rời cửa sổ chính; đăng xuất là cửa sổ phụ tự vô dụng.
- Không nhân bản auth/refresh-token/realtime sang engine thứ hai (tránh hai nơi cùng refresh token và đá nhau).
- Cảm xúc/thu hồi/xoá đi qua **đúng** `ChatInteractionsNotifier` như trình xem cũ → khung chat cập nhật ngay, không có nguồn sự thật thứ hai (FR-007).

**Alternatives considered**: Truyền JWT sang cửa sổ phụ và dựng lại repository ở đó — nhân bản logic, rủi ro lộ token, xung đột refresh — loại.

## QĐ-3 — "Một cửa sổ duy nhất" và giữ ấm: bấm X là **ẩn**, không huỷ

**Decision**:
- Cửa sổ chính giữ tham chiếu `WindowController` duy nhất. Mở ảnh: chưa có → `create`; đã có → gửi phiên mới qua IPC rồi `show` + focus.
- Trong engine phụ `windowManager.setPreventClose(true)`; sự kiện đóng (X, Esc) → xoá nội dung (dừng video), `windowManager.hide()`, báo cửa sổ chính `hidden`.
- Huỷ thật chỉ khi phiên đăng nhập kết thúc (QĐ-7): tắt preventClose rồi `windowManager.close()`; `onWindowsChanged` báo cửa sổ đã mất → cửa sổ chính bỏ tham chiếu.
- Có hàng đợi "yêu cầu mở mới nhất thắng": trong lúc đang tạo/đợi cửa sổ phụ sẵn sàng, các lần bấm tiếp theo chỉ ghi đè phiên chờ gửi (US2 kịch bản 4).

**Rationale**: Tạo engine mới tốn ~0,5–1,5 s. Giữ ấm cho phép lần mở sau < 0,5 s (SC-003) — giống cảm giác Zalo. Đổi lại cửa sổ ẩn giữ ~60–100 MB RAM sau lần mở đầu; chấp nhận được trên máy văn phòng, và bằng 0 nếu người dùng không bao giờ mở ảnh.

**Bẫy đã xác minh — KHÔNG BAO GIỜ gọi `windowManager.destroy()` trong engine phụ**: trên Windows nó là `PostQuitMessage(0)`, trên macOS là `NSApp.terminate(nil)` → thoát **cả app**. Chỉ dùng `close()` (WM_CLOSE / `performClose`) sau khi tắt preventClose; plugin `desktop_multi_window` xử lý `WM_DESTROY` của cửa sổ phụ với `quit_on_close_ = false`.

**Bẫy đã gặp khi kiểm tay (2026-09-28) — ẩn cửa sổ đang toàn màn hình trên macOS**: người dùng bấm nút xanh (toàn màn hình) rồi bấm X → `orderOut` ẩn cửa sổ nhưng Space toàn màn hình của nó ở lại → màn hình đen. Cách sửa: trước khi ẩn/huỷ, `setFullScreen(false)` rồi đợi sự kiện `leave-full-screen` (tối đa 2 s) mới ẩn.

**Alternatives considered**: Huỷ cửa sổ mỗi lần bấm X — đơn giản hơn nhưng lần nào mở cũng chờ khởi động engine — loại.

## QĐ-4 — Đăng ký plugin chọn lọc cho engine phụ

**Decision**: Không gọi `RegisterPlugins`/`RegisterGeneratedPlugins`/`fl_register_plugins` toàn bộ cho cửa sổ phụ. Mỗi runner có hàm `RegisterMediaViewerWindowPlugins` chỉ đăng ký:

| Nền tảng | Plugin |
|---|---|
| Windows | desktop_multi_window, window_manager, screen_retriever_windows, video_player_win, pasteboard, url_launcher_windows |
| macOS | desktop_multi_window, window_manager, screen_retriever_macos, video_player_avfoundation, pasteboard, file_picker, file_selector_macos, sqflite_darwin, url_launcher_macos |
| Linux | desktop_multi_window, window_manager, screen_retriever_linux, pasteboard, file_selector_linux, url_launcher_linux |

**Rationale**: Nhiều plugin có trạng thái toàn cục theo tiến trình và sẽ hỏng nếu đăng ký lần hai: `flutter_local_notifications`/`firebase_messaging` trên macOS giành `UNUserNotificationCenter.delegate` (mất chuông/tap thông báo ở cửa sổ chính), `system_tray` (khay thứ hai), `flutter_webrtc`/`livekit_client` (factory WebRTC toàn cục đang phục vụ cuộc gọi), `CommunicationNotificationHandler`. Plugin thuần Dart/FFI (`path_provider_windows`, `file_picker` Windows/Linux) tự chạy không cần đăng ký.

**Alternatives considered**: Đăng ký tất cả như README gợi ý — rủi ro phá thông báo và cuộc gọi đang chạy — loại.

## QĐ-5 — Cache ảnh riêng cho engine phụ

**Decision**: Trong entry của cửa sổ phụ đặt `CachedNetworkImageProvider.defaultCacheManager = CacheManager(Config('mediaViewerWindowCache'))` (trường static của `cached_network_image` 3.4.1). Engine phụ không chạm `DefaultCacheManager()`.

**Rationale**: `flutter_cache_manager` trên Windows/Linux dùng `JsonCacheInfoRepository` — mỗi engine đọc cả file JSON vào RAM rồi ghi đè nguyên file; hai engine cùng ghi là mất mục cache của nhau. macOS dùng sqflite, hai kết nối đồng thời có thể gặp "database is locked". Cache riêng loại bỏ hẳn tranh chấp; cái giá là ảnh tải lại một lần trong cửa sổ phụ (đa số ảnh vừa bấm cũng đã nằm trong cache HTTP của hệ điều hành / MinIO nhanh).

## QĐ-6 — Trừu tượng hoá hành động của trình xem: `MediaViewerActions`

**Decision**: `MediaViewer` không còn tự đọc `ProviderScope`/`chatInteractionsProvider`/`context.push('/forward')`. Nó nhận một `MediaViewerActions` (abstract) với hai bản cài đặt:
- `InAppMediaViewerActions` — chạy trong cửa sổ chính (web, mobile, desktop fallback **và** là thứ mà host dùng để thực thi yêu cầu từ cửa sổ phụ).
- `RemoteMediaViewerActions` — trong cửa sổ phụ, mỗi hàm là một lời gọi IPC.

Cách trình bày (lớp phủ hay cửa sổ riêng) là tham số `MediaViewerPresentation` riêng: quyết định bấm nền/kéo dọc có đóng không, có nút đóng trên header không, và đóng bằng `Navigator.pop` hay ẩn cửa sổ.

**Rationale**: Có đúng hai nhu cầu thật (nguyên tắc IV cho phép abstraction). Host tái dùng `InAppMediaViewerActions` → logic hành động chỉ có một bản.

## QĐ-7 — Đóng cửa sổ phụ khi phiên kết thúc

**Decision**: `mediaViewerWindowHostProvider` `watch(currentAccountIdProvider)`; `ref.onDispose` → huỷ cửa sổ phụ. Đổi tài khoản / đăng xuất / bị thu hồi phiên đều đổi `currentAccountIdProvider` nên đều đi qua đây. Thoát từ khay là `io.exit(0)` — tiến trình chết kéo theo mọi cửa sổ.

**Rationale**: Dùng đúng khoá vòng đời tài khoản sẵn có (xem memory "Rò state khi đổi tài khoản"), không thêm móc thứ hai vào luồng đăng xuất.

## QĐ-8 — "Xem tin nhắn gốc" và "Chia sẻ" đi qua cơ chế điều hướng chung

**Decision**: Host xử lý `viewOriginalMessage(peerId, messageId)` bằng: hiện + focus cửa sổ chính → đặt `highlightedMessageIdProvider = MessageHighlight(peerId, messageId)` → `router.go('/chat/$peerId')`. `share` → hiện cửa sổ chính → `router.push('/forward', extra: [msg])`.

**Rationale**: Với cửa sổ riêng, người dùng có thể đã chuyển sang hội thoại khác trước khi bấm "Xem tin nhắn gốc"; callback `_applyHighlight` của `ChatScreen` cũ có thể đã dispose. `highlightedMessageIdProvider` là cơ chế nhảy tới tin mà Bookmarks/panel ghim đang dùng, chạy được cả khi `ChatScreen` chưa mount.

## QĐ-9 — Đồng bộ cảm xúc / xoá / thu hồi hai chiều

**Decision**: Khi phiên mở từ khung chat, host `container.listen(chatInteractionsProvider(channel))` (đồng thời giữ provider autoDispose sống) và đẩy `reactionsChanged` (nguyên map `messageId → userId → emoji`) + `itemsRemoved` (id vừa bị xoá ở phía tôi) sang cửa sổ phụ. Cửa sổ phụ dựng `ChatInteractionsState(messageReactions: map)` để dùng lại `emojisOf/countOf/reactionOf` — không nhân bản logic. Thu hồi từ nơi khác: `ChatScreen` khi nhận sự kiện thu hồi gọi `host.dropItem(messageId)` (chỉ hiệu lực khi hội thoại gốc còn mở — giới hạn chấp nhận, ghi ở quickstart).

## QĐ-10 — Lỗi hành động qua IPC

**Decision**: Host bắt lỗi của hành động, ném `PlatformException(code: 'ACTION_FAILED', message: friendlyErrorMessage(e))` (hoặc `STALE_SESSION` với `StaleSessionException` — không báo). Cửa sổ phụ nhận `WindowChannelException`, hiện `AppToast` trong chính cửa sổ phụ (FR-014) với câu đã làm sạch — không có chi tiết kỹ thuật đi qua IPC.

## QĐ-11 — Phát hiện cửa sổ phụ khi khởi động

**Decision**: `main()` trên desktop gọi `WindowController.fromCurrentEngine()` **trước mọi khởi tạo khác**; `arguments` bắt đầu bằng `{"kind":"media_viewer"` → chạy `runMediaViewerWindow` và bỏ qua Firebase/Hive/tray/window_manager của cửa sổ chính. Cửa sổ chính có `arguments == ''`.

**Rationale**: Cùng một `main.dart` chạy cho mọi engine; phân nhánh sớm để engine phụ không khởi tạo khay hệ thống, `setPreventClose` của cửa sổ chính, Hive box (khoá file) hay DiagLog "APP START".

## QĐ-12 — macOS: con trỏ chuột trên cửa sổ phụ

**Decision**: Trong callback tạo cửa sổ macOS, sau khi đăng ký plugin, `DispatchQueue.main.async { controller.view.window?.disableCursorRects() }` — cùng cách vá cửa sổ chính (memory "Con trỏ chết macOS").
