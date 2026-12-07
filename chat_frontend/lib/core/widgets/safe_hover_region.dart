import 'dart:async';

import 'package:flutter/material.dart';

/// [MouseRegion] an toàn với `MouseTracker` — dùng cho MỌI vùng hover có
/// side-effect (chèn/xoá overlay, đẩy route, đọc render object, setState kéo
/// theo dựng lại cây widget).
///
/// Lý do tồn tại — Flutter gọi `onEnter`/`onExit` **ngay bên trong**
/// `MouseTracker._deviceUpdatePhase`, và pha đó không chịu được hai thứ:
///
/// 1. **Ngoại lệ thoát ra.** `_deviceUpdatePhase` bật cờ debug
///    `_debugDuringDeviceUpdate` trước khi gọi callback và chỉ tắt sau khi
///    callback trả về; ngoại lệ nhảy qua chỗ tắt cờ nên cờ dính `true` vĩnh
///    viễn. Từ đó `RendererBinding.dispatchEvent` ném ở
///    `mouse_tracker.dart:199` **trước** khi phát sự kiện cho widget → toàn bộ
///    chuột (di, click, kéo) chết, app trông như đóng băng dù vẫn vẽ frame.
///    Chỉ xảy ra ở bản debug, nhưng đủ để chặn hết việc kiểm thử tay.
/// 2. **Cập nhật device update lồng nhau.** Chèn/xoá overlay hay đẩy route ngay
///    trong pha đó có thể sinh ra một pha thứ hai → chính assertion trên.
///
/// Hai bảo đảm của widget này:
///
/// * Callback chạy trong **microtask**, tức luôn ở ngoài pha device-update.
/// * Ngoại lệ từ callback bị bắt và báo qua [FlutterError] — lỗi thật vẫn hiện
///   đủ stack trace trong console, nhưng không kéo theo đóng băng.
///
/// Đổi lại, cờ hover tới chậm một microtask (không nhận ra được bằng mắt) và
/// nhiều lần vào/ra trong cùng một nhịp được gộp thành một lần phát trạng thái
/// cuối — điều mà mọi chỗ dùng đều muốn.
class SafeHoverRegion extends StatefulWidget {
  const SafeHoverRegion({
    super.key,
    required this.onHoverChanged,
    required this.child,
    this.cursor = MouseCursor.defer,
    this.enabled = true,
  });

  /// Gọi với `true` khi con trỏ vào vùng, `false` khi rời vùng. Không bao giờ
  /// gọi hai lần liên tiếp cùng một giá trị.
  final ValueChanged<bool> onHoverChanged;

  final Widget child;

  final MouseCursor cursor;

  /// Tắt theo dõi hover (vd tin nhắn đang gửi dở chưa cho tương tác). Khi
  /// chuyển từ bật sang tắt lúc con trỏ đang ở trong vùng, widget vẫn phát
  /// `false` để chỗ dùng không giữ cờ hover treo.
  final bool enabled;

  @override
  State<SafeHoverRegion> createState() => _SafeHoverRegionState();
}

class _SafeHoverRegionState extends State<SafeHoverRegion> {
  /// Trạng thái con trỏ mới nhất, có thể chưa phát ra.
  bool _pending = false;

  /// Trạng thái đã phát ra lần cuối — mốc so sánh để không phát trùng.
  bool _dispatched = false;

  bool _scheduled = false;

  void _record(bool hovered) {
    _pending = hovered;
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(_dispatchPending);
  }

  void _dispatchPending() {
    _scheduled = false;
    if (!mounted || _pending == _dispatched) return;
    _dispatched = _pending;
    try {
      widget.onHoverChanged(_dispatched);
    } catch (error, stack) {
      // Báo lỗi theo đường chuẩn của Flutter thay vì ném tiếp: ném ở đây chỉ
      // đổi một lỗi cục bộ thành một app đứng hình.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'app-chat',
          context: ErrorDescription('trong callback hover của SafeHoverRegion'),
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant SafeHoverRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled && !widget.enabled) {
      _record(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.cursor,
      onEnter: widget.enabled ? (_) => _record(true) : null,
      onExit: widget.enabled ? (_) => _record(false) : null,
      child: widget.child,
    );
  }
}
