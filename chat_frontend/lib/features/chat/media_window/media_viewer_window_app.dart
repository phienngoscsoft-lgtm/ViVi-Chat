import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../services/window_full_screen.dart';
import '../widgets/media_viewer.dart';
import '../widgets/media_viewer_actions.dart';
import 'document_window_view.dart';
import 'media_viewer_session.dart';
import 'media_window_codec.dart';
import 'media_window_protocol.dart';
import 'remote_document_source.dart';
import 'remote_media_viewer_actions.dart';
import 'viewer_window_placement.dart';

/// Cache ảnh riêng của cửa sổ ảnh — KHÔNG dùng chung `DefaultCacheManager`
/// với cửa sổ chính: trên Windows/Linux mỗi engine ghi đè nguyên file chỉ mục
/// JSON của cache, hai engine cùng ghi là mất mục của nhau (research QĐ-5).
const _imageCacheKey = 'mediaViewerWindowCache';

const _windowTitle = 'ViVi Chat';

/// Đợi cửa sổ chính nhận lại focus tối đa bấy lâu trước khi ẩn cửa sổ ảnh —
/// để nút X không bao giờ bị treo vì cửa sổ chính bận.
const _hostReplyTimeout = Duration(milliseconds: 500);

/// Cách phủ kín màn hình lần đầu. Windows/Linux: phóng to thật (maximize) —
/// cửa sổ Windows có viền co giãn vô hình ~7px, đặt khung đúng bằng vùng làm
/// việc sẽ hở mép trái/phải/dưới; phóng to thật còn cho nút "Restore down" về
/// cỡ thường. macOS không có viền đó, và "zoom" một cửa sổ còn ẩn không chắc
/// ăn → đặt khung thẳng bằng vùng làm việc.
final _fillScreenByMaximizing = defaultTargetPlatform != TargetPlatform.macOS;

/// Điểm vào của engine cửa sổ ảnh. `main()` gọi hàm này thay cho toàn bộ
/// chuỗi khởi tạo của cửa sổ chính (Firebase, Hive, khay, thông báo…).
Future<void> runMediaViewerWindow() async {
  await windowManager.ensureInitialized();
  CachedNetworkImageProvider.defaultCacheManager = CacheManager(
    Config(_imageCacheKey),
  );

  const channel = WindowMethodChannel(MediaWindowProtocol.channelName);
  final controller = MediaViewerWindowController(
    channel: channel,
    call: (method, arguments) => channel.invokeMethod(method.name, arguments),
  );
  runApp(MediaViewerWindowApp(controller: controller));
  await controller.attach();
}

/// Nội dung đang hiện ở cửa sổ ảnh: ảnh/video, hoặc một tài liệu.
sealed class _ViewerContent {
  String get sessionId;

  void dispose() {}
}

/// Một phiên xem ảnh/video và bộ hành động đi kèm.
class _MediaContent extends _ViewerContent {
  _MediaContent(this.session, this.actions);

  final MediaViewerSession session;
  final RemoteMediaViewerActions actions;

  @override
  String get sessionId => session.sessionId;

  @override
  void dispose() => actions.dispose();
}

/// Một tài liệu (PDF / văn bản / Office) và nguồn link của nó.
class _DocumentContent extends _ViewerContent {
  _DocumentContent(this.session, this.source);

  final DocumentViewerSession session;
  final RemoteDocumentSource source;

  @override
  String get sessionId => session.sessionId;
}

/// Trạng thái của cửa sổ ảnh: nhận lệnh từ cửa sổ chính, điều khiển chính
/// cửa sổ này qua `windowManager` (trong engine này nó gắn với cửa sổ ảnh).
///
/// Bấm X / Esc chỉ **ẩn**: engine giữ ấm để lần mở sau hiện ngay. Huỷ thật chỉ
/// khi cửa sổ chính yêu cầu (đổi tài khoản).
class MediaViewerWindowController with WindowListener {
  MediaViewerWindowController({
    required WindowMethodChannel channel,
    required MediaWindowCall call,
  }) : _channel = channel,
       _call = call;

  final WindowMethodChannel _channel;
  final MediaWindowCall _call;

  final content = ValueNotifier<_ViewerContent?>(null);
  final locale = ValueNotifier<Locale>(const Locale('vi'));

  /// Đã đặt vị trí lần đầu chưa — những lần sau giữ chỗ người dùng đã kéo.
  bool _placed = false;

  Future<void> attach() async {
    await windowManager.setPreventClose(true);
    await windowManager.setMinimumSize(viewerWindowMinimumSize);
    await windowManager.setTitle(_windowTitle);
    windowManager.addListener(this);
    await _channel.setMethodCallHandler(_handle);
    await _call(MediaWindowMethod.ready, const {});
  }

  Future<Object?> _handle(MethodCall call) async {
    final arguments = (call.arguments as Map?) ?? const {};
    switch (MediaWindowMethod.byName(call.method)) {
      case MediaWindowMethod.show:
        await _show(arguments);
      case MediaWindowMethod.reactionsChanged:
        _actionsFor(arguments)?.applyReactions(
          MediaWindowCodec.decodeReactions(
            arguments[MediaWindowArg.messageReactions],
          ),
        );
      case MediaWindowMethod.itemsRemoved:
        _actionsFor(arguments)?.removeItems(
          (arguments[MediaWindowArg.messageIds] as List).cast<String>(),
        );
      case MediaWindowMethod.hide:
        await _hide(notifyHost: false);
      case MediaWindowMethod.dispose:
        await _destroy();
      default:
        throw MissingPluginException('Cửa sổ ảnh không xử lý ${call.method}');
    }
    return null;
  }

  /// Bộ hành động của phiên đang hiện — null nếu sự kiện thuộc phiên cũ.
  RemoteMediaViewerActions? _actionsFor(Map<Object?, Object?> arguments) {
    final current = content.value;
    if (current is! _MediaContent ||
        current.sessionId != arguments[MediaWindowArg.sessionId]) {
      return null;
    }
    return current.actions;
  }

  Future<void> _show(Map<Object?, Object?> arguments) async {
    final languageCode = arguments[MediaWindowArg.locale] as String?;
    if (languageCode != null) {
      locale.value = Locale(languageCode);
      // Engine phụ có bộ nhớ riêng: chuỗi dựng ngoài cây widget (vd nhãn tệp)
      // đọc ngôn ngữ từ đây, không thấy cài đặt của cửa sổ chính.
      setCurrentLanguage(languageCode);
    }

    final next = _decodeContent(arguments);
    _replaceContent(next);
    await windowManager.setTitle(_titleOf(next) ?? _windowTitle);
    final placingFirstTime = !_placed;
    if (placingFirstTime) {
      await _placeNear(arguments[MediaWindowArg.anchorBounds]);
      _placed = true;
    }
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    // Sau `show`: phóng to một cửa sổ đang ẩn trên Windows sẽ tự hiện nó ra
    // trước khi nội dung kịp gắn.
    if (placingFirstTime && _fillScreenByMaximizing) {
      await windowManager.maximize();
    }
    await windowManager.focus();
  }

  /// Lần đầu: đặt cửa sổ ảnh trên màn hình chứa cửa sổ chính. Những lần sau
  /// giữ vị trí/kích thước người dùng đã chỉnh (FR-013).
  _ViewerContent _decodeContent(Map<Object?, Object?> arguments) {
    final rawDocument = arguments[MediaWindowArg.document];
    if (rawDocument != null) {
      final document = MediaWindowCodec.decodeDocument(rawDocument);
      return _DocumentContent(
        document,
        RemoteDocumentSource(session: document, call: _call),
      );
    }
    final session = MediaWindowCodec.decodeSession(
      arguments[MediaWindowArg.session],
    );
    return _MediaContent(
      session,
      RemoteMediaViewerActions(session: session, call: _call),
    );
  }

  static String? _titleOf(_ViewerContent content) => switch (content) {
    _MediaContent(:final session) => session.headerTitle,
    _DocumentContent(:final session) => session.attachment.name,
  };

  Future<void> _placeNear(Object? rawAnchor) async {
    if (rawAnchor is! Map) return;
    final mainWindow = Rect.fromLTWH(
      (rawAnchor['x'] as num).toDouble(),
      (rawAnchor['y'] as num).toDouble(),
      (rawAnchor['width'] as num).toDouble(),
      (rawAnchor['height'] as num).toDouble(),
    );
    final displays = await screenRetriever.getAllDisplays();
    final visibleAreas = [
      for (final display in displays)
        (display.visiblePosition ?? Offset.zero) &
            (display.visibleSize ?? display.size),
    ];
    await windowManager.setBounds(
      _fillScreenByMaximizing
          ? viewerWindowNormalBounds(
              mainWindow: mainWindow,
              visibleAreas: visibleAreas,
            )
          : viewerWindowFillBounds(
              mainWindow: mainWindow,
              visibleAreas: visibleAreas,
            ),
    );
  }

  /// Người dùng đóng cửa sổ (X, Esc) hoặc trình xem hết ảnh.
  void closeByUser() => unawaited(_hide(notifyHost: true));

  Future<void> _hide({required bool notifyHost}) async {
    final sessionId = content.value?.sessionId;
    await leaveFullScreenBeforeHiding();
    // Gỡ nội dung trước khi ẩn: trình xem bị huỷ kéo theo video dừng phát.
    _replaceContent(null);
    // Báo TRƯỚC khi ẩn và đợi: cửa sổ chính phải thành cửa sổ focus trước lúc
    // cửa sổ này biến mất, nếu không macOS đưa app khác lên thay app chat.
    if (notifyHost) await _notifyClosedByUser(sessionId);
    await windowManager.hide();
  }

  Future<void> _notifyClosedByUser(String? sessionId) async {
    try {
      await _call(MediaWindowMethod.closedByUser, {
        MediaWindowArg.sessionId: sessionId,
      }).timeout(_hostReplyTimeout);
    } catch (_) {
      // Cửa sổ chính không trả lời — vẫn ẩn, chỉ mất bước trả focus.
    }
  }

  /// Huỷ hẳn cửa sổ này.
  ///
  /// Tuyệt đối không dùng `windowManager.destroy()`: trên Windows nó là
  /// `PostQuitMessage`, trên macOS là `NSApp.terminate` — thoát cả app. Tắt
  /// chặn đóng rồi `close()` thì chỉ cửa sổ này đóng.
  Future<void> _destroy() async {
    await leaveFullScreenBeforeHiding();
    _replaceContent(null);
    windowManager.removeListener(this);
    await _channel.setMethodCallHandler(null);
    await windowManager.setPreventClose(false);
    await windowManager.close();
  }

  void _replaceContent(_ViewerContent? next) {
    final previous = content.value;
    content.value = next;
    // Trình xem cũ còn giữ tham chiếu tới bộ hành động tới khi khung hình kế
    // dựng lại — huỷ sau khung hình đó.
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  @override
  void onWindowClose() => closeByUser();
}

/// Widget gốc của cửa sổ ảnh: MaterialApp tối giản (theme + ngôn ngữ của app,
/// không router, không Riverpod) bọc một [MediaViewer] hoặc trình xem tài
/// liệu.
class MediaViewerWindowApp extends StatelessWidget {
  const MediaViewerWindowApp({super.key, required this.controller});

  final MediaViewerWindowController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: controller.locale,
      builder: (context, locale, _) => MaterialApp(
        title: _windowTitle,
        theme: buildAppTheme(),
        debugShowCheckedModeBanner: false,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ValueListenableBuilder<_ViewerContent?>(
          valueListenable: controller.content,
          // Phiên mới = trình xem mới (key theo phiên): không sót trang, mức
          // phóng, video đang phát hay trang tài liệu của phiên trước.
          builder: (context, content, _) => switch (content) {
            null => const ColoredBox(color: Colors.black),
            _MediaContent(:final session, :final actions) => MediaViewer(
              key: ValueKey(session.sessionId),
              items: session.items,
              initialIndex: session.initialIndex,
              headerTitle: session.headerTitle,
              actions: actions,
              presentation: MediaViewerPresentation.standaloneWindow,
              onClose: controller.closeByUser,
            ),
            _DocumentContent(:final session, :final source) =>
              DocumentWindowView(
                key: ValueKey(session.sessionId),
                attachment: session.attachment,
                source: source,
                onClose: controller.closeByUser,
              ),
          },
        ),
      ),
    );
  }
}
