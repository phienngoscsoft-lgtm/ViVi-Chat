import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'dart:io' as io;
import 'package:window_manager/window_manager.dart';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:firebase_core/firebase_core.dart';

import 'app.dart';
import 'core/app_version.dart';
import 'core/diagnostics/keyboard_state_watchdog.dart';
import 'core/diagnostics/mouse_tracker_watchdog.dart';
import 'core/utils/diag_log.dart';
import 'core/utils/startup_guard.dart';
import 'features/chat/media/gallery_media_picker.dart'
    show useSystemPhotoPickerOnAndroid;
import 'features/chat/media_window/media_viewer_window_app.dart';
import 'features/chat/media_window/media_window_protocol.dart';
import 'services/app_secure_storage.dart';
import 'services/notification_service.dart';
import 'services/desktop_tray_manager.dart';
import 'services/local_cache_service.dart';
import 'services/main_window_placement.dart';
import 'services/visible_screen_areas.dart';
import 'core/l10n/current_l10n.dart';

/// Ghi mọi ngoại lệ chưa bắt vào `sync_diag.log`.
///
/// Bản release desktop không có console nên `debugPrint` bay hết — log chẩn đoán
/// thu từ máy người dùng trông "sạch" kể cả khi app đang ném lỗi liên tục, làm
/// mất phương hướng khi tìm nguyên nhân. Hai đường dưới đây phủ hết lỗi tầng
/// Dart; crash native (DLL, driver đồ hoạ) vẫn phải tra Windows Event Viewer.
void _installCrashDiagnostics() {
  final chainedOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    DiagLog.log(
      '[CRASH] FlutterError: ${details.exceptionAsString()}\n'
      '${details.stack ?? StackTrace.empty}',
    );
    chainedOnError?.call(details);
  };

  // Lỗi thoát ra khỏi một Future/isolate mà không ai bắt — không đi qua
  // FlutterError.onError.
  PlatformDispatcher.instance.onError = (error, stack) {
    DiagLog.log('[CRASH] ngoại lệ không bắt: $error\n$stack');
    return false; // vẫn để hành vi mặc định chạy tiếp
  };
}

/// Thay màn hình lỗi mặc định của Flutter bằng một khung nói được tiếng người.
///
/// Khi một widget ném ngoại lệ lúc build, Flutter vẽ đè ngay tại chỗ đó phần
/// chữ đỏ kèm thông điệp ngoại lệ — hữu ích khi lập trình, nhưng người dùng
/// cuối chỉ thấy một khối chữ kỹ thuật giữa giao diện. Bản debug giữ nguyên
/// hành vi cũ để lập trình viên vẫn thấy lỗi ngay trên máy; bản phát hành đổi
/// sang câu mô tả bình thường, chi tiết đã nằm trong `sync_diag.log`.
void _installFriendlyErrorWidget() {
  if (kDebugMode) return;
  ErrorWidget.builder = (details) => const _FriendlyErrorBox();
}

class _FriendlyErrorBox extends StatelessWidget {
  const _FriendlyErrorBox();

  @override
  Widget build(BuildContext context) {
    // ErrorWidget có thể nằm ngoài Localizations → lấy bản dịch không cần context.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFFF5F6F8),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              currentL10n().errWidgetFailed,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Color(0xFF5A6472)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Cờ đánh dấu đã dọn keychain còn sót của lần cài trước. Nằm ở
/// SharedPreferences, trong khi thứ nó bảo vệ nằm ở kho bảo mật (Keychain trên
/// Apple, tệp mã hoá DPAPI trên Windows) — hai kho ĐỘC LẬP, gỡ app chỉ xoá kho
/// thứ nhất.
const String _residualKeychainWipedKey = 'is_first_run';

/// Xoá keychain còn sót lại của lần cài trước — đúng MỘT lần sau khi cài lại.
///
/// Điểm chết người: nếu ghi cờ thất bại (đĩa đầy, thư mục prefs không ghi được,
/// profile roaming không sync) thì mọi lần khởi động sau đều bị coi là "lần
/// đầu" → `deleteAll()` chạy lại → **người dùng mất phiên đăng nhập mỗi lần mở
/// app**, đúng triệu chứng "đăng nhập vào rồi bị văng ra" chỉ xảy ra trên vài
/// máy. Vì vậy ghi và ĐỌC LẠI cờ trước; chỉ khi chắc chắn cờ đã bám mới cho
/// phép xoá.
Future<void> _wipeResidualKeychainOnFirstRun() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_residualKeychainWipedKey) ?? true)) return;

    await prefs.setBool(_residualKeychainWipedKey, false);
    await prefs.reload();
    if (prefs.getBool(_residualKeychainWipedKey) ?? true) {
      DiagLog.log(
        '[AUTH] không ghi được cờ "$_residualKeychainWipedKey" — BỎ QUA dọn '
        'keychain để không xoá phiên đăng nhập ở mọi lần khởi động',
      );
      return;
    }

    await appSecureStorage.deleteAll();
    DiagLog.log('[AUTH] đã dọn keychain còn sót của lần cài trước (một lần).');
  } catch (e) {
    DiagLog.log('[AUTH] dọn keychain còn sót thất bại: $e');
  }
}

/// Không đọc được màn hình thì mở cửa sổ ở khung đã lưu, không chặn khởi động.
Future<List<Rect>> _visibleScreenAreas() async {
  try {
    return await readVisibleScreenAreas();
  } catch (e) {
    DiagLog.log('[WINDOW] không đọc được vùng màn hình: $e');
    return const [];
  }
}

/// Engine đang chạy là cửa sổ xem ảnh riêng hay cửa sổ chính.
Future<bool> _isMediaViewerWindow() async {
  if (kIsWeb ||
      !(io.Platform.isWindows || io.Platform.isMacOS || io.Platform.isLinux)) {
    return false;
  }
  try {
    final window = await WindowController.fromCurrentEngine();
    return MediaWindowProtocol.isMediaViewerWindow(window.arguments);
  } catch (_) {
    // Plugin đa cửa sổ không trả lời → chắc chắn không phải cửa sổ phụ do
    // chính nó tạo ra.
    return false;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MouseTrackerWatchdog.install();
  KeyboardStateWatchdog.install();
  _installCrashDiagnostics();
  _installFriendlyErrorWidget();

  // Cùng một `main()` chạy cho mọi cửa sổ desktop. Cửa sổ xem ảnh riêng
  // (Feature 038) phải rẽ nhánh TRƯỚC mọi khởi tạo của cửa sổ chính: nó không
  // được dựng khay hệ thống, chặn nút đóng của cửa sổ chính, mở Hive hay ghi
  // mốc "APP START".
  if (await _isMediaViewerWindow()) {
    await runMediaViewerWindow();
    return;
  }

  // Mốc khởi động phải là việc ĐẦU TIÊN sau khi binding sẵn sàng. Trước đây nó
  // nằm cuối chuỗi khởi tạo, nên máy nào chết giữa chừng thì log trắng trơn và
  // không phân biệt được "chưa kịp chạy" với "chạy rồi mới chết".
  if (!kIsWeb &&
      (io.Platform.isWindows || io.Platform.isMacOS || io.Platform.isLinux)) {
    DiagLog.log(
      '===== APP START ${DateTime.now()} — '
      'os=${io.Platform.operatingSystemVersion} log: ${DiagLog.filePath}',
    );
    StartupGuard.loadPreviousRun();
    // Phiên bản đi sau mốc khởi động và cố ý KHÔNG await: mốc phải là dòng đầu
    // tiên, còn số bản thì đọc qua platform channel nên không được phép chặn
    // chuỗi khởi tạo. Trước đây số này lấy từ --dart-define mà CI không truyền,
    // nên mọi bản đều ghi "1.0.0+2" và log gửi về không xác định được bản nào.
    readAppVersion().then(
      (version) => DiagLog.log(
        '[VERSION] bản đang chạy: ${version ?? 'không đọc được'}',
      ),
    );
  }

  if (!kIsWeb && (io.Platform.isAndroid || io.Platform.isIOS)) {
    // Giao diện mobile chỉ thiết kế cho chiều dọc — xoay ngang làm vỡ layout.
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    useSystemPhotoPickerOnAndroid();
    try {
      await Firebase.initializeApp();
      debugPrint('Firebase initialized in main() successfully.');
    } catch (e) {
      debugPrint('Failed to initialize Firebase in main(): $e');
    }
    // Tạo sẵn Android notification channel ngay khi khởi động, độc lập với
    // đăng nhập. Nếu để tạo muộn (sau login), FCM notification payload gửi tới
    // máy đã terminated sẽ bị Android bỏ qua vì channel chưa tồn tại.
    await NotificationService.ensureAndroidNotificationChannel();
    // Tương ứng bên iOS: chuông riêng phải nằm sẵn trong Library/Sounds trước
    // khi có push đầu tiên, nếu không hệ điều hành phát chuông mặc định.
    await NotificationService.installIosMessageSound();
  }

  // Dọn dẹp keychain cũ nếu gỡ ứng dụng và cài đặt lại (Residual Keychain)
  if (!kIsWeb) {
    await _wipeResidualKeychainOnFirstRun();
  }

  if (kIsWeb) {
    await Hive.initFlutter();
  } else {
    try {
      final appDir = await getApplicationSupportDirectory();
      final dbDir = io.Directory(
        path.join(
          appDir.path,
          hiveDirectoryName(
            isDebugBuild: kDebugMode,
            isMacOS: io.Platform.isMacOS,
          ),
        ),
      );
      if (!await dbDir.exists()) {
        await dbDir.create(recursive: true);
      }
      Hive.init(dbDir.path);
    } catch (e) {
      debugPrint(
        'Failed to initialize Hive in Application Support: $e. Falling back to default.',
      );
      await Hive.initFlutter();
    }
  }

  // Khởi tạo và cấu hình window_manager cho Desktop
  if (!kIsWeb &&
      (io.Platform.isMacOS || io.Platform.isWindows || io.Platform.isLinux)) {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);

    // Icon khay chạm vào shell của Windows — đổ vỡ ở tầng native là mất cả
    // tiến trình. App thiếu nó vẫn dùng được bình thường, nên cho phép bỏ qua
    // thay vì chết.
    await StartupGuard.run('tray', DesktopTrayManager.initialize);

    final prefs = await SharedPreferences.getInstance();
    final placement = restoreMainWindowPlacement(
      prefs,
      visibleAreas: await _visibleScreenAreas(),
    );
    final position = placement.position;

    WindowOptions windowOptions = WindowOptions(
      size: placement.size,
      // Đủ nhỏ để thu về chế độ một khung (danh sách HOẶC chat) kiểu Zalo PC —
      // xem Breakpoints.desktopSinglePaneBelow.
      minimumSize: const Size(420, 520),
      center: position == null,
      title: "ViVi Chat",
      skipTaskbar: false,
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      if (position != null) await windowManager.setPosition(position);
      await windowManager.show();
      await windowManager.focus();
    });
  }

  // Trên web, mặc định right-click sẽ trigger context menu của trình duyệt
  // (Back / Reload / Inspect / Save As…). Vì app dùng right-click để mở
  // context menu riêng cho tin nhắn, cần tắt menu của trình duyệt sớm để
  // không hiển thị chồng lên menu app. Trên non-web, gọi này là no-op.
  if (kIsWeb) {
    BrowserContextMenu.disableContextMenu();
  }

  // Khởi tạo LocalCacheService và mở Box sớm để tối ưu hóa truy cập cache đồng bộ
  final cacheService = LocalCacheService();
  await cacheService.init();
  DiagLog.log('[STEP] xong "cache" — chuẩn bị dựng giao diện');

  runApp(
    ProviderScope(
      overrides: [localCacheServiceProvider.overrideWithValue(cacheService)],
      child: const ChatApp(),
    ),
  );
}
