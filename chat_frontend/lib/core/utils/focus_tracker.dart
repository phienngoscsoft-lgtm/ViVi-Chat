import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Provider duy nhất để theo dõi trạng thái focus của ứng dụng.
final focusTrackerProvider = NotifierProvider<FocusTracker, AppLifecycleState>(
  FocusTracker.new,
);

class FocusTracker extends Notifier<AppLifecycleState>
    with WidgetsBindingObserver {
  @override
  AppLifecycleState build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
    });
    return WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
  }

  /// Trả về true nếu tab trình duyệt hoặc ứng dụng đang được focus hoạt động (foreground)
  bool get isAppFocused => state == AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    this.state = state;
  }

  /// Cập nhật focus từ sự kiện cửa sổ desktop (window_manager). Cần thiết vì trên
  /// Windows, [AppLifecycleState] KHÔNG đổi khi cửa sổ mất focus / thu nhỏ, nên
  /// một mình [didChangeAppLifecycleState] không đủ để biết app đang ở nền —
  /// khiến thông báo hệ thống không được vẽ (app tưởng vẫn focus, chỉ hiện banner
  /// in-app vô hình). WindowListener trong app.dart gọi hàm này.
  ///
  /// Trạng thái nền map thành `inactive` (KHÔNG phải `paused`) một cách có chủ ý:
  /// `paused` sẽ kích hoạt ngắt kết nối Centrifugo, mà desktop cần giữ kết nối khi
  /// chạy nền để còn nhận tin và hiện native toast.
  void setDesktopFocused(bool focused) {
    state = focused ? AppLifecycleState.resumed : AppLifecycleState.inactive;
  }
}
