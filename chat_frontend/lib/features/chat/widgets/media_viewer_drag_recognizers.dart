import 'package:flutter/gestures.dart';

/// Kéo MỘT ngón để lướt / vuốt đóng trình xem ảnh, nhường mọi cử chỉ khác cho
/// zoom của `InteractiveViewer`.
///
/// Vì sao không để `PageView` / `GestureDetector` tự nhận kéo: recognizer kéo
/// thắng arena ngay khi ngón tay đi quá touch slop (Android ~8dp), sớm hơn
/// nhiều so với ngưỡng nhận chụm của recognizer zoom. Hệ quả khách gặp: chụm
/// 2 ngón hay bị hiểu thành lướt ảnh, và ảnh đã phóng to thì không kéo xem
/// được. Recognizer ở đây:
/// - không tham gia khi [canStart] trả `false` (vd ảnh đang phóng to) — đọc lại
///   ở MỖI lần chạm xuống nên không cần dựng lại widget khi mức zoom đổi;
/// - tự rút lui khi ngón thứ hai chạm xuống trước lúc nó kịp nhận cử chỉ: đó
///   là chụm zoom, không phải kéo.
///
/// `on OneSequenceGestureRecognizer` vì `DragGestureRecognizer` là sealed —
/// mixin chỉ gắn vào hai lớp kéo ngang / dọc bên dưới.
mixin _SingleFingerDrag on OneSequenceGestureRecognizer {
  bool Function() get canStart;

  final Set<int> _trackedPointers = {};
  bool _wonArena = false;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      // Kiểu tham số phải khớp DragGestureRecognizer (PointerEvent); thực tế
      // luôn là PointerDownEvent — chính DragGestureRecognizer cũng ép kiểu y hệt.
      canStart() && super.isPointerAllowed(event as PointerDownEvent);

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) =>
      canStart() && super.isPointerPanZoomAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_trackedPointers.isNotEmpty && !_wonArena) {
      resolve(GestureDisposition.rejected);
      return;
    }
    // Ngón thứ hai tới khi đã đang kéo thật → người dùng chủ ý kéo, cứ kéo tiếp.
    super.addAllowedPointer(event);
  }

  @override
  void startTrackingPointer(int pointer, [Matrix4? transform]) {
    _trackedPointers.add(pointer);
    super.startTrackingPointer(pointer, transform);
  }

  @override
  void stopTrackingPointer(int pointer) {
    _trackedPointers.remove(pointer);
    super.stopTrackingPointer(pointer);
  }

  @override
  void acceptGesture(int pointer) {
    _wonArena = true;
    super.acceptGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _wonArena = false;
    super.didStopTrackingLastPointer(pointer);
  }
}

/// Lướt ngang giữa các ảnh của gallery — xem [_SingleFingerDrag].
class SingleFingerHorizontalDragRecognizer
    extends HorizontalDragGestureRecognizer
    with _SingleFingerDrag {
  SingleFingerHorizontalDragRecognizer({
    required this.canStart,
    super.supportedDevices,
  });

  @override
  final bool Function() canStart;
}

/// Vuốt dọc để đóng trình xem — xem [_SingleFingerDrag].
class SingleFingerVerticalDragRecognizer extends VerticalDragGestureRecognizer
    with _SingleFingerDrag {
  SingleFingerVerticalDragRecognizer({required this.canStart});

  @override
  final bool Function() canStart;
}
