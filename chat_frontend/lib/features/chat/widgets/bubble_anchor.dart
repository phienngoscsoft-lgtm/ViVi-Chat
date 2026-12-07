import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'overlay_anchor.dart';

/// Vị trí + ảnh chụp của một bubble tại thời điểm người dùng mở menu tương tác.
///
/// Lớp phủ tương tác kiểu Zalo mobile cần vẽ lại bubble **nổi trên nền mờ** ở
/// đúng chỗ cũ. Một widget instance không thể có hai parent nên không thể gắn
/// lại chính subtree bubble vào overlay; thay vào đó bubble được chụp thành
/// texture bằng `RepaintBoundary.toImageSync()` và overlay chỉ vẽ ảnh đó.
/// Nhờ vậy mọi loại bubble (text, ảnh, file, poll, sticker…) đều hiển thị
/// đúng như thật mà không phải nhân bản logic render.
@immutable
class BubbleAnchor {
  const BubbleAnchor({required this.rect, this.snapshot, this.pointer});

  /// Rect của bubble trong hệ toạ độ screen-global.
  final Rect rect;

  /// Điểm người dùng vừa chạm/click, screen-global. Menu ngữ cảnh desktop đặt
  /// đúng một góc của mình vào điểm này (kiểu Zalo PC / trình duyệt).
  ///
  /// Null khi menu không mở từ một thao tác trỏ — vd bấm nút "…" trên thanh
  /// hover; khi đó menu quay về neo theo góc dưới của bubble.
  final Offset? pointer;

  /// Ảnh chụp bubble. Null khi không chụp được (render object chưa layout,
  /// hoặc nền tảng từ chối) — overlay khi đó chỉ dim nền, không vẽ bubble.
  final ui.Image? snapshot;
}

/// Đo rect + chụp ảnh của phần tử được bọc bởi `RepaintBoundary(key:
/// [boundaryKey])`. Trả `null` khi chưa layout xong hoặc toạ độ không hữu hạn.
///
/// Dùng chung cho bong bóng tin nhắn và từng ô ảnh trong album: cả hai đều mở
/// cùng một menu tương tác, khác nhau chỉ ở phần tử được neo.
BubbleAnchor? captureBubbleAnchor(
  BuildContext context,
  GlobalKey boundaryKey, {
  Offset? pointer,
}) {
  final renderObject = boundaryKey.currentContext?.findRenderObject();
  final rect = finiteGlobalRectOf(renderObject);
  if (rect == null) return null;

  ui.Image? snapshot;
  // Phần tử đang hiện trên màn hình nên chắc chắn đã paint; vẫn phòng thủ bằng
  // try/catch để một lần chụp lỗi không chặn cả menu tương tác.
  if (renderObject is RenderRepaintBoundary && renderObject.hasSize) {
    try {
      snapshot = renderObject.toImageSync(
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      );
    } catch (_) {
      snapshot = null;
    }
  }
  return BubbleAnchor(rect: rect, snapshot: snapshot, pointer: pointer);
}
