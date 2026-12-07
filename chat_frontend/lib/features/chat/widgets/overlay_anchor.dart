import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Rect **toàn cục** của [renderObject] — `null` khi chưa layout, đã rời cây,
/// hoặc toạ độ đo được không hữu hạn (NaN / vô hạn).
///
/// Vì sao phải lọc chứ không dùng thẳng `localToGlobal`: toạ độ này đi thẳng
/// vào `Positioned` của một `OverlayEntry`. Một cạnh NaN biến thành offset NaN
/// của render object con trong overlay, và hậu quả là hai lỗi liên tiếp:
///
/// 1. Paint ném ngay (vẽ hình với offset NaN).
/// 2. Hit test kế tiếp ném assert `transformed == position - offset` trong
///    `defaultHitTestChildren` (`box.dart`) — NaN không bằng chính nó.
///
/// Lỗi thứ hai rơi vào pha device-update của `MouseTracker` nên làm chết toàn
/// bộ chuột ở bản debug (xem `MouseTrackerWatchdog`). Bỏ qua một frame overlay
/// rẻ hơn hẳn.
///
/// Toạ độ NaN sinh ra khi một tổ tiên có transform suy biến (ma trận không khả
/// nghịch, w = 0) hoặc khi render object được đo giữa lúc cây đang đổi.
Rect? finiteGlobalRectOf(RenderObject? renderObject) {
  if (renderObject is! RenderBox) return null;
  if (!renderObject.attached || !renderObject.hasSize) return null;

  final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
  if (rect.isFinite) return rect;

  assert(() {
    debugPrint(
      '[overlay_anchor] Toạ độ không hữu hạn ($rect) của '
      '${renderObject.runtimeType} — bỏ qua overlay ở frame này.',
    );
    return true;
  }());
  return null;
}

/// Bọc **gốc** nội dung của một `OverlayEntry` để lớp phủ không bao giờ ném khi
/// bị hit test lúc chưa được layout.
///
/// Vì sao cần: entry mới chèn vào `Overlay` thỉnh thoảng không được theater
/// layout — quan sát trên macOS debug, và lặp lại cả khi gỡ ra chèn lại, nên là
/// trạng thái hỏng của chính theater chứ không phải đua frame. Lúc đó
/// `RenderBox.hitTest` gặp một box không có size:
///
/// * bản debug ném assert "Cannot hit test a render box that has never been
///   laid out" **ngay trong pha device-update của `MouseTracker`**, và ngoại lệ
///   ở đó làm chết toàn bộ chuột (xem `MouseTrackerWatchdog`);
/// * bản release nổ null-check ở `_size!`.
///
/// Trả `false` thì lớp phủ chỉ đơn giản không nhận chuột ở frame đó — nó vốn
/// cũng chưa vẽ ra gì để mà bấm.
class HitTestSafeOverlayRoot extends SingleChildRenderObjectWidget {
  const HitTestSafeOverlayRoot({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHitTestSafeOverlayRoot();
}

class _RenderHitTestSafeOverlayRoot extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!hasSize) return false;
    return super.hitTest(result, position: position);
  }
}
