import 'dart:async';

import 'package:window_manager/window_manager.dart';

/// Hoạt ảnh rời Space toàn màn hình của macOS mất ~0,7 s. Quá hạn này mà chưa
/// nhận được sự kiện rời toàn màn hình thì vẫn cho đi tiếp, để không kẹt.
const _leaveFullScreenTimeout = Duration(seconds: 2);

/// Đưa cửa sổ (của engine đang chạy) ra khỏi chế độ toàn màn hình và đợi hoạt
/// ảnh chuyển Space chạy xong. Không ở toàn màn hình thì trả về ngay.
///
/// Gọi trước mọi `windowManager.hide()`: macOS đặt cửa sổ toàn màn hình vào
/// một Space riêng, ẩn cửa sổ (orderOut) khi nó còn ở đó thì Space vẫn ở lại
/// và người dùng thấy một màn hình đen trống.
Future<void> leaveFullScreenBeforeHiding() async {
  if (!await windowManager.isFullScreen()) return;
  final listener = _LeaveFullScreenListener();
  windowManager.addListener(listener);
  try {
    await windowManager.setFullScreen(false);
    await listener.left.future.timeout(
      _leaveFullScreenTimeout,
      onTimeout: () {},
    );
  } finally {
    windowManager.removeListener(listener);
  }
}

class _LeaveFullScreenListener with WindowListener {
  final left = Completer<void>();

  @override
  void onWindowLeaveFullScreen() {
    if (!left.isCompleted) left.complete();
  }
}
