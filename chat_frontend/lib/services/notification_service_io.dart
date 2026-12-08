import 'dart:io' as io;
import 'dart:ui' as ui;
import 'package:app_icon_badge/app_icon_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../core/utils/diag_log.dart';
import '../core/utils/startup_guard.dart';
import 'notification_channels.dart';
import '../core/l10n/current_l10n.dart';

/// Ngưỡng chờ tải ảnh đại diện người gửi cho notification. Vượt ngưỡng này
/// PHẢI bỏ qua ảnh và hiển thị notification ngay — không được để một tính
/// năng trang trí (avatar) làm trễ/mất thông báo tin nhắn thật (FR-006).
const Duration _avatarFetchTimeout = Duration(seconds: 2);

/// Tỉ lệ avatar chiếm trong khung `appLogoOverride` của Windows Toast — phần
/// còn lại để trong suốt. Windows tự co ảnh vừa khít khung (kích thước khung
/// do hệ điều hành quyết định, Toast API không có tham số nào chỉnh trực
/// tiếp), nên đây là cách duy nhất để avatar trông nhỏ lại trong khung cố
/// định đó: chừa viền trong suốt quanh avatar trước khi đưa cho Windows.
const double _windowsLogoAvatarScale = 0.62;

/// Vẽ avatar thành hình tròn thu nhỏ giữa một khung vuông trong suốt, dành
/// riêng cho Windows Toast (`appLogoOverride`) — xem [_windowsLogoAvatarScale].
///
/// Phải TỰ bo tròn ở đây chứ không dựa vào `WindowsImageCrop.circle`: thuộc
/// tính đó cắt theo vòng tròn nội tiếp TOÀN BỘ khung ảnh, mà khung này đã có
/// viền trong suốt bao quanh, nên vòng tròn của Windows chỉ cắt vào vùng
/// trong suốt và avatar bên trong vẫn hiện ra vuông.
///
/// Ảnh nguồn không vuông được cắt giữa (center-crop) trước khi bo tròn để
/// không bị méo. Lỗi gì cũng trả `null` để caller dùng lại ảnh gốc — bước làm
/// đẹp này không được phép làm mất avatar (FR-006 áp dụng chung tinh thần).
@visibleForTesting
Future<io.File?> roundAvatarForWindowsLogo(io.File source) async {
  ui.Image? decoded;
  ui.Image? rounded;
  try {
    final bytes = await source.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    decoded = (await codec.getNextFrame()).image;
    codec.dispose();

    final frameSide = decoded.width > decoded.height
        ? decoded.width
        : decoded.height;
    final avatarSide = frameSide * _windowsLogoAvatarScale;
    final inset = (frameSide - avatarSide) / 2;
    final destination = ui.Rect.fromLTWH(inset, inset, avatarSide, avatarSide);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.clipPath(ui.Path()..addOval(destination), doAntiAlias: true);
    canvas.drawImageRect(
      decoded,
      _centerSquareOf(decoded),
      destination,
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    rounded = await recorder.endRecording().toImage(frameSide, frameSide);

    final pngData = await rounded.toByteData(format: ui.ImageByteFormat.png);
    if (pngData == null) return null;

    final outFile = io.File('${source.path}_windows_logo.png');
    await outFile.writeAsBytes(pngData.buffer.asUint8List());
    return outFile;
  } catch (e) {
    debugPrint('Failed to round avatar for Windows logo override: $e');
    return null;
  } finally {
    decoded?.dispose();
    rounded?.dispose();
  }
}

/// Vùng vuông lớn nhất ở giữa [image] — nguồn cắt để avatar chữ nhật không bị
/// bóp méo khi vẽ vào khung tròn.
ui.Rect _centerSquareOf(ui.Image image) {
  final side = image.width < image.height ? image.width : image.height;
  return ui.Rect.fromLTWH(
    (image.width - side) / 2,
    (image.height - side) / 2,
    side.toDouble(),
    side.toDouble(),
  );
}

/// Seam để test (`test/services/notification_service_io_test.dart`) thay bằng
/// fake không chạm mạng thật — mô phỏng lỗi tải hoặc treo quá timeout mà
/// không cần đợi thời gian thật hay có kết nối mạng. Sản phẩm luôn dùng giá
/// trị mặc định (`DefaultCacheManager`); KHÔNG gán lại ngoài test.
@visibleForTesting
Future<io.File> Function(String avatarUrl) avatarCacheFetcher = (avatarUrl) =>
    DefaultCacheManager().getSingleFile(avatarUrl);

/// Cầu nối sang `CommunicationNotificationHandler.swift` (macOS) — hiển thị
/// avatar người gửi đúng vị trí icon app trong Notification Center kiểu
/// Zalo/Viber, thay vì thumbnail nhỏ bên phải của `UNNotificationAttachment`
/// thông thường. Chỉ macOS mới có do đây là API riêng của Apple
/// (Communication Notifications).
const MethodChannel _macOSCommunicationNotificationChannel = MethodChannel(
  'app/macos_communication_notification',
);

/// Thử hiển thị qua Communication Notifications (macOS 12+ và cần
/// capability đã ký đúng — xem CommunicationNotificationHandler.swift). Trả
/// `false` ở BẤT KỲ lý do nào (macOS cũ hơn, thiếu entitlement, kênh lỗi...)
/// để caller tự vẽ theo đường `flutter_local_notifications` cũ — một cách
/// hiển thị đẹp hơn không chạy được KHÔNG được phép làm mất/trễ thông báo
/// (FR-006).
Future<bool> _tryShowMacOSCommunicationNotification({
  required int id,
  required String title,
  required String body,
  required String? chatId,
  required String? avatarPath,
}) async {
  if (!io.Platform.isMacOS || chatId == null) return false;
  try {
    final handled = await _macOSCommunicationNotificationChannel
        .invokeMethod<bool>('show', {
          'id': id,
          'title': title,
          'body': body,
          'chatId': chatId,
          'avatarPath': avatarPath,
          // Desktop luôn tắt tiếng hệ thống — app tự phát chuông riêng qua
          // audioplayers (xem global_chat_listener), khớp với presentSound:
          // false đã hard-code cho nhánh macOS ở showLocalNotification.
          'silent': true,
        });
    return handled ?? false;
  } catch (e) {
    debugPrint(
      'Communication Notification (macOS) thất bại, dùng đường cũ: $e',
    );
    return false;
  }
}

final notificationServiceProvider = Provider<NotificationService>((ref) {
  final service = NotificationService();
  service.init();
  return service;
});

/// Cache đường dẫn cục bộ của ảnh mặc định (FR-007) sau lần xuất đầu tiên —
/// tránh đọc lại rootBundle mỗi lần thiếu avatar. Biến top-level (không phải
/// field của [NotificationService]) vì background isolate của FCM
/// (`push_notification_manager.dart`) tự tạo `FlutterLocalNotificationsPlugin`
/// riêng, không dùng chung instance với isolate chính — nhưng vẫn cần dùng
/// chung logic tải/fallback avatar để không nhân bản (Nguyên tắc IV).
io.File? _defaultAvatarFile;

/// Ảnh mặc định khi không có avatar hợp lệ (FR-007 — theo Clarification: dùng
/// icon ứng dụng chung, không cố tái tạo kiểu "chữ cái đầu + màu nền" của UI).
/// macOS/Windows yêu cầu file path thật, không nhận asset bundle trực tiếp,
/// nên xuất `assets/app_icon.png` ra file cục bộ một lần rồi dùng lại đường
/// dẫn đó cho mọi notification thiếu avatar.
Future<io.File?> _resolveDefaultAvatarFile() async {
  final cached = _defaultAvatarFile;
  if (cached != null) return cached;
  try {
    final bytes = await rootBundle.load('assets/app_icon.png');
    final dir = await getTemporaryDirectory();
    final file = io.File(
      '${dir.path}${io.Platform.pathSeparator}notification_default_avatar.png',
    );
    await file.writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    _defaultAvatarFile = file;
    return file;
  } catch (e) {
    debugPrint('Failed to extract default notification avatar: $e');
    return null;
  }
}

/// Tải avatar người gửi về file cục bộ, có cache theo URL (qua
/// `DefaultCacheManager` — tin liên tiếp của cùng người gửi không tải lại) và
/// ngưỡng thời gian [_avatarFetchTimeout]. KHÔNG BAO GIỜ throw ra ngoài —
/// thiếu/lỗi/timeout đều rơi về ảnh mặc định (FR-006, FR-007).
///
/// Dùng chung bởi [NotificationService.showLocalNotification] (isolate chính)
/// và background handler FCM trong `push_notification_manager.dart` (isolate
/// riêng khi app bị kill) — hai nơi duy nhất vẽ local notification trên
/// Android/macOS/Windows.
Future<io.File?> loadAvatarFileForNotification(String? avatarUrl) async {
  if (avatarUrl == null || avatarUrl.isEmpty) {
    return _resolveDefaultAvatarFile();
  }
  try {
    return await avatarCacheFetcher(avatarUrl).timeout(_avatarFetchTimeout);
  } catch (e) {
    debugPrint('Failed to load avatar for notification ($avatarUrl): $e');
    return _resolveDefaultAvatarFile();
  }
}

class NotificationService {
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  /// Kênh tới runner Windows: huy hiệu số chưa đọc trên icon taskbar và truy
  /// vấn AppUserModelID thật. Phải trùng tên đăng ký ở flutter_window.cpp.
  static const MethodChannel _windowsTaskbarChannel = MethodChannel(
    'app/windows_taskbar',
  );

  /// AppUserModelID dùng khi app chạy dạng .exe rời (chưa đóng gói MSIX).
  /// Bản đóng gói bỏ qua giá trị này — xem [_resolveWindowsAppUserModelId].
  static const String _unpackagedWindowsAumid = 'com.vivichat.app';

  /// Lượt [init] đang chạy — [consumeLaunchPayload] phải đợi nó xong: trên
  /// Windows, plugin NÉM StateError nếu bị hỏi launch details trước khi
  /// initialize, và payload của cú tap mở app sẽ mất lặng lẽ.
  Future<void>? _initialization;

  /// Được gọi khi người dùng tap vào một local notification (payload = chatId).
  /// Bên push (PushNotificationManager) gán để điều hướng vào màn hình chat.
  /// Android gửi data-only nên thông báo là local notification tự vẽ, KHÔNG đi
  /// qua onMessageOpenedApp của FCM — đây là đường tap duy nhất cho tin nhắn.
  void Function(String chatId)? onNotificationTap;
  // ReleaseMode.stop: giữ player ở trạng thái đã nạp sau khi phát xong (không
  // giải phóng tài nguyên native) để lần phát kế tiếp không phải re-prepare.
  final AudioPlayer _audioPlayer = AudioPlayer()
    ..setReleaseMode(ReleaseMode.stop);

  /// Đăng ký sẵn Android notification channel ngay khi app khởi động, độc lập
  /// với việc đăng nhập. Cần thiết vì khi app đã bị terminated, FCM notification
  /// payload được HỆ ĐIỀU HÀNH hiển thị trực tiếp (không chạy code Dart) và sẽ
  /// bị bỏ qua nếu channel chưa tồn tại. Idempotent — gọi lại nhiều lần vô hại.
  static Future<void> ensureAndroidNotificationChannel() async {
    if (kIsWeb || !io.Platform.isAndroid) return;
    try {
      final l10n = currentL10n();
      final androidChannel = AndroidNotificationChannel(
        messagesNotificationChannelId,
        l10n.settingsMessages,
        description: l10n.notifChannelMessagesDesc,
        importance: Importance.max,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound(
          androidMessageSoundResource,
        ),
        enableVibration: true,
      );
      final silentChannel = AndroidNotificationChannel(
        silentMessagesNotificationChannelId,
        l10n.notifChannelMessagesSilent,
        description: l10n.notifChannelMessagesSilentDesc,
        importance: Importance.max,
        playSound: false,
        enableVibration: true,
      );
      final androidPlugin = FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(androidChannel);
      await androidPlugin?.createNotificationChannel(silentChannel);
      // Kênh đời cũ vẫn nằm lại trong Cài đặt hệ thống của máy đã cài bản trước
      // (kèm chuông cũ) — xoá đi để người dùng không thấy hai mục "Tin nhắn"
      // trùng tên và không chỉnh nhầm vào kênh đã ngừng dùng.
      for (final legacyChannelId in legacyMessagesNotificationChannelIds) {
        await androidPlugin?.deleteNotificationChannel(
          channelId: legacyChannelId,
        );
      }
      debugPrint('NotificationService: Android channel ensured at startup.');
    } catch (e) {
      debugPrint('Failed to ensure Android notification channel: $e');
    }
  }

  /// Chép chuông tin nhắn từ asset Flutter sang `Library/Sounds` của container
  /// app trên iOS — nơi DUY NHẤT ngoài bundle mà hệ điều hành chịu tìm file
  /// chuông cho cả local notification lẫn push từ APNs.
  ///
  /// Làm ở runtime thay vì nhúng file vào target Runner trong Xcode để chuông
  /// chỉ tồn tại một bản nguồn (`assets/sounds/`), khỏi lệch giữa hai nơi.
  /// Ghi đè mỗi lần khởi động: rẻ (file ~280KB) và tự cập nhật khi bản mới đổi
  /// chuông, không cần cờ version. Lỗi gì cũng nuốt — thiếu file thì iOS lùi về
  /// chuông mặc định, thông báo vẫn hiện (FR-006).
  static Future<void> installIosMessageSound() async {
    if (kIsWeb || !io.Platform.isIOS) return;
    try {
      final soundsDir = io.Directory(
        '${(await getLibraryDirectory()).path}/Sounds',
      );
      if (!await soundsDir.exists()) {
        await soundsDir.create(recursive: true);
      }
      final data = await rootBundle.load(
        'assets/sounds/$iosMessageSoundFileName',
      );
      await io.File(
        '${soundsDir.path}/$iosMessageSoundFileName',
      ).writeAsBytes(data.buffer.asUint8List(), flush: true);
      debugPrint('NotificationService: iOS message sound installed.');
    } catch (e) {
      debugPrint('Failed to install iOS message sound: $e');
    }
  }

  Future<void> init() {
    return _initialization ??= _init();
  }

  Future<void> _init() async {
    if (kIsWeb) return;
    DiagLog.log('[STEP] bắt đầu "notification_init"');

    // Trên Android, AudioPlayer không set context sẽ phát trên luồng MEDIA →
    // bị câm khi âm lượng nhạc để nhỏ/0 dù chuông máy vẫn bật. Ép phát trên
    // luồng NOTIFICATION (giống chuông cuộc gọi ở CallController) để tiếng báo
    // tin nhắn không phụ thuộc âm lượng media. iOS dùng playback + mixWithOthers
    // để không cắt audio khác và không cần quyền micro.
    if (io.Platform.isAndroid || io.Platform.isIOS) {
      try {
        await _audioPlayer.setAudioContext(
          AudioContext(
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playback,
              options: const {AVAudioSessionOptions.mixWithOthers},
            ),
            android: const AudioContextAndroid(
              contentType: AndroidContentType.sonification,
              usageType: AndroidUsageType.notification,
              audioFocus: AndroidAudioFocus.gainTransientMayDuck,
            ),
          ),
        );
      } catch (e) {
        debugPrint('Failed to set message-sound audio context: $e');
      }
    }

    try {
      final initializationSettings = InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: const DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        ),
        macOS: const DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        ),
        linux: const LinuxInitializationSettings(
          defaultActionName: 'Open notification',
        ),
        windows: WindowsInitializationSettings(
          appName: 'ViVi Chat',
          appUserModelId: await _resolveWindowsAppUserModelId(),
          guid: 'b25c9a40-9d93-49fd-a4bb-c56311776a29',
          // Logo hiển thị trên toast Windows. Trỏ tới asset đã bundle theo đường
          // dẫn tuyệt đối cạnh exe (Flutter đóng gói asset ở data/flutter_assets).
          iconPath: _windowsToastIconPath(),
        ),
      );

      // Bước native nặng nhất của cả quá trình khởi động trên Windows: đăng ký
      // danh tính app với hệ thống thông báo (WinRT) và tạo shortcut Start Menu.
      // Đổ vỡ ở đây giết cả tiến trình — `try/catch` bên ngoài không đỡ được —
      // nên phải đi qua chốt để lần mở sau còn bỏ qua được mà vào app.
      await StartupGuard.run('windows_notifications', () async {
        await _localNotifications.initialize(
          settings: initializationSettings,
          onDidReceiveNotificationResponse:
              (NotificationResponse response) async {
                // Restore and focus app window on clicking notification (desktop)
                if (io.Platform.isMacOS ||
                    io.Platform.isWindows ||
                    io.Platform.isLinux) {
                  await windowManager.show();
                  await windowManager.focus();
                }
                // Điều hướng vào đúng hội thoại theo payload (chatId). Áp dụng
                // khi app đang ở nền và người dùng tap thông báo để quay lại.
                final chatId = response.payload;
                if (chatId != null && chatId.isNotEmpty) {
                  onNotificationTap?.call(chatId);
                }
              },
        );
      });

      // Đăng ký chủ động Android Notification Channel có độ ưu tiên cao.
      await ensureAndroidNotificationChannel();
    } catch (e) {
      debugPrint('Failed to initialize local notifications: $e');
    }
  }

  /// AppUserModelID để đăng ký toast trên Windows.
  ///
  /// Bản .exe rời không có danh tính gói nên phải tự khai một AUMID
  /// ([_unpackagedWindowsAumid]) — plugin sẽ tạo shortcut Start Menu mang ID đó
  /// để Windows nhận diện nguồn toast.
  ///
  /// Bản đóng gói MSIX thì Windows đã cấp sẵn AUMID theo `identity_name`. Khai
  /// đè một ID tự chọn lên bản đóng gói khiến Windows coi toast thuộc về app
  /// khác và **nuốt im lặng**, nên phải hỏi runner lấy ID thật.
  Future<String> _resolveWindowsAppUserModelId() async {
    if (kIsWeb || !io.Platform.isWindows) return _unpackagedWindowsAumid;
    try {
      final packageAumid = await _windowsTaskbarChannel.invokeMethod<String>(
        'getPackageAppUserModelId',
      );
      if (packageAumid != null && packageAumid.isNotEmpty) {
        DiagLog.log('[TOAST] dùng AUMID của gói MSIX: $packageAumid');
        return packageAumid;
      }
    } catch (e) {
      // Runner cũ chưa có method này → coi như bản chưa đóng gói.
      debugPrint('Failed to read package AUMID, falling back: $e');
    }
    return _unpackagedWindowsAumid;
  }

  /// Đường dẫn tuyệt đối tới logo dùng cho toast Windows. Flutter đóng gói asset
  /// ở `<thư mục exe>/data/flutter_assets/<asset>`. Trả null nếu không phải
  /// Windows (nền tảng khác không dùng iconPath).
  String? _windowsToastIconPath() {
    if (kIsWeb || !io.Platform.isWindows) return null;
    try {
      final exeDir = io.File(io.Platform.resolvedExecutable).parent.path;
      final sep = io.Platform.pathSeparator;
      return '$exeDir${sep}data${sep}flutter_assets${sep}assets${sep}app_icon.png';
    } catch (_) {
      return null;
    }
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    try {
      if (io.Platform.isAndroid || io.Platform.isIOS) {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        return settings.authorizationStatus == AuthorizationStatus.authorized;
      }
      return true; // Desktop doesn't block dynamic permission request APIs in normal run
    } catch (e) {
      debugPrint('Failed to request permission on mobile: $e');
      return false;
    }
  }

  /// Đặt số tin chưa đọc lên icon app (điện thoại) hoặc dock/taskbar + tiêu đề
  /// cửa sổ (desktop).
  Future<void> updateAppBadge(int count) async {
    if (kIsWeb) return;
    if (io.Platform.isAndroid || io.Platform.isIOS) {
      await _setMobileIconBadge(count);
      return;
    }
    final isDesktop =
        io.Platform.isMacOS || io.Platform.isWindows || io.Platform.isLinux;
    if (!isDesktop) return;

    DiagLog.log(
      '[BADGE] updateAppBadge count=$count os=${io.Platform.operatingSystem}',
    );

    // Tiêu đề cửa sổ: chỉ báo số chưa đọc hoạt động trên MỌI desktop
    // (Windows/Linux/macOS đều hỗ trợ setTitle). Tách riêng để lỗi ở dock badge
    // bên dưới không nuốt mất phần cập nhật tiêu đề.
    try {
      await windowManager.setTitle(
        count > 0 ? 'ViVi Chat ($count)' : 'ViVi Chat',
      );
      if (_firstBadgeUpdate) DiagLog.log('[BADGE] setTitle xong');
    } catch (e) {
      debugPrint('Failed to update window title on desktop: $e');
    }

    // Dock badge (số nổi trên icon): chỉ macOS được window_manager hỗ trợ. Gọi
    // trên Windows/Linux sẽ ném MissingPluginException — trước đây lỗi này chặn
    // luôn setTitle ở trên khiến Windows không có chỉ báo nào.
    if (io.Platform.isMacOS) {
      try {
        await windowManager.setBadgeLabel(count > 0 ? '$count' : null);
      } catch (e) {
        debugPrint('Failed to set macOS dock badge: $e');
      }
    }

    // Windows: window_manager không hỗ trợ badge, nhưng runner tự vẽ số chưa
    // đọc vào overlay icon taskbar qua ITaskbarList3::SetOverlayIcon. Cách này
    // chạy cả ở bản .exe rời lẫn bản đóng gói MSIX.
    if (io.Platform.isWindows) {
      await _setWindowsTaskbarBadge(count);
    }
    _firstBadgeUpdate = false;
  }

  /// Lúc app đang mở thì không push nào hạ được số trên icon: iOS bỏ qua
  /// `aps.badge` của push tới app tiền cảnh. Trên Android lời gọi này chỉ có
  /// tác dụng với launcher nhận số trực tiếp (Samsung…); các máy khác theo
  /// thông báo trên khay. Lỗi ở đây không được lan ra — badge chỉ là chỉ báo phụ.
  Future<void> _setMobileIconBadge(int count) async {
    try {
      await AppIconBadge.setCount(count);
    } catch (e) {
      debugPrint('Failed to set app icon badge on mobile: $e');
    }
  }

  /// Lần gọi đầu tiên trong phiên; các mốc chẩn đoán chỉ ghi ở lần này để không
  /// làm ngập nhật ký mỗi khi số tin chưa đọc thay đổi.
  bool _firstBadgeUpdate = true;

  /// Huy hiệu taskbar đã bị tắt vì làm app chết ở lần mở trước.
  bool _taskbarBadgeDisabled = false;

  /// Vẽ số chưa đọc lên icon taskbar qua runner (`ITaskbarList3::SetOverlayIcon`).
  ///
  /// Lần gọi đầu đi qua chốt an toàn: đây là **mã COM tự viết trong runner**,
  /// chạm xuống Windows ngay sau khi giao diện dựng xong, và là lệnh cuối cùng
  /// trước điểm chết trên máy Windows đang lỗi. Đổ vỡ trong COM giết cả tiến
  /// trình, `try/catch` của Dart không đỡ được.
  Future<void> _setWindowsTaskbarBadge(int count) async {
    if (_taskbarBadgeDisabled) return;

    if (!_firstBadgeUpdate) {
      try {
        await _windowsTaskbarChannel.invokeMethod('setBadgeCount', {
          'count': count,
        });
      } catch (e) {
        debugPrint('Failed to set Windows taskbar badge: $e');
      }
      return;
    }

    final ok = await StartupGuard.run('taskbar_badge', () async {
      await _windowsTaskbarChannel.invokeMethod('setBadgeCount', {
        'count': count,
      });
    });
    // Hỏng ngay lần đầu thì các lần sau cũng hỏng — thôi hẳn, đỡ gọi vô ích.
    if (!ok) _taskbarBadgeDisabled = true;
  }

  Future<void> playMessageSound() async {
    if (kIsWeb) return;
    try {
      // ReleaseMode.stop (đặt ở field khởi tạo) đảm bảo play() luôn phát lại từ
      // đầu ở mọi lần gọi. Không dùng stop() thủ công ở đây vì nó ném lỗi ở lần
      // phát đầu (player chưa có source) và sẽ chặn play() bên dưới.
      // audioplayers relative path from assets/ is sounds/message_notification.wav
      await _audioPlayer.play(AssetSource('sounds/message_notification.wav'));
    } catch (e) {
      debugPrint('Error playing message sound: $e');
    }
  }

  /// Tin nhắn ứng với thông báo đang hiển thị của mỗi hội thoại. Mỗi hội thoại
  /// chỉ có một thông báo (id dẫn xuất từ chatId, thông báo mới ghi đè cũ) nên
  /// một entry là đủ để biết thông báo hiện tại nói về tin nào.
  final Map<String, String> _lastNotifiedMessageIdByChat = {};

  Future<void> showLocalNotification(
    String title,
    String body, {
    String? chatId,
    String? messageId,
    bool silent = false,
    String? avatarUrl,
    // Khoá gom thông báo. Mặc định mỗi hội thoại một thông báo (cái mới đè cái
    // cũ) — đúng cho tin nhắn. Nhắc hẹn truyền khoá riêng để không đè thông báo
    // tin nhắn của cùng hội thoại và ngược lại.
    String? notificationTag,
    // Số tin chưa đọc của hội thoại mà thông báo này đại diện — chỉ Android
    // dùng. Launcher không cho app tự đặt số (Oppo, Xiaomi, Samsung ở chế độ
    // số…) cộng số trên từng thông báo để ra số trên icon; bỏ trống thì thông
    // báo tính là 1.
    int? unreadCount,
  }) async {
    if (kIsWeb) return;
    if (chatId != null && messageId != null) {
      _lastNotifiedMessageIdByChat[chatId] = messageId;
    }

    try {
      final avatarFile = await loadAvatarFileForNotification(avatarUrl);

      final String? idSeed = notificationTag ?? chatId;
      final int id = idSeed != null
          ? idSeed.hashCode.abs().remainder(100000)
          : DateTime.now().millisecondsSinceEpoch.remainder(100000);

      if (await _tryShowMacOSCommunicationNotification(
        id: id,
        title: title,
        body: body,
        chatId: chatId,
        avatarPath: avatarFile?.path,
      )) {
        DiagLog.log(
          '[TOAST] show id=$id title="$title" platform=macos (communication notification)',
        );
        return;
      }

      final androidLargeIcon = avatarFile != null
          ? FilePathAndroidBitmap(avatarFile.path)
          : null;
      final darwinAttachments = avatarFile != null
          ? [DarwinNotificationAttachment(avatarFile.path)]
          : const <DarwinNotificationAttachment>[];
      // placement: appLogoOverride thay HẲN icon app bằng ảnh này — đúng kiểu
      // Zalo/Viber (avatar nằm ở vị trí icon app), khác với để trống placement
      // (Windows chỉ vẽ ảnh nhỏ dưới nội dung, không nổi bật). Không cần
      // entitlement/tài khoản trả phí như macOS — đây là tham số công khai của
      // Windows Toast. Hình tròn do roundAvatarForWindowsLogo tự vẽ; crop bên
      // dưới chỉ là lưới an toàn cho nhánh vẽ lỗi (dùng lại ảnh gốc chưa bo).
      io.File? windowsAvatarFile = avatarFile;
      if (io.Platform.isWindows && avatarFile != null) {
        windowsAvatarFile =
            await roundAvatarForWindowsLogo(avatarFile) ?? avatarFile;
      }
      final windowsImages = windowsAvatarFile != null
          ? [
              WindowsImage(
                Uri.file(windowsAvatarFile.path),
                altText: currentL10n().notifSenderAvatarAlt,
                placement: WindowsImagePlacement.appLogoOverride,
                crop: WindowsImageCrop.circle,
              ),
            ]
          : const <WindowsImage>[];

      // Desktop (macOS/Windows/Linux): tắt tiếng của thông báo hệ thống. App tự
      // phát chuông riêng qua audioplayers (xem global_chat_listener) nên nếu để
      // OS phát nữa sẽ nghe đúp tiếng. Mobile (iOS/Android) vẫn để OS phát vì khi
      // app bị suspend/killed chỉ còn push notification lo tiếng.
      final notificationDetails = NotificationDetails(
        android: AndroidNotificationDetails(
          silent
              ? silentMessagesNotificationChannelId
              : messagesNotificationChannelId,
          silent
              ? currentL10n().notifChannelMessagesSilent
              : currentL10n().settingsMessages,
          channelDescription: currentL10n().notifChannelMessagesDesc,
          importance: Importance.max,
          priority: Priority.high,
          playSound: !silent,
          // Chỉ có tác dụng ở lần TẠO kênh; kênh đã tồn tại thì Android lấy
          // chuông đã khoá của kênh. Đặt ở đây để nhánh vẽ notification trước
          // khi ensureAndroidNotificationChannel kịp chạy vẫn tạo đúng kênh.
          sound: silent
              ? null
              : const RawResourceAndroidNotificationSound(
                  androidMessageSoundResource,
                ),
          largeIcon: androidLargeIcon,
          number: unreadCount,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: !silent,
          sound: silent ? null : iosMessageSoundFileName,
          attachments: darwinAttachments,
        ),
        macOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: false,
          attachments: darwinAttachments,
        ),
        linux: const LinuxNotificationDetails(suppressSound: true),
        windows: WindowsNotificationDetails(
          audio: WindowsNotificationAudio.silent(),
          images: windowsImages,
        ),
      );

      DiagLog.log(
        '[TOAST] show id=$id title="$title" platform=${io.Platform.operatingSystem}',
      );
      await _localNotifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        // payload = chatId để tap thông báo mở đúng hội thoại.
        payload: chatId,
      );
      DiagLog.log('[TOAST] show() completed OK for id=$id');
    } catch (e, st) {
      DiagLog.log('[TOAST] Error showing local notification: $e\n$st');
    }
  }

  /// Trả về `chatId` (payload) nếu app được MỞ bằng cú tap vào local
  /// notification lúc đang ở trạng thái killed. Chỉ có ý nghĩa gọi một lần khi
  /// khởi động; các lần tap khi app còn sống đi qua [onNotificationTap].
  Future<String?> consumeLaunchPayload() async {
    if (kIsWeb) return null;
    try {
      await _initialization;
      final details = await _localNotifications
          .getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp ?? false) {
        return details!.notificationResponse?.payload;
      }
    } catch (e) {
      debugPrint('Error reading notification launch details: $e');
    }
    return null;
  }

  Future<void> cancelNotification(String chatId) async {
    if (kIsWeb) return;
    _lastNotifiedMessageIdByChat.remove(chatId);
    try {
      final int id = chatId.hashCode.abs().remainder(100000);
      await _localNotifications.cancel(id: id);
    } catch (e) {
      debugPrint('Error cancelling notification: $e');
    }
  }

  /// Gỡ thông báo của [chatId] nếu nó đang nói về [messageId] — dùng khi tin đó
  /// vừa bị thu hồi, để nội dung đã thu hồi không còn nằm ở trung tâm thông báo.
  /// Không đụng gì khi thông báo hiện tại là của tin khác (mới hơn).
  Future<void> cancelNotificationForMessage(
    String chatId,
    String messageId,
  ) async {
    if (kIsWeb) return;
    if (_lastNotifiedMessageIdByChat[chatId] != messageId) return;
    await cancelNotification(chatId);
  }

  Future<void> cancelAllNotifications() async {
    if (kIsWeb) return;
    try {
      await _localNotifications.cancelAll();
    } catch (e) {
      debugPrint('Error cancelling all notifications: $e');
    }
  }
}
