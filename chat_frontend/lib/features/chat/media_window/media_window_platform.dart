import 'dart:async';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'media_window_protocol.dart';

/// Xử lý một lời gọi IPC đến; ném `PlatformException` để trả lỗi về bên gọi.
typedef MediaWindowHandler =
    Future<Object?> Function(
      MediaWindowMethod method,
      Map<Object?, Object?> arguments,
    );

/// Những gì host ở cửa sổ chính cần từ hệ điều hành.
///
/// Tách khỏi plugin để kiểm thử host bằng bản giả, không cần engine thứ hai.
abstract class MediaWindowPlatform {
  /// Tạo cửa sổ ảnh (ẩn). Cửa sổ báo `ready` qua kênh khi sẵn sàng.
  Future<void> createViewerWindow();

  /// Cửa sổ ảnh đã tạo còn sống không.
  Future<bool> isViewerWindowAlive();

  /// Phát khi danh sách cửa sổ của app đổi (tạo / huỷ).
  Stream<void> get windowsChanged;

  /// Nhận các lời gọi từ cửa sổ ảnh bằng [handler] (thay handler trước đó).
  Future<void> attachHandler(MediaWindowHandler handler);

  /// Thôi nhận — chỉ khi [handler] vẫn là handler hiện hành. Host cũ bị huỷ
  /// muộn hơn lúc host mới gắn vào thì không được gỡ mất handler của host mới.
  void detachHandler(MediaWindowHandler handler);

  Future<Object?> invoke(
    MediaWindowMethod method,
    Map<String, Object?> arguments,
  );

  Future<Rect> mainWindowBounds();

  /// Hiện cửa sổ chính lên trước, kể cả khi đang ẩn dưới khay.
  Future<void> bringMainWindowToFront();

  /// Trả focus về cửa sổ chính nếu nó đang hiện trên màn hình. Đang ẩn dưới
  /// khay / thu nhỏ thì để yên — người dùng đã cất nó đi.
  Future<void> focusMainWindowIfShown();
}

/// Bản thật: `desktop_multi_window` cho cửa sổ ảnh, `window_manager` cho cửa
/// sổ chính (trong engine chính nó gắn với cửa sổ chính).
///
/// Một thể hiện cho cả tiến trình: kênh IPC chỉ đăng ký một lần, còn host
/// (dựng lại mỗi khi đổi tài khoản) chỉ thay handler.
class DesktopMediaWindowPlatform implements MediaWindowPlatform {
  DesktopMediaWindowPlatform._();

  static final instance = DesktopMediaWindowPlatform._();

  static const _channel = WindowMethodChannel(MediaWindowProtocol.channelName);

  String? _viewerWindowId;
  MediaWindowHandler? _handler;
  bool _channelRegistered = false;

  @override
  Future<void> createViewerWindow() async {
    final controller = await WindowController.create(
      WindowConfiguration(
        arguments: MediaWindowProtocol.windowArguments,
        hiddenAtLaunch: true,
      ),
    );
    _viewerWindowId = controller.windowId;
  }

  @override
  Future<bool> isViewerWindowAlive() async {
    final id = _viewerWindowId;
    if (id == null) return false;
    final windows = await WindowController.getAll();
    return windows.any((window) => window.windowId == id);
  }

  @override
  Stream<void> get windowsChanged => onWindowsChanged;

  @override
  Future<void> attachHandler(MediaWindowHandler handler) async {
    _handler = handler;
    if (_channelRegistered) return;
    _channelRegistered = true;
    await _channel.setMethodCallHandler(_dispatch);
  }

  @override
  void detachHandler(MediaWindowHandler handler) {
    // Tear-off của cùng một method trên cùng đối tượng bằng nhau theo `==`
    // (không chắc `identical`).
    if (_handler == handler) _handler = null;
  }

  Future<Object?> _dispatch(MethodCall call) async {
    final method = MediaWindowMethod.byName(call.method);
    final handler = _handler;
    if (method == null || handler == null) {
      throw MissingPluginException('Cửa sổ chính không xử lý ${call.method}');
    }
    return handler(method, (call.arguments as Map?) ?? const {});
  }

  @override
  Future<Object?> invoke(
    MediaWindowMethod method,
    Map<String, Object?> arguments,
  ) => _channel.invokeMethod(method.name, arguments);

  @override
  Future<Rect> mainWindowBounds() => windowManager.getBounds();

  @override
  Future<void> bringMainWindowToFront() async {
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  Future<void> focusMainWindowIfShown() async {
    if (!await windowManager.isVisible()) return;
    if (await windowManager.isMinimized()) return;
    await windowManager.focus();
  }
}
