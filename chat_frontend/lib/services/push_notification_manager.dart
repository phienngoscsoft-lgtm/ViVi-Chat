import 'dart:async';
import 'dart:io' as io;
import 'package:app_icon_badge/app_icon_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../core/app_version.dart';
import '../core/text/chomp_emoticon_text.dart';
import '../data/api_client.dart';
import '../core/router.dart';
import 'call_push_service.dart';
import 'notification_service.dart';
import 'notification_channels.dart';
import 'notification_tap_binding.dart';
import 'push_token_registration.dart';
import '../core/l10n/current_l10n.dart';

/// Chốt chặn CỨNG cho background handler. Phía native, firebase_messaging xử lý
/// push nền TUẦN TỰ trên một thread duy nhất và chờ Future của handler này qua
/// một CountDownLatch KHÔNG có timeout (FlutterFirebaseMessagingBackgroundService
/// .onHandleWork). Chỉ cần MỘT await treo (secure storage, platform channel,
/// Firebase init... — dễ xảy ra khi main isolate đang sống cùng tiến trình sau
/// một cuộc gọi) là mọi push nền sau đó — kể cả call_invite — bị xếp hàng vĩnh
/// viễn cho tới khi app bị tắt hẳn: gốc lỗi "cuộc gọi thứ hai không đổ chuông
/// khi app chạy nền". Timeout này đảm bảo Future LUÔN hoàn tất để hàng đợi push
/// không bao giờ kẹt.
const Duration _backgroundHandlerTimeout = Duration(seconds: 20);

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await _handleBackgroundMessage(message).timeout(_backgroundHandlerTimeout);
  } on TimeoutException {
    debugPrint(
      'PushNotificationManager: background handler quá '
      '${_backgroundHandlerTimeout.inSeconds}s — bỏ dở để không kẹt hàng đợi push',
    );
  } catch (e) {
    debugPrint(
      'PushNotificationManager: Error in background message handler: $e',
    );
  }
}

Future<void> _handleBackgroundMessage(RemoteMessage message) async {
  await loadCurrentLanguageFromPrefs();
  final data = message.data;
  final type = data['type'];

  // Feature 018 — push cuộc gọi: xử lý NGAY, KHÔNG chờ Firebase.initializeApp.
  // CallPushService không dùng Firebase, còn init Firebase là một await tốn
  // thời gian (có thể treo khi main isolate sống cùng tiến trình) đứng chắn
  // trước tiếng chuông — FCM service trên một số máy chỉ sống ~3s sau push.
  if (CallPushService.isCallPushType(type)) {
    // Thể hiện của isolate chứ không tạo mới: trên iOS handler này chạy ngay
    // trong isolate chính (xem CallPushService.isolateInstance).
    await CallPushService.isolateInstance.handleBackgroundPush(data);
    return;
  }

  // Trước mọi bước chậm phía dưới (khởi tạo Firebase, tải avatar): đặt số chỉ
  // mất vài mili-giây và không được phụ thuộc vào việc vẽ thông báo có kịp
  // xong trước [_backgroundHandlerTimeout] hay không.
  await _applyAndroidIconBadge(data);

  await Firebase.initializeApp();
  debugPrint(
    'PushNotificationManager: Received background message: ${message.messageId}',
  );
  final localNotifications = FlutterLocalNotificationsPlugin();
  const initializationSettings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    iOS: DarwinInitializationSettings(),
  );
  await localNotifications.initialize(settings: initializationSettings);

  if (type == 'read') {
    final chatId = data['chatId'];
    if (chatId != null) {
      await localNotifications.cancel(
        id: chatId.hashCode.abs().remainder(100000),
      );
      debugPrint(
        'PushNotificationManager: Cancelled background notification for chatId: $chatId',
      );
    }
  } else if (type == 'read_all') {
    await localNotifications.cancelAll();
    debugPrint(
      'PushNotificationManager: Cancelled all background notifications',
    );
  } else {
    // Mọi loại còn lại (message, appointment...) đều là thông báo hiển thị:
    // chủ động vẽ local notification khi app chạy ngầm/bị kill. Backend gửi
    // data-only trên Android (không có notification block để OS tự vẽ, tránh
    // nhân đôi), nên tiêu đề/nội dung lấy từ data.
    final title =
        message.notification?.title ??
        data['title'] ??
        currentL10n().newMessage;
    final body = notificationBodyFromPush(
      notificationBody: message.notification?.body,
      data: data,
    );

    if (body.isNotEmpty) {
      // Backend đính silent=true khi người nhận đã tắt "phát âm thanh" trong
      // Cài đặt. Android không tắt tiếng một channel đã tạo được, nên vẽ sang
      // channel im lặng song song (xem notification_service_io.dart).
      final silent = data['silent'] == 'true';
      // Feature 032 — avatar người gửi (bản 64px) do MessagePushHandler đính
      // kèm trong data payload; tải bằng helper dùng chung với isolate chính
      // (loadAvatarFileForNotification), có timeout + fallback ảnh mặc định
      // sẵn trong đó nên không cần xử lý lỗi/timeout riêng ở đây (FR-006).
      final avatarFile = await loadAvatarFileForNotification(data['avatarUrl']);
      final androidDetails = AndroidNotificationDetails(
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
        // Chuông riêng của app; chỉ áp dụng nếu kênh chưa tồn tại (Android khoá
        // chuông của kênh sau lần tạo đầu) — xem notification_channels.dart.
        sound: silent
            ? null
            : const RawResourceAndroidNotificationSound(
                androidMessageSoundResource,
              ),
        enableVibration: true,
        largeIcon: avatarFile != null
            ? FilePathAndroidBitmap(avatarFile.path)
            : null,
        number: notificationNumberFromPushData(data),
      );
      final notificationDetails = NotificationDetails(android: androidDetails);

      final chatId = data['chatId'];
      // Nhắc hẹn gom theo chính nó, không theo hội thoại: nếu vẫn dẫn xuất id từ
      // chatId thì nhắc hẹn và tin nhắn của cùng hội thoại ghi đè lẫn nhau, chỉ
      // còn lại cái tới sau.
      final appointmentId = data['appointmentId'];
      final String? idSeed = type == 'appointment' && appointmentId != null
          ? 'appointment:$appointmentId'
          : chatId;
      final int id = idSeed != null
          ? idSeed.hashCode.abs().remainder(100000)
          : DateTime.now().millisecondsSinceEpoch.remainder(100000);

      await localNotifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        // Đính chatId để khi tap mở đúng màn hình hội thoại (xem
        // NotificationService.onNotificationTap / consumeLaunchPayload).
        payload: chatId?.toString(),
      );
      debugPrint(
        'PushNotificationManager: Showed background local notification successfully.',
      );
    }
  }
}

/// Khoá trong data payload mang tổng số tin chưa đọc của người nhận — backend
/// đính vào mọi push gửi theo người (`PushNotificationService.send`).
const String _unreadTotalDataKey = 'badge';

/// Khoá mang số tin chưa đọc của riêng hội thoại mà push nói tới. Backend bỏ
/// khoá này khi số bằng 0 hoặc hội thoại đang tắt thông báo.
const String _conversationUnreadDataKey = 'conversationUnread';

const String _messagePushType = 'message';

int? _countFromPushData(Map<String, dynamic> data, String key) {
  final raw = data[key];
  if (raw == null) return null;
  final count = int.tryParse(raw.toString());
  return count == null || count < 0 ? null : count;
}

/// Nội dung thông báo vẽ từ một push hiển thị: lấy từ khối notification nếu có,
/// không thì từ `data.body` (Android nhận push data-only).
///
/// `:v` được app vẽ thành biểu tượng riêng, nhưng thông báo hệ điều hành chỉ
/// hiện chữ thuần → đổi sang emoji gần giống. Backend mới đã tự đổi; bước này
/// lo cho lúc máy chủ còn chạy bản cũ.
@visibleForTesting
String notificationBodyFromPush({
  required String? notificationBody,
  required Map<String, dynamic> data,
}) {
  final rawBody = notificationBody ?? data['body']?.toString() ?? '';
  return chompEmoticonsAsPlainTextEmoji(rawBody);
}

/// Tổng số tin chưa đọc mà push mang theo; `null` khi push không có số hợp lệ.
@visibleForTesting
int? unreadTotalFromPushData(Map<String, dynamic> data) =>
    _countFromPushData(data, _unreadTotalDataKey);

/// Số gắn vào thông báo của một push tin nhắn: số tin chưa đọc của hội thoại đó.
///
/// Launcher không cho app tự đặt số (Oppo, Xiaomi, Samsung ở chế độ số…) cộng số
/// trên từng thông báo để ra số trên icon; không gắn thì 5 tin trong một hội
/// thoại chỉ tính là 1. `null` = để thông báo tự tính là một mục: push không phải tin
/// nhắn (nhắc hẹn không phải tin chưa đọc), hoặc push không mang số.
@visibleForTesting
int? notificationNumberFromPushData(Map<String, dynamic> data) {
  if (data['type'] != _messagePushType) return null;
  final conversationUnread = _countFromPushData(
    data,
    _conversationUnreadDataKey,
  );
  return conversationUnread == null || conversationUnread == 0
      ? null
      : conversationUnread;
}

/// Đặt số trên icon app theo push vừa tới — chỉ Android.
///
/// iOS tự áp `aps.badge` khi app ở nền. Android không có khái niệm tương đương:
/// launcher nhận số trực tiếp (Samsung…) chỉ biết con số khi app tự đặt, mà
/// isolate chính lúc này đang bị tạm dừng hoặc chưa chạy. Push nền vì vậy là nơi
/// duy nhất còn đặt được số, cho cả tin mới lẫn lệnh "đã đọc ở máy khác" (số
/// giảm). Launcher suy số từ thông báo (Oppo, Xiaomi…) thì không cần lời gọi
/// này — xem [notificationNumberFromPushData].
Future<void> _applyAndroidIconBadge(Map<String, dynamic> data) async {
  if (!io.Platform.isAndroid) return;
  final unreadTotal = unreadTotalFromPushData(data);
  if (unreadTotal == null) return;
  try {
    await AppIconBadge.setCount(unreadTotal);
  } catch (e) {
    debugPrint('PushNotificationManager: không đặt được số trên icon app: $e');
  }
}

final pushNotificationManagerProvider = Provider<PushNotificationManager>((
  ref,
) {
  return PushNotificationManager(ref);
});

class PushNotificationManager {
  final Ref _ref;
  bool _initialized = false;

  /// Lần `init()` đang chạy — để hai nơi gọi (đăng nhập xong và
  /// `globalMessageListenerProvider`) không chạy song song hai lượt khởi tạo.
  Future<void>? _initFuture;

  StreamSubscription<String>? _tokenRefreshSub;

  /// Số thứ tự lượt đăng ký token hiện hành. Mỗi lượt mới (và mỗi lần đăng
  /// xuất) tăng số này để vòng thử lại đang chạy nền tự dừng — nếu không, một
  /// lượt thử lại kéo dài vài phút có thể gắn token của máy vào tài khoản mà
  /// người dùng vừa đăng xuất.
  int _registrationRound = 0;

  /// Đã hẹn một lượt đăng ký bù cho token VoIP chưa (xem
  /// [_registerAgainWhenVoipTokenArrives]).
  bool _voipRetryScheduled = false;

  PushNotificationManager(this._ref);

  Future<void> init() {
    if (_initialized) return Future.value();
    return _initFuture ??= _init().whenComplete(() => _initFuture = null);
  }

  Future<void> _init() async {
    final isMobile = !kIsWeb && (io.Platform.isAndroid || io.Platform.isIOS);
    if (!isMobile) {
      debugPrint(
        'PushNotificationManager: Not a mobile platform. Skipping initialization.',
      );
      return;
    }

    try {
      await Firebase.initializeApp();

      // Đăng ký background message handler
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );

      _initialized = true;
      debugPrint('PushNotificationManager: Firebase initialized successfully.');

      // Request permissions
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      debugPrint(
        'PushNotificationManager: User granted status: ${settings.authorizationStatus}',
      );

      // FCM có thể cấp lại token bất cứ lúc nào: máy vừa cài (Play Services
      // đăng ký xong SAU lần getToken đầu tiên), khôi phục máy, xoá dữ liệu
      // app, token hết hạn. Không lắng nghe sự kiện này thì backend giữ token
      // cũ đã chết và thiết bị im lặng cho tới lần mở app kế tiếp — gốc lỗi
      // "máy mới cài không đổ chuông cuộc gọi".
      _tokenRefreshSub ??= FirebaseMessaging.instance.onTokenRefresh.listen(
        (token) {
          debugPrint(
            'PushNotificationManager: FCM cấp token mới — đăng ký lại',
          );
          unawaited(_startRegistration(() async => token));
        },
        onError: (Object e) {
          debugPrint('PushNotificationManager: onTokenRefresh lỗi: $e');
        },
      );

      // Configure messaging callbacks
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        if (CallPushService.isCallPushType(message.data['type'])) {
          // Feature 018 — app THẬT SỰ foreground: bỏ qua push call_* —
          // Centrifugo (call.invite → overlay 017) là nguồn đổ chuông duy
          // nhất, tránh chuông đôi (FR-007).
          //
          // Nhưng FCM phía native phân loại foreground theo keyguard + process
          // importance, có thể xếp NHẦM app đang ở nền (một số OEM) vào nhánh
          // này. Lúc đó Centrifugo đã ngắt (lifecycle paused) → không nguồn nào
          // đổ chuông → nhỡ cuộc gọi. Fallback: app không ở trạng thái resumed
          // → xử lý như push nền để UI cuộc gọi native đổ chuông.
          final lifecycle = WidgetsBinding.instance.lifecycleState;
          if (lifecycle != AppLifecycleState.resumed) {
            debugPrint(
              'PushNotificationManager: call push khi onMessage nhưng app '
              'không resumed ($lifecycle) — đổ chuông qua đường native',
            );
            unawaited(
              _ref
                  .read(callPushServiceProvider)
                  .handleBackgroundPush(message.data),
            );
            return;
          }
        }
        debugPrint(
          'PushNotificationManager: Foreground message received: ${message.messageId}'
          '${CallPushService.isCallPushType(message.data['type']) ? ' (call push — bỏ qua khi foreground)' : ''}',
        );
      });

      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint(
          'PushNotificationManager: Message clicked (foreground/background): ${message.messageId}',
        );
        _handleNotificationClick(message);
      });

      // Handle message that launched the app from terminated state
      final initialMessage = await FirebaseMessaging.instance
          .getInitialMessage();
      if (initialMessage != null) {
        debugPrint(
          'PushNotificationManager: App launched from terminated state via notification: ${initialMessage.messageId}',
        );
        _handleNotificationClick(initialMessage);
      }

      // Trên Android backend gửi data-only nên thông báo hiển thị là LOCAL
      // notification do app tự vẽ — loại này KHÔNG kích hoạt
      // onMessageOpenedApp/getInitialMessage của FCM. Tự nối tap của local
      // notification vào điều hướng, cho cả hai trạng thái:
      //  - app ở nền → tap: onNotificationTap được gọi kèm payload (chatId).
      //  - app bị killed → tap mở app: đọc payload qua consumeLaunchPayload().
      final notificationService = _ref.read(notificationServiceProvider);
      notificationService.onNotificationTap = _navigateToChat;
      final launchChatId = await notificationService.consumeLaunchPayload();
      if (launchChatId != null && launchChatId.isNotEmpty) {
        debugPrint(
          'PushNotificationManager: App launched from killed state via local notification, chatId=$launchChatId',
        );
        _navigateToChat(launchChatId);
      }

      // Automatically register token if already logged in. Không await: vòng
      // thử lại có thể kéo dài vài phút trên máy mới cài, mà phần còn lại của
      // app không cần chờ nó xong.
      unawaited(registerToken());
    } catch (e) {
      debugPrint('PushNotificationManager: Error initializing Firebase: $e');
    }
  }

  /// Đăng ký token FCM của máy này với backend, thử lại khi hỏng.
  ///
  /// Gọi được cả trước khi [init] chạy: đăng nhập xong là gọi ngay
  /// ([AuthRepository]), trong khi [init] chỉ chạy sau đó khi app đã có
  /// `myUserId`. Trường hợp đó thì [init] lo phần đăng ký ở cuối, nên ở đây chỉ
  /// cần chờ nó xong thay vì bỏ lặng lẽ như trước.
  Future<void> registerToken() async {
    if (!_initialized) {
      await init();
      return;
    }

    await _startRegistration(() => FirebaseMessaging.instance.getToken());
  }

  /// Bắt đầu một lượt đăng ký token, huỷ hiệu lực mọi lượt đang chạy trước đó.
  Future<void> _startRegistration(Future<String?> Function() readToken) {
    final round = ++_registrationRound;
    return registerDeviceTokenWithRetry(
      readToken: readToken,
      sendToken: _sendTokenToBackend,
      isStale: () => round != _registrationRound,
    );
  }

  Future<void> _sendTokenToBackend(String token) async {
    final api = _ref.read(apiClientProvider);
    final platform = io.Platform.isAndroid ? 'android' : 'ios';
    // Gửi kèm phiên bản để backend chỉ đẩy push "có bản mới" tới máy thật sự cũ.
    // Máy vừa cập nhật xong sẽ đăng ký lại ngay lần mở app đầu tiên, nên số này
    // tự làm mới mà không cần luồng riêng.
    final version = await readAppVersion();
    final callPush = _ref.read(callPushServiceProvider);
    // Chỉ iPhone mới có: token của kênh push VoIP, thứ duy nhất đánh thức được
    // app đã tắt để đổ chuông cuộc gọi. Đi kèm token FCM vì backend lưu nó trên
    // chính dòng thiết bị này.
    final voipToken = await callPush.readVoipPushToken();
    final response = await api.post(
      '/api/devices/register',
      body: {
        'token': token,
        'platform': platform,
        if (version != null) 'appVersion': version.versionCode,
        'voipToken': ?voipToken,
      },
    );
    callPush.systemCallUiExpected =
        voipToken != null &&
        response is Map &&
        response[_voipPushEnabledKey] == true;
    debugPrint('PushNotificationManager: Registered token with backend.');
    if (callPush.systemOwnsCallUi && voipToken == null) {
      _registerAgainWhenVoipTokenArrives();
    }
  }

  /// Khoá trong phản hồi đăng ký: máy chủ có đẩy được push VoIP không.
  static const String _voipPushEnabledKey = 'voipPushEnabled';

  /// Hệ thống cấp token VoIP không đồng thời với token FCM; quãng này đủ dài
  /// để nó kịp về sau lần đăng ký đầu tiên của một lần mở app.
  static const Duration _voipTokenRetryDelay = Duration(seconds: 15);

  /// Đăng ký bù một lần khi lượt vừa rồi chưa kịp có token VoIP. Thiếu bước này
  /// thì iPhone vừa cài app không đổ chuông khi app tắt cho tới lần mở app sau.
  void _registerAgainWhenVoipTokenArrives() {
    if (_voipRetryScheduled) return;
    _voipRetryScheduled = true;
    final round = _registrationRound;
    Timer(_voipTokenRetryDelay, () {
      // Đã đăng xuất hoặc đã có lượt đăng ký mới hơn → lượt bù này thừa.
      if (round != _registrationRound) return;
      unawaited(registerToken());
    });
  }

  Future<void> unregisterToken() async {
    if (!_initialized) return;
    // Dừng vòng thử lại đang chạy nền: token của máy không được gắn lại vào
    // tài khoản vừa đăng xuất.
    _registrationRound++;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;

      final api = _ref.read(apiClientProvider);
      await api.post('/api/devices/unregister', body: {'token': token});
      debugPrint('PushNotificationManager: Unregistered token from backend.');
    } catch (e) {
      debugPrint(
        'PushNotificationManager: Error unregistering token from backend: $e',
      );
    }
  }

  void _handleNotificationClick(RemoteMessage message) {
    final chatId = message.data['chatId'];
    if (chatId != null) _navigateToChat(chatId.toString());
  }

  /// Điều hướng tới màn hình hội thoại theo [chatId]. Dùng chung đường với
  /// desktop/web (xem `notification_tap_binding.dart`).
  void _navigateToChat(String chatId) {
    openChatFromNotification(() => _ref.read(routerProvider), chatId);
  }
}
