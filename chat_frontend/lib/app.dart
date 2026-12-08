import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'l10n/app_localizations.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io' as io;

import 'core/router.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/focus_tracker.dart';
import 'core/utils/diag_log.dart';
import 'features/chat/media_window/media_viewer_window_host.dart';
import 'services/window_full_screen.dart';
import 'features/profile/profile_state.dart';
import 'features/profile/settings_state.dart';
import 'features/app_update/app_update_banner.dart';
import 'features/auth/session_ended_gate.dart';
import 'features/auth/session_persistence_warning.dart';
import 'features/call/incoming_call_overlay.dart';
import 'features/call/call_controller.dart';
import 'features/call/native_call_ui_session.dart';
import 'features/chat/global_chat_listener.dart';
import 'features/chat/outbox/message_outbox.dart';
import 'features/license/license_locked_gate.dart';
import 'features/chat/state/app_icon_badge_sync.dart';
import 'features/share_receiver/incoming_share.dart';
import 'services/notification_service.dart';
import 'services/notification_tap_binding.dart';

class ChatApp extends ConsumerStatefulWidget {
  const ChatApp({super.key});

  @override
  ConsumerState<ChatApp> createState() => _ChatAppState();
}

class _ChatAppState extends ConsumerState<ChatApp> with WindowListener {
  bool _requestedPermission = false;
  bool _boundNotificationTap = false;
  StreamSubscription? _intentSub;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb &&
        (io.Platform.isMacOS || io.Platform.isWindows || io.Platform.isLinux)) {
      windowManager.addListener(this);
    }
    if (!kIsWeb && (io.Platform.isAndroid || io.Platform.isIOS)) {
      _initSharingIntent();
    }
  }

  /// Desktop/web không có nhánh push (`PushNotificationManager` chỉ chạy trên
  /// mobile) nên phải tự nối tap thông báo hệ thống với điều hướng, nếu không
  /// cú tap chỉ đưa cửa sổ lên mà đứng nguyên ở màn hình đang mở.
  ///
  /// Gắn khi ĐÃ có phiên đăng nhập, không gắn từ `initState`: đọc
  /// `notificationServiceProvider` là khởi tạo dịch vụ thông báo, mà trên
  /// Windows bước đó đăng ký AppUserModelID + shortcut Start Menu — không nên
  /// kéo nó lên sớm hơn thời điểm vốn có chỉ để phục vụ điều hướng. Người dùng
  /// chưa đăng nhập cũng chưa có hội thoại nào để mở.
  void _bindNotificationTapOnce() {
    if (_boundNotificationTap) return;
    if (!kIsWeb && (io.Platform.isAndroid || io.Platform.isIOS)) return;
    _boundNotificationTap = true;
    unawaited(
      bindNotificationTapToChatNavigation(
        notificationService: ref.read(notificationServiceProvider),
        readRouter: () => ref.read(routerProvider),
      ),
    );
  }

  void _initSharingIntent() {
    // Luồng nhận file khi app đang chạy ngầm
    _intentSub = ReceiveSharingIntent.instance.getMediaStream().listen(
      (value) {
        _handleSharedMedia(value);
      },
      onError: (err) {
        debugPrint("Sharing media stream error: $err");
      },
    );

    // Nhận file khi app khởi động từ trạng thái tắt hoàn toàn
    ReceiveSharingIntent.instance.getInitialMedia().then((value) async {
      await _handleSharedMedia(value);
      ReceiveSharingIntent.instance.reset();
    });
  }

  /// Xếp nội dung vào hàng đợi thay vì mở màn ngay: lúc khởi động lạnh app còn
  /// ở splash (chưa chắc đã đăng nhập), và `SplashScreen` kết thúc bằng
  /// `go('/conversations')` — thao tác ghi đè cả stack sẽ xoá mất route vừa đẩy.
  /// Nơi tiêu thụ: [SplashScreen] sau khi vào màn chính, và [build] bên dưới
  /// khi app đang chạy sẵn.
  Future<void> _handleSharedMedia(List<SharedMediaFile> media) async {
    final share = IncomingShare.fromSharedMedia(media);
    if (share.isEmpty) return;
    ref.read(pendingShareProvider.notifier).state = share;
  }

  /// App đang ở splash hoặc màn đăng nhập thì chưa mở màn chọn người nhận được.
  bool get _isOnMainScreen {
    final path = ref
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;
    return path != '/' && path != '/login';
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    if (!kIsWeb &&
        (io.Platform.isMacOS || io.Platform.isWindows || io.Platform.isLinux)) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  /// Đồng bộ trạng thái focus của cửa sổ desktop vào [focusTrackerProvider].
  /// Trên Windows, AppLifecycleState không đổi khi mất focus/thu nhỏ nên nếu chỉ
  /// dựa vào lifecycle, app tưởng vẫn foreground và không vẽ native toast khi có
  /// tin đến lúc chạy nền. Các sự kiện window_manager dưới đây tin cậy trên cả
  /// Windows lẫn macOS.
  void _syncDesktopFocus(bool focused) {
    if (kIsWeb) return;
    if (!(io.Platform.isMacOS ||
        io.Platform.isWindows ||
        io.Platform.isLinux)) {
      return;
    }
    DiagLog.log('[FOCUS] window event → focused=$focused');
    ref.read(focusTrackerProvider.notifier).setDesktopFocused(focused);
  }

  @override
  void onWindowFocus() => _syncDesktopFocus(true);

  @override
  void onWindowBlur() => _syncDesktopFocus(false);

  @override
  void onWindowMinimize() => _syncDesktopFocus(false);

  @override
  void onWindowRestore() => _syncDesktopFocus(true);

  @override
  void onWindowClose() async {
    if (kIsWeb) return;
    try {
      final isPreventClose = await windowManager.isPreventClose();
      if (isPreventClose) {
        // Cửa sổ xem ảnh riêng không được nằm lại một mình trên màn hình khi
        // app đã thu xuống khay.
        await ref.read(mediaViewerWindowHostProvider).hideWithMainWindow();
        // Đang toàn màn hình (macOS) mà ẩn thẳng thì Space đen ở lại.
        await leaveFullScreenBeforeHiding();
        await windowManager.hide();
      }
    } catch (e) {
      debugPrint('Failed to handle window close: $e');
    }
  }

  @override
  void onWindowResized() async {
    if (kIsWeb) return;
    try {
      final size = await windowManager.getSize();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('window_width', size.width);
      await prefs.setDouble('window_height', size.height);
    } catch (e) {
      debugPrint('Failed to save window size: $e');
    }
  }

  @override
  void onWindowMoved() async {
    if (kIsWeb) return;
    try {
      final pos = await windowManager.getPosition();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('window_x', pos.dx);
      await prefs.setDouble('window_y', pos.dy);
    } catch (e) {
      debugPrint('Failed to save window position: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Phải nằm ở lần build đầu tiên, trước mọi điều kiện đăng nhập — xem lý do
    // ở systemCallUiSessionProvider.
    ref.watch(systemCallUiSessionProvider);
    final router = ref.watch(routerProvider);
    final settings = ref.watch(appSettingsProvider);

    // Số tin chưa đọc trên icon app / dock / taskbar / tiêu đề cửa sổ. Tự lo cả
    // lúc có phiên lẫn lúc không — xem appIconBadgeSyncProvider.
    ref.watch(appIconBadgeSyncProvider);

    // Tài khoản chờ đổi mật khẩu bị backend chặn mọi API, nên dịch vụ theo phiên
    // phải đợi: chạy lúc đó chỉ nhận 403 rồi giữ lỗi (danh sách hội thoại báo lỗi,
    // realtime bỏ cuộc) cả sau khi đã đổi xong. Mở khoá → chúng được dựng mới.
    if (ref.watch(sessionServicesAllowedProvider)) {
      ref.watch(globalMessageListenerProvider);
      // Feature 033 — dựng hàng đợi gửi ngay khi đăng nhập để tin còn chờ từ
      // lần mở trước được gửi tiếp dù người dùng chưa mở hội thoại nào. `read`
      // chứ không `watch`: mỗi nhịp tiến trình tải lên không được dựng lại app.
      ref.read(messageOutboxProvider);

      // Nội dung chia sẻ tới lúc app đang chạy sẵn (cold start do splash lo).
      final hasPendingShare = ref.watch(pendingShareProvider) != null;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _bindNotificationTapOnce();
          if (hasPendingShare && _isOnMainScreen) openPendingShare(ref);
          // Cài đặt thông báo thuộc tài khoản: kéo về sau khi đã có phiên đăng
          // nhập để máy này khớp với máy khác. Tự bỏ qua từ lần thứ hai.
          ref
              .read(appSettingsProvider.notifier)
              .syncNotificationSettingsFromServer();
        }
      });
    }

    final app = MaterialApp.router(
      title: 'ViVi Chat',
      scaffoldMessengerKey: scaffoldMessengerKey,
      theme: buildAppTheme(),
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      locale: Locale(settings.language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // Feature 017 — overlay đổ chuông phủ trên mọi màn hình (FR-002).
      // LicenseLockedGate bọc ngoài cùng: khi bản quyền hết hiệu lực nó che cả
      // lớp phủ cuộc gọi lẫn màn hình đăng nhập. SessionEndedGate nằm ngay dưới
      // nó — phiên bị chấm dứt cũng phải che được mọi màn hình, nhưng khoá bản
      // quyền là tình trạng của cả hệ thống nên đứng trên.
      builder: (context, child) => LicenseLockedGate(
        child: SessionEndedGate(
          child: SessionPersistenceWarning(
            child: AppUpdateBannerHost(
              child: CallOverlayHost(child: child ?? const SizedBox.shrink()),
            ),
          ),
        ),
      ),
    );

    return Listener(
      onPointerDown: (_) {
        if (!_requestedPermission) {
          _requestedPermission = true;
          ref.read(notificationServiceProvider).requestPermission();
          // Web: mở khóa audio ngay trong cử chỉ đầu tiên để chuông cuộc gọi đến
          // sau này không bị chính sách autoplay của trình duyệt chặn.
          ref.read(callControllerProvider.notifier).primeAudio();
        }
      },
      child: app,
    );
  }
}
