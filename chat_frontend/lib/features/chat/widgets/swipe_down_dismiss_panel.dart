import 'package:flutter/widgets.dart';

/// Vận tốc thả tay (px/s) coi như "hất xuống" — đóng panel dù mới kéo một ít.
/// Để thấp vì người dùng quen vuốt nhẹ như tắt bàn phím, không ai hất mạnh.
const double _flingDownVelocity = 150;

/// Vận tốc thả tay hướng lên đủ mạnh để giữ panel lại dù đã kéo khá sâu.
const double _flingUpVelocity = -300;

/// Kéo được bấy nhiêu điểm ảnh là đã rõ ý định đóng. Đo theo quãng ngón tay
/// đi chứ không theo tỉ lệ chiều cao panel: người dùng vuốt một đoạn ngắn cố
/// định như khi tắt bàn phím, không ai vuốt "một phần ba bảng". Ngưỡng nằm
/// trên hẳn quãng trượt tay vô tình (touch slop của Flutter là 18).
const double _dismissDragDistance = 48;

const Duration _settleDuration = Duration(milliseconds: 220);

/// Panel dưới ô soạn (lưới tiện ích…) vuốt xuống để đóng, bám theo ngón tay
/// giống bàn phím iOS: kéo tới đâu panel thụt xuống tới đó, khung chat giãn
/// ra theo; thả tay thì hoặc đóng hẳn, hoặc bật về chỗ cũ.
///
/// Con được dựng ở đúng [height] suốt lúc kéo — chỉ phần nhìn thấy bị cắt —
/// nên nội dung không bị layout lại hay co méo theo từng khung hình.
///
/// Con có danh sách cuộn dọc bên trong (lưới emoji, lưới ảnh) vẫn dùng được:
/// panel bắt cú kéo qua thông báo cuộn, và chỉ khi danh sách đã ở đỉnh — cuộn
/// xem nội dung vẫn là cuộn, kéo tiếp khi hết chỗ mới là đóng panel.
class SwipeDownDismissPanel extends StatefulWidget {
  const SwipeDownDismissPanel({
    super.key,
    required this.height,
    required this.onDismissed,
    required this.child,
  });

  final double height;

  /// Gọi sau khi panel đã trượt hết xuống — parent tháo panel khỏi cây.
  final VoidCallback onDismissed;

  final Widget child;

  @override
  State<SwipeDownDismissPanel> createState() => _SwipeDownDismissPanelState();
}

class _SwipeDownDismissPanelState extends State<SwipeDownDismissPanel>
    with SingleTickerProviderStateMixin {
  /// Tỉ lệ chiều cao panel đang hiện: 1 = mở hết, 0 = đã thụt xuống hẳn.
  late final AnimationController _visibleFraction = AnimationController(
    vsync: this,
    value: 1,
    duration: _settleDuration,
  );

  @override
  void dispose() {
    _visibleFraction.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _visibleFraction.value -= (details.primaryDelta ?? 0) / widget.height;
  }

  void _onDragEnd(DragEndDetails details) => _settle(details.primaryVelocity);

  /// Kéo bên trong danh sách cuộn được (lưới emoji, lưới ảnh) không đi qua
  /// [GestureDetector] ở trên: recognizer của danh sách nằm sâu hơn nên thắng
  /// gesture arena. Bù lại bằng chính thông báo cuộn của danh sách — panel chỉ
  /// nhận cú kéo khi danh sách đã ở đỉnh, tức không còn gì để cuộn lên nữa.
  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) {
      return false; // thanh nguồn cuộn ngang — không liên quan
    }
    if (notification is ScrollEndNotification) {
      if (_visibleFraction.value < 1) {
        _settle(notification.dragDetails?.primaryVelocity);
      }
      return false;
    }
    final dragDelta = _fingerDeltaOf(notification);
    if (dragDelta == null) return false;
    final isAtTop =
        notification.metrics.pixels <= notification.metrics.minScrollExtent;
    if (dragDelta > 0 && !isAtTop) {
      return false; // danh sách còn cuộn lên được — ưu tiên cuộn
    }
    if (dragDelta < 0 && _visibleFraction.value >= 1) {
      return false; // panel đã mở hết, phần kéo lên còn lại thuộc về danh sách
    }
    _visibleFraction.value -= dragDelta / widget.height;
    return false; // không chặn — danh sách vẫn nhận thông báo của nó
  }

  /// Quãng ngón tay vừa đi trong một thông báo cuộn; `null` nếu đây là cuộn do
  /// quán tính hoặc do code gọi chứ không phải người dùng đang kéo.
  double? _fingerDeltaOf(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification) {
      return notification.dragDetails?.delta.dy;
    }
    if (notification is OverscrollNotification) {
      return notification.dragDetails?.delta.dy;
    }
    return null;
  }

  void _settle(double? primaryVelocity) {
    final velocity = primaryVelocity ?? 0;
    final draggedDistance = (1 - _visibleFraction.value) * widget.height;
    final shouldDismiss =
        velocity > _flingDownVelocity ||
        (velocity > _flingUpVelocity &&
            draggedDistance >= _dismissDragDistance);
    if (shouldDismiss) {
      _dismiss();
    } else {
      _visibleFraction.animateTo(1);
    }
  }

  Future<void> _dismiss() async {
    await _visibleFraction.animateTo(0);
    if (mounted) widget.onDismissed();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: GestureDetector(
        // opaque để cú kéo bắt đầu ở khoảng trống giữa các ô vẫn được tính.
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: _onDragUpdate,
        onVerticalDragEnd: _onDragEnd,
        onVerticalDragCancel: () => _visibleFraction.animateTo(1),
        child: AnimatedBuilder(
          animation: _visibleFraction,
          builder: (context, child) => ClipRect(
            child: Align(
              // Giữ mép trên, cắt mép dưới — như bàn phím trượt khỏi màn hình.
              alignment: Alignment.topCenter,
              heightFactor: _visibleFraction.value,
              child: child,
            ),
          ),
          child: SizedBox(height: widget.height, child: widget.child),
        ),
      ),
    );
  }
}
