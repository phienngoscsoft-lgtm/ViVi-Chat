import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router.dart';
import '../../core/theme/app_colors.dart';
import '../../data/api_client.dart';
import '../../services/auth_storage.dart';
import '../call/call_controller.dart';
import '../share_receiver/incoming_share.dart';

/// Màn hình khởi động: kiểm tra phiên đăng nhập trước khi vào màn chính.
/// Có token → gọi `/api/me` để confirm còn hợp lệ; lỗi → `/login`.
/// Không có token → `/login`.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    final token = await ref.read(authStorageProvider).readToken();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      context.go('/login');
      return;
    }
    try {
      await ref.read(apiClientProvider).get('/api/me');
      if (!mounted) return;
      context.go('/conversations');
      // Cold start qua nút "Nghe" trên thông báo cuộc gọi: luồng accept-from-push
      // có thể đã đẩy `/call` lên trước, nhưng `go('/conversations')` vừa ghi đè
      // cả stack. Nếu cuộc gọi đang được nhận → mở lại màn gọi trên danh sách
      // hội thoại (idempotent — không đẩy trùng với luồng accept).
      if (ref.read(callControllerProvider).isActive) {
        pushCallScreenOnce(ref.read(routerProvider));
      }
      // Cold start từ share sheet của hệ thống: nội dung đang nằm trong hàng
      // đợi, mở màn chọn người nhận sau khi stack đã ổn định.
      openPendingShare(ref);
    } catch (_) {
      // 401 đã được ApiClient clear token; mọi lỗi khác cũng quay về login.
      if (mounted) context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) => const SplashBrandView();
}

/// Giao diện splash kiểu Zalo: nền xanh thương hiệu, logo trắng ở giữa.
///
/// Phải trùng khít splash native (Android `launch_background.xml`, iOS
/// `LaunchScreen.storyboard`, web `index.html`) — nếu lệch, lúc Flutter vẽ khung
/// đầu tiên người dùng sẽ thấy logo nhảy chỗ hoặc nền nháy màu.
class SplashBrandView extends StatelessWidget {
  const SplashBrandView({super.key});

  static const logoAsset = 'assets/splash_logo.png';
  static const logoSize = 120.0;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Nền xanh đậm → icon thanh trạng thái phải trắng mới đọc được.
      // Cố ý KHÔNG đặt màu thanh điều hướng hệ thống: các màn sau không đặt lại
      // nên màu xanh sẽ dính lại thành một dải dưới chân app.
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: const Scaffold(
        backgroundColor: AppColors.brandBlue,
        body: Center(
          child: Image(
            image: AssetImage(logoAsset),
            width: logoSize,
            height: logoSize,
            semanticLabel: 'ViVi Chat',
          ),
        ),
      ),
    );
  }
}
