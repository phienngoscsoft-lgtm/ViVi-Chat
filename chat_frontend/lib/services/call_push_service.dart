import 'dart:async';
import 'dart:developer' as developer;

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_assets.dart';
import '../core/utils/diag_log.dart';
import 'call_push_api.dart';
import 'callkit_call_id.dart';
import '../core/l10n/current_l10n.dart';

/// Điều vừa xảy ra trên UI cuộc gọi native.
///
/// Ba loại cuối chỉ phát trên nền tảng mà hệ thống giữ UI cuộc gọi
/// ([CallkitBridge.systemOwnsCallUi]): ở đó người dùng cúp máy và tắt tiếng
/// ngay trên màn hình của hệ điều hành, app phải làm theo.
enum CallkitActionType {
  accept,
  decline,
  timeout,

  /// Hệ thống vừa bắt đầu đổ chuông cho cuộc gọi này.
  ringing,

  /// Người dùng cúp máy trên màn hình cuộc gọi của hệ thống.
  ended,

  /// Người dùng bật/tắt tiếng trên màn hình cuộc gọi của hệ thống.
  muteChanged,
}

class CallkitAction {
  final CallkitActionType type;
  final String callId;

  /// Chỉ có nghĩa với [CallkitActionType.muteChanged].
  final bool muted;
  const CallkitAction(this.type, this.callId, {this.muted = false});
}

/// Một cuộc gọi native còn tồn tại trên thiết bị. [accepted] = true khi user đã
/// bấm Nghe (đang/đã đàm thoại); false khi vẫn đang đổ chuông. [shownAt] là
/// thời điểm UI được hiển thị (đọc từ `extra` do [CallkitBridge.showIncoming]
/// đính kèm) — null với entry do bản cũ tạo hoặc dữ liệu hỏng.
class NativeCall {
  final String id;
  final bool accepted;
  final DateTime? shownAt;
  const NativeCall(this.id, this.accepted, {this.shownAt});
}

/// Ảnh hiển thị trên UI cuộc gọi native khi người gọi CHƯA đặt avatar.
///
/// Không có ảnh nào thì plugin ẩn hẳn ô avatar, để lại một khoảng trống giữa
/// màn hình gọi đến. Dùng chung asset với màn hình cuộc gọi trên desktop/web để
/// hai nền tảng không hiện hai thứ khác nhau cho cùng một người gọi.
const String defaultCallAvatarAsset = defaultAvatarAsset;

/// Ảnh cho UI cuộc gọi native: avatar thật của người gọi, hoặc ảnh mặc định.
///
/// Đường dẫn KHÔNG bắt đầu bằng `http://`/`https://` được plugin hiểu là asset
/// Flutter và tự đổi thành `file:///android_asset/flutter_assets/<đường dẫn>` —
/// nên trả thẳng tên asset ở đây là đủ, không cần giải nén ra file tạm.
String callAvatarOrDefault(String? avatarUrl) {
  final url = avatarUrl?.trim();
  return (url == null || url.isEmpty) ? defaultCallAvatarAsset : url;
}

/// Dòng phụ dưới tên người gọi trên UI cuộc gọi native.
///
/// Cuộc gọi nhóm hiện thêm tên nhóm: tên người gọi một mình không cho biết
/// người nhận đang được gọi vào nhóm nào, mà UI native không tra được danh sách
/// hội thoại như lớp phủ trong app. Tên nhóm rỗng/null (cuộc gọi 1-1, hoặc bản
/// backend cũ chưa gửi kèm) → giữ nguyên nhãn loại cuộc gọi như trước.
String callHandleLabel({required bool isVideo, String? roomName}) {
  final kind = isVideo
      ? currentL10n().callKindVideo
      : currentL10n().callKindVoice;
  final room = roomName?.trim();
  if (room == null || room.isEmpty) return kind;
  return '$kind · $room';
}

/// applicationId của app Android (xem `android/app/build.gradle.kts`) — plugin
/// callkit đặt tên broadcast theo package nên hai chỗ phải khớp nhau.
const String _androidApplicationId = 'com.vivichat.app';

/// Broadcast mà `CallkitIncomingActivity` lắng nghe để tự đóng. Tên do plugin
/// đặt (`<applicationId>.<action nội bộ của plugin>`); xem
/// [_FlutterCallkitBridge._dismissAndroidIncomingScreen] để biết vì sao app
/// phải tự gửi thay vì để plugin gửi hộ.
const String _dismissIncomingScreenAction =
    '$_androidApplicationId'
    '.com.hiennv.flutter_callkit_incoming.ACTION_ENDED_CALL_INCOMING';

/// Extra đi kèm broadcast: true = đóng vì người dùng đã bấm Nghe (plugin đóng
/// trễ một nhịp cho mượt), false = đóng vì cuộc gọi kết thúc.
const String _dismissIncomingScreenAcceptedExtra = 'ACCEPTED';

/// Bọc `flutter_callkit_incoming` sau một interface để unit test không đụng
/// platform channel (tiền lệ `CallRingtone` của 017).
abstract class CallkitBridge {
  Future<void> showIncoming({
    required String callId,
    required String callerName,
    String? avatarUrl,
    String? roomName,
    required bool isVideo,
    required Duration timeout,
  });

  Future<void> endCall(String callId);

  /// Chỉ ẩn UI cuộc gọi đến (dừng chuông + gỡ thông báo), KHÔNG báo cho hệ
  /// thống rằng cuộc gọi đã kết thúc. Bắt buộc dùng khi cuộc gọi vẫn còn sống —
  /// [endCall] phát broadcast "từ chối" cho mọi entry chưa kịp đánh dấu accepted
  /// và sẽ khiến backend chốt cuộc gọi ENDED(declined).
  Future<void> hideIncoming(String callId);

  /// Kết thúc & xoá MỌI cuộc gọi native (đổ chuông lẫn đã nghe). Dùng khi cúp
  /// máy để không sót entry ma làm guard bận chặn nhầm cuộc gọi sau.
  Future<void> endAllCalls();

  /// Mọi cuộc gọi native còn tồn tại (đang đổ chuông hoặc đã nghe) — nguồn để
  /// phân biệt cuộc thật đang tới với entry ma sót lại.
  Future<List<NativeCall>> activeCalls();

  /// Android 14+ có cho app hiện màn hình cuộc gọi đến TOÀN MÀN HÌNH không.
  /// Trước Android 14 luôn true (quyền tự cấp theo manifest).
  Future<bool> canUseFullScreenIntent();

  /// Mở màn Cài đặt hệ thống để người dùng bật quyền toàn màn hình.
  Future<void> openFullScreenIntentSettings();

  /// Hệ điều hành có tự giữ màn hình cuộc gọi VÀ phiên âm thanh của cuộc gọi
  /// không (CallKit trên iOS).
  ///
  /// Khác biệt này đổi luật chơi ở ba chỗ: UI cuộc gọi đến không ẩn được mà chỉ
  /// kết thúc được; kết thúc entry native của một cuộc ĐANG đàm thoại là cắt
  /// tiếng cuộc gọi đó; và người dùng cúp máy / tắt tiếng được ngay trên màn
  /// hình hệ thống mà không qua app. Android thì UI native chỉ là màn đổ chuông,
  /// cuộc gọi sống độc lập với nó.
  bool get systemOwnsCallUi;

  /// Token PushKit (VoIP) của máy; null hoặc rỗng khi nền tảng không có hoặc hệ
  /// thống chưa cấp xong.
  Future<String?> voipPushToken();

  Stream<CallkitAction> get actions;
}

class _FlutterCallkitBridge implements CallkitBridge {
  /// Khoá trong `CallKitParams.extra` lưu epoch ms lúc UI được hiển thị.
  static const String shownAtExtraKey = 'shownAt';

  static const String _logName = 'call_push';

  @override
  bool get systemOwnsCallUi =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Id mà plugin dùng cho [callId]. CallKit chỉ nhận UUID nên trên iOS id cuộc
  /// gọi được đổi sang UUID tương ứng; null khi không đổi được — lúc đó không
  /// có gì để gọi xuống plugin (nó bỏ qua mọi id không phải UUID).
  String? _nativeIdFor(String callId) =>
      systemOwnsCallUi ? callKitUuidForCallId(callId) : callId;

  /// Chiều ngược của [_nativeIdFor].
  String _callIdFor(String nativeId) => systemOwnsCallUi
      ? (callIdForCallKitUuid(nativeId) ?? nativeId)
      : nativeId;

  /// Màn hình CallKit chỉ có MỘT dòng tên; dòng phụ (`handle`) không hiện lúc
  /// đổ chuông. Cuộc gọi nhóm vì vậy ghép tên nhóm vào ngay sau tên người gọi —
  /// cùng cách `VoipPushHandler.swift` dựng tên từ push VoIP.
  static String _systemUiCallerName(String callerName, String? roomName) {
    final room = roomName?.trim();
    return (room == null || room.isEmpty) ? callerName : '$callerName · $room';
  }

  @override
  Future<void> showIncoming({
    required String callId,
    required String callerName,
    String? avatarUrl,
    String? roomName,
    required bool isVideo,
    required Duration timeout,
  }) async {
    final nativeId = _nativeIdFor(callId);
    if (nativeId == null) {
      developer.log('không đổi được $callId sang UUID — bỏ', name: _logName);
      return;
    }
    return FlutterCallkitIncoming.showCallkitIncoming(
      CallKitParams(
        id: nativeId,
        nameCaller: systemOwnsCallUi
            ? _systemUiCallerName(callerName, roomName)
            : callerName,
        appName: 'ViVi Chat',
        avatar: callAvatarOrDefault(avatarUrl),
        handle: callHandleLabel(isVideo: isVideo, roomName: roomName),
        type: isVideo ? 1 : 0,
        duration: timeout.inMilliseconds,
        // Nhãn thời gian hiển thị — đi kèm entry trong ACTIVE_CALLS của plugin
        // để lần push sau phân biệt "chuông thật còn hạn" với entry ma sót lại
        // (tiến trình chết giữa chừng đổ chuông thì timeout của plugin không
        // chạy, entry kẹt vĩnh viễn và sẽ chặn nhầm mọi cuộc gọi sau).
        extra: {
          _FlutterCallkitBridge.shownAtExtraKey:
              DateTime.now().millisecondsSinceEpoch,
        },
        android: AndroidParams(
          isCustomNotification: true,
          isShowLogo: false,
          // Hiện dòng phụ (`handle`) trên thông báo cuộc gọi đến — đó là chỗ duy
          // nhất mang tên nhóm khi app chạy nền. Tắt cờ này thì thông báo kiểu
          // CallStyle của Android 14+ bỏ hẳn dòng phụ và người nhận không biết
          // cuộc gọi đến từ nhóm nào.
          isShowCallID: true,
          // Ringtone hệ thống — nhất quán cuộc gọi điện thoại, tôn trọng
          // im lặng/DND (research R6). Chuông riêng của app chỉ dùng cho
          // overlay foreground (017).
          ringtonePath: 'system_ringtone_default',
          // Cùng tông xanh với lớp phủ đổ chuông trong app và màn hình đang gọi
          // (`features/call/widgets/call_backdrop.dart`) — nếu lệch, mỗi lần
          // chuyển từ màn native sang màn app lại nháy đổi màu.
          backgroundColor: '#1A73FF',
          actionColor: '#21C063',
          textColor: '#ffffff',
          isShowFullLockedScreen: true,
          incomingCallNotificationChannelName: currentL10n().incomingCall,
          missedCallNotificationChannelName: currentL10n().missedCall,
          // 3.x: textAccept/textDecline chuyển từ CallKitParams vào AndroidParams.
          textAccept: currentL10n().answer,
          textDecline: currentL10n().decline,
        ),
        // Phải khớp cấu hình `VoipPushHandler.swift` đặt cho cuộc gọi tới từ
        // push VoIP: cùng một cuộc gọi có thể được báo từ một trong hai đường.
        ios: IOSParams(
          handleType: 'generic',
          supportsVideo: true,
          maximumCallGroups: 1,
          maximumCallsPerCallGroup: 1,
          supportsDTMF: false,
          supportsHolding: false,
          supportsGrouping: false,
          supportsUngrouping: false,
          includesCallsInRecents: false,
          audioSessionMode: isVideo ? 'videoChat' : 'voiceChat',
        ),
        // Cuộc gọi nhỡ đã có tin nhắn hệ thống trong hội thoại.
        missedCallNotification: systemOwnsCallUi
            ? const NotificationParams(showNotification: false)
            : null,
      ),
    );
  }

  @override
  Future<void> endCall(String callId) async {
    final nativeId = _nativeIdFor(callId);
    if (nativeId == null) return;
    await FlutterCallkitIncoming.endCall(nativeId);
  }

  @override
  Future<void> hideIncoming(String callId) async {
    // CallKit không có khái niệm "ẩn màn đổ chuông mà cuộc gọi vẫn sống": UI đó
    // chỉ biến mất khi cuộc gọi được nghe hoặc kết thúc.
    if (systemOwnsCallUi) return;
    await FlutterCallkitIncoming.hideCallkitIncoming(CallKitParams(id: callId));
    await _dismissAndroidIncomingScreen();
  }

  @override
  Future<String?> voipPushToken() async {
    if (!systemOwnsCallUi) return null;
    return FlutterCallkitIncoming.getDevicePushTokenVoIP();
  }

  /// Đóng màn hình cuộc gọi đến TOÀN MÀN HÌNH của callkit trên Android.
  ///
  /// Không thừa: `CallkitIncomingActivity` chỉ tự đóng khi nhận broadcast dưới
  /// đây, mà plugin chỉ phát nó bên trong `clearIncomingNotification` — đường đó
  /// không tới nơi khi lệnh xuất phát từ isolate nền của FCM (app ở nền / máy
  /// khoá). Đo trên SM-A075F: chuông tắt sau 0,4s nhưng màn hình "Nghe / Từ
  /// chối" nằm lại hơn 40 giây, và gửi thẳng broadcast này thì nó đóng tức thì.
  ///
  /// Broadcast đóng mọi màn hình cuộc gọi đến đang mở chứ không theo callId —
  /// đúng với mọi chỗ gọi [hideIncoming] hiện nay (cuộc gọi vừa kết thúc, hoặc
  /// vừa được app tiếp quản), và máy chỉ đổ chuông một cuộc tại một thời điểm.
  static Future<void> _dismissAndroidIncomingScreen() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    const intent = AndroidIntent(
      action: _dismissIncomingScreenAction,
      package: _androidApplicationId,
      arguments: {_dismissIncomingScreenAcceptedExtra: false},
    );
    await intent.sendBroadcast();
  }

  @override
  Future<void> endAllCalls() => FlutterCallkitIncoming.endAllCalls();

  @override
  Future<List<NativeCall>> activeCalls() async {
    final calls = await FlutterCallkitIncoming.activeCalls();
    return [
      for (final call in calls)
        if (call.id.isNotEmpty)
          NativeCall(
            _callIdFor(call.id),
            call.isAccepted,
            shownAt: _shownAt(call.extra),
          ),
    ];
  }

  @override
  Future<bool> canUseFullScreenIntent() =>
      FlutterCallkitIncoming.canUseFullScreenIntent();

  @override
  Future<void> openFullScreenIntentSettings() =>
      FlutterCallkitIncoming.requestFullIntentPermission();

  static DateTime? _shownAt(Map<String, dynamic>? extra) {
    final raw = extra?[shownAtExtraKey];
    final epochMs = raw is int ? raw : int.tryParse('$raw');
    if (epochMs == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(epochMs);
  }

  @override
  Stream<CallkitAction> get actions =>
      FlutterCallkitIncoming.onEvent.map(_toAction).whereType<CallkitAction>();

  // 3.x: CallEvent là sealed class theo từng hành động, không còn body/event.
  CallkitAction? _toAction(CallEvent? event) {
    final action = switch (event) {
      CallEventActionCallAccept(:final callKitParams) => CallkitAction(
        CallkitActionType.accept,
        callKitParams.id,
      ),
      CallEventActionCallDecline(:final callKitParams) => CallkitAction(
        CallkitActionType.decline,
        callKitParams.id,
      ),
      CallEventActionCallTimeout(:final id) => CallkitAction(
        CallkitActionType.timeout,
        id,
      ),
      _ => systemOwnsCallUi ? _toSystemUiAction(event) : null,
    };
    if (action == null || action.callId.isEmpty) return null;
    return CallkitAction(
      action.type,
      _callIdFor(action.callId),
      muted: action.muted,
    );
  }

  /// Các sự kiện chỉ có nghĩa khi hệ thống giữ UI cuộc gọi. Android cũng phát
  /// "incoming"/"ended" nhưng ở đó chúng chỉ phản ánh việc app tự dựng/dọn UI
  /// native — chuyển tiếp lên sẽ biến một lần dọn UI thành một lần cúp máy.
  static CallkitAction? _toSystemUiAction(CallEvent? event) {
    return switch (event) {
      CallEventActionCallIncoming(:final callKitParams) => CallkitAction(
        CallkitActionType.ringing,
        callKitParams.id,
      ),
      CallEventActionCallEnded(:final callKitParams) => CallkitAction(
        CallkitActionType.ended,
        callKitParams.id,
      ),
      CallEventActionCallToggleMute(:final id, :final isMuted) => CallkitAction(
        CallkitActionType.muteChanged,
        id,
        muted: isMuted,
      ),
      _ => null,
    };
  }
}

extension<T> on Stream<T?> {
  Stream<R> whereType<R>() => where((e) => e is R).map((e) => e as R);
}

final callPushServiceProvider = Provider<CallPushService>((ref) {
  return CallPushService.isolateInstance;
});

/// Feature 018 — Nhận push cuộc gọi (FCM data message `call_invite` /
/// `call_cancel`) và điều khiển UI cuộc gọi đến native trên Android khi app
/// không mở. Chạy được từ cả FCM background isolate lẫn main isolate.
class CallPushService {
  static const String pushTypeCallInvite = 'call_invite';
  static const String pushTypeCallCancel = 'call_cancel';

  /// Đồng bộ `app.call.ring-timeout-seconds` của backend (017) — chốt chặn
  /// cuối chống chuông kéo dài khi mất push cancel (research R6).
  static const Duration ringTimeout = Duration(seconds: 60);

  /// Trần chờ cho các call platform-channel chạy TRƯỚC khi đổ chuông
  /// ([_handleInvite]). Kênh callkit có thể treo khi main isolate còn sống cùng
  /// tiến trình (app chạy nền sau một cuộc gọi); quá trần thì bỏ guard và VẪN
  /// đổ chuông — thà một chuông thừa (verify tắt ngay sau) còn hơn im lặng
  /// nhỡ cuộc gọi thật.
  static const Duration _defaultPlatformCallTimeout = Duration(seconds: 2);

  /// Thời gian lớp phủ trong app nhường cho màn hình cuộc gọi của hệ thống kịp
  /// xuất hiện ([shouldAppRingFor]). Sự kiện realtime thường về trước push VoIP
  /// vài trăm mili-giây; không chờ thì lớp phủ nháy lên rồi bị CallKit thay thế
  /// ở gần như mọi cuộc gọi. Đủ ngắn để khi push VoIP thật sự không tới, người
  /// dùng vẫn nghe chuông gần như ngay.
  static const Duration _systemUiGrace = Duration(milliseconds: 1500);

  /// Số cuộc gọi đã tắt chuông còn nhớ để [shouldAppRingFor] không đổ chuông
  /// lại. Chỉ cần phủ khoảng [_systemUiGrace] nên vài cuộc gần nhất là đủ.
  static const int _recentlyStoppedLimit = 8;

  static const String _logName = 'call_push';

  /// Thể hiện dùng chung của isolate hiện tại.
  ///
  /// Kênh sự kiện của plugin callkit chỉ phục vụ MỘT người nghe mỗi isolate:
  /// người nghe thứ hai giành mất kênh của người thứ nhất. Trên Android handler
  /// push nền chạy ở isolate riêng nên tự tạo thể hiện của nó cũng không sao;
  /// trên iOS handler đó chạy NGAY trong isolate chính, nếu tự tạo thể hiện mới
  /// thì sự kiện "Nghe" sẽ rơi vào một thể hiện không biết cách vào cuộc gọi.
  static final CallPushService isolateInstance = CallPushService();

  final CallPushApi _api;
  final CallkitBridge _callkit;
  final DateTime Function() _now;
  final Duration _platformCallTimeout;
  final Duration _systemUiGraceTimeout;

  StreamSubscription<CallkitAction>? _actionsSub;
  Future<void> Function(String callId)? _onAccept;

  /// Từ chối qua tầng feature (có tự làm mới phiên đăng nhập) khi isolate chính
  /// đã nối phiên; null → dùng [CallPushApi] tối giản của isolate nền.
  Future<void> Function(String callId)? _onDecline;

  /// Cuộc gọi này đang được xử lý bằng UI trong app (đổ chuông bằng lớp phủ, đã
  /// bấm nghe, đang đàm thoại) hay không — do tầng feature cung cấp ở
  /// [attachSession]. Dùng để bỏ qua sự kiện "từ chối" KHÔNG do người dùng bấm;
  /// xem [_handleAction]. null (chưa attach) → không lọc.
  bool Function(String callId)? _isHandledInApp;

  SystemCallUiListener? _systemCallUi;

  /// Máy chủ có đẩy push VoIP tới máy này không (xem [shouldAppRingFor]). Do
  /// tầng đăng ký token đặt sau mỗi lần đăng ký với backend.
  bool systemCallUiExpected = false;

  /// Cuộc gọi mà hệ thống đang đổ chuông, và những bên đang chờ nó xuất hiện.
  final Set<String> _ringingOnSystemUi = {};
  final Map<String, Completer<void>> _systemUiWaiters = {};

  /// Các cuộc gọi vừa được lệnh tắt chuông, mới nhất ở cuối.
  final List<String> _recentlyStopped = [];

  /// Cuộc gọi mà chính app vừa ra lệnh kết thúc trên UI native. Plugin báo
  /// "đã cúp" giống hệt nhau cho lệnh của app lẫn cú bấm của người dùng; thiếu
  /// dấu này thì việc dọn một màn đổ chuông thừa sẽ bị hiểu thành người dùng
  /// cúp máy và kéo theo cả cuộc gọi đang diễn ra trong app.
  final Set<String> _endedByApp = {};

  CallPushService({
    CallPushApi? api,
    CallkitBridge? callkit,
    DateTime Function()? now,
    Duration? platformCallTimeout,
    Duration? systemUiGrace,
  }) : _api = api ?? CallPushApi(),
       _callkit = callkit ?? _FlutterCallkitBridge(),
       _now = now ?? DateTime.now,
       _platformCallTimeout =
           platformCallTimeout ?? _defaultPlatformCallTimeout,
       _systemUiGraceTimeout = systemUiGrace ?? _systemUiGrace;

  /// Hệ điều hành có tự giữ màn hình và phiên âm thanh của cuộc gọi không —
  /// xem [CallkitBridge.systemOwnsCallUi].
  bool get systemOwnsCallUi => isSupportedPlatform && _callkit.systemOwnsCallUi;

  /// Nền tảng có UI cuộc gọi native không (chỉ mobile; web/desktop dùng
  /// overlay 017, không đụng plugin).
  static bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool isCallPushType(String? type) =>
      type == pushTypeCallInvite || type == pushTypeCallCancel;

  /// Entry point từ FCM background handler (app nền/bị kill). Cũng lắng nghe
  /// luôn hành động Từ chối trong isolate này — user thường phản ứng trong vài
  /// giây khi isolate còn sống; app mở sau đó có [attachSession] đỡ phần còn lại.
  Future<void> handleBackgroundPush(Map<String, dynamic> data) async {
    if (!isSupportedPlatform) return;
    _listenActions();
    await _dispatch(data);
  }

  Future<void> _dispatch(Map<String, dynamic> data) async {
    final callId = (data['callId'] as String?) ?? '';
    if (callId.isEmpty) return;
    // Mốc chẩn đoán: `developer.log` KHÔNG ra logcat trên Android, nên toàn bộ
    // luồng push cuộc gọi từng vô hình khi truy "vì sao chuông tắt chậm". Dùng
    // DiagLog (đi qua debugPrint) cho ba mốc quyết định: push tới, chuông hiện,
    // chuông tắt — đủ để đo độ trễ mà không làm ngập log.
    DiagLog.log(
      '[CALLPUSH] nhận push type=${data['type']} callId=$callId '
      'isRoom=${data['isRoom']} tênNhóm=${data['conversationName']}',
    );
    switch (data['type'] as String?) {
      case pushTypeCallInvite:
        await _handleInvite(callId, data);
      case pushTypeCallCancel:
        await endNativeIncoming(callId);
    }
  }

  /// Đổ chuông NGAY, rồi mới xác minh trạng thái để tắt chuông ma nếu cần.
  ///
  /// Thứ tự này là bắt buộc: FCM background service trên một số máy (ColorOS...)
  /// chỉ sống ~3s sau khi nhận push. Nếu chặn `showIncoming` phía sau vòng gọi
  /// mạng `getCallStatus` (isolate lạnh có thể tốn >3s) thì service đã bị OS huỷ
  /// trước khi kịp đổ chuông → nhỡ cuộc gọi. Guard chống chuông ma vì vậy chạy
  /// SAU khi chuông đã hiện (verify-then-cancel), không chặn trước (FR-003).
  Future<void> _handleInvite(String callId, Map<String, dynamic> data) async {
    // Guard thời gian (local, tức thì): push quá cũ → bỏ, không đổ chuông ma.
    final at = int.tryParse((data['at'] as String?) ?? '');
    if (at != null) {
      final age = _now().difference(DateTime.fromMillisecondsSinceEpoch(at));
      if (age > ringTimeout) {
        return;
      }
    }

    // Hệ thống đã đổ chuông cho chính cuộc này từ push VoIP: push thường tới sau
    // không còn gì để làm. Đi tiếp thì chỉ báo trùng một cuộc gọi cho CallKit,
    // rồi vòng xác minh bên dưới có thể tắt nhầm một hồi chuông đang đúng.
    if (_callkit.systemOwnsCallUi && await _isOnSystemUi(callId)) {
      return;
    }

    // Xử lý các cuộc gọi native còn tồn tại trên thiết bị. Backend không mời máy
    // đang bận (quy tắc 017), nên phân biệt theo trạng thái. Đây là await đứng
    // TRƯỚC tiếng chuông nên phải có trần chờ: treo/lỗi → bỏ guard, vẫn đổ
    // chuông (ưu tiên không nhỡ cuộc gọi thật).
    List<NativeCall> active;
    try {
      active = await _callkit.activeCalls().timeout(_platformCallTimeout);
    } catch (e) {
      developer.log('activeCalls lỗi/treo (bỏ guard): $e', name: _logName);
      active = const [];
    }

    // Push TRÙNG/retry cho chính cuộc ĐANG đàm thoại (đã nghe) → KHÔNG đụng vào
    // (không hiện lại UI, không verify, không end) để tránh ngắt cuộc đang gọi.
    if (active.any((c) => c.id == callId && c.accepted)) {
      return;
    }
    // Đang ĐỔ CHUÔNG cuộc KHÁC và chuông đó CÒN HẠN (mới hiện < ringTimeout)
    // → thật sự có cuộc đến chưa xử lý (2 cuộc gần đồng thời) → giữ cuộc đó,
    // bỏ qua cuộc mới (edge case spec). Entry chuông KHÔNG rõ tuổi hoặc quá
    // hạn KHÔNG được tính là bận: đó là ma sót lại khi tiến trình bị giết giữa
    // chừng đổ chuông (timeout của plugin chết theo, entry kẹt vĩnh viễn) —
    // nếu tính là bận sẽ chặn nhầm MỌI cuộc gọi sau.
    bool isFreshRinging(NativeCall c) =>
        !c.accepted &&
        c.shownAt != null &&
        _now().difference(c.shownAt!) <= ringTimeout;
    if (active.any((c) => c.id != callId && isFreshRinging(c))) {
      return;
    }
    // Mọi entry còn lại của cuộc KHÁC là "ma": đã nghe từ cuộc trước đã cúp
    // nhưng chưa dọn, hoặc chuông quá hạn/không rõ tuổi. Dọn ĐÚNG các entry đó
    // (không dùng endAllCalls để không lỡ đụng cuộc khác) rồi vẫn đổ chuông cuộc
    // mới — gốc lỗi "phải tắt hẳn app mới nhận được cuộc sau" (FR-006).
    for (final ghost in active.where(
      (c) => c.id != callId && !isFreshRinging(c),
    )) {
      developer.log(
        'dọn entry callkit ma ${ghost.id} trước khi đổ chuông $callId',
        name: _logName,
      );
      try {
        await _callkit.endCall(ghost.id).timeout(_platformCallTimeout);
      } catch (e) {
        developer.log(
          'dọn entry ma ${ghost.id} lỗi/treo (bỏ qua, vẫn đổ chuông): $e',
          name: _logName,
        );
      }
    }

    DiagLog.log('[CALLPUSH] hiện chuông native callId=$callId');
    await _callkit.showIncoming(
      callId: callId,
      callerName: (data['callerName'] as String?) ?? currentL10n().incomingCall,
      avatarUrl: data['callerAvatarUrl'] as String?,
      roomName: data['conversationName'] as String?,
      isVideo: data['mediaType'] == 'video',
      timeout: ringTimeout,
    );

    // PHẢI await: Future của handler này là thứ duy nhất giữ FCM background
    // service (và cả tiến trình nền) sống. Trả về ngay sau `showIncoming` thì
    // service kết thúc trước khi phía native kịp dựng xong màn hình cuộc gọi
    // đến + ringtone — máy khoá màn KHÔNG đổ chuông (đã thử, phải revert).
    // Đổi lại, push `call_cancel` tới trong lúc này bị xếp hàng chờ (native xử
    // lý push nền tuần tự) nên chuông tắt trễ đúng bằng vòng xác minh — chấp
    // nhận, vì nhỡ cuộc gọi tệ hơn nhiều so với chuông kêu dư một nhịp.
    await _cancelRingIfCallAlreadyEnded(callId);
  }

  /// Hỏi server trạng thái cuộc gọi sau khi chuông đã hiện; đã kết thúc thì tắt
  /// chuông. Lỗi/timeout trả null → giữ chuông (guard thời gian trong
  /// [_handleInvite] đã chặn push cũ).
  Future<void> _cancelRingIfCallAlreadyEnded(String callId) async {
    final status = await _api.getCallStatus(callId);
    if (status != null && status != 'ringing') {
      developer.log(
        'call_invite $callId đã $status sau khi hiện — tắt chuông ma',
        name: _logName,
      );
      await endNativeIncoming(callId);
    }
  }

  /// Đóng UI cuộc gọi đến native theo callId — idempotent, no-op nếu không có
  /// UI đang hiển thị. Gọi từ push `call_cancel` (FR-006) và defensive từ sự
  /// kiện Centrifugo khi app foreground (FR-007, research R5).
  Future<void> endNativeIncoming(String callId) async {
    if (!isSupportedPlatform) return;
    _rememberStopped(callId);
    // Lệnh tắt chuông cũng về tới chính máy vừa bấm nghe (backend báo "đã nghe"
    // cho mọi máy của người dùng). Nơi hệ thống giữ phiên âm thanh của cuộc gọi,
    // kết thúc entry native lúc này là cắt tiếng cuộc vừa nhận.
    if (await _isAnsweredOnSystemUi(callId)) {
      DiagLog.log(
        '[CALLPUSH] bỏ lệnh tắt chuông — cuộc $callId đã nghe ở máy này',
      );
      return;
    }
    DiagLog.log('[CALLPUSH] tắt chuông native callId=$callId');
    _endedByApp.add(callId);
    try {
      await _callkit.endCall(callId);
    } catch (e) {
      developer.log('endCall($callId) lỗi (bỏ qua): $e', name: _logName);
    }
    // endCall dừng chuông và báo Telecom, nhưng KHÔNG chắc đóng được màn hình
    // cuộc gọi đến toàn màn hình: thứ đóng nó là broadcast dismiss phát từ
    // `clearIncomingNotification`, mà nhánh endCall của plugin chỉ gọi hàm đó
    // khi lấy được notification manager. Khi app ở nền thì thường không —
    // đo trên SM-A075F: chuông tắt sau 0,4s còn màn hình "Nghe / Từ chối" nằm
    // lại 36 giây. hideIncoming đi thẳng vào đường dọn của plugin nên đóng dứt
    // điểm, và không phát broadcast "từ chối" nên an toàn khi chạy sau endCall.
    await hideNativeIncoming(callId);
  }

  /// Ẩn UI cuộc gọi đến native mà KHÔNG đụng tới vòng đời cuộc gọi — dùng khi
  /// cuộc gọi vẫn còn sống: lớp phủ trong app tiếp quản chuông (FR-007), hoặc
  /// người dùng vừa bấm nghe và app đang vào cuộc gọi.
  ///
  /// KHÔNG được dùng [endNativeIncoming] cho các tình huống đó:
  /// `FlutterCallkitIncoming.endCall` phát broadcast "từ chối" cho mọi entry
  /// chưa kịp đánh dấu accepted, và mọi isolate đang lắng nghe (kể cả isolate
  /// nền của FCM, nơi không có trạng thái cuộc gọi để lọc) sẽ đẩy tiếp thành
  /// `POST /calls/{id}/decline` → backend chốt ENDED(declined) đúng lúc vừa
  /// nghe máy.
  Future<void> hideNativeIncoming(String callId) async {
    if (!isSupportedPlatform) return;
    try {
      await _callkit.hideIncoming(callId);
      DiagLog.log('[CALLPUSH] đóng màn hình cuộc gọi đến callId=$callId');
    } catch (e) {
      DiagLog.log('[CALLPUSH] hideIncoming($callId) lỗi: $e');
    }
  }

  Future<bool> _isAnsweredOnSystemUi(String callId) async {
    if (!_callkit.systemOwnsCallUi) return false;
    try {
      final active = await _callkit.activeCalls().timeout(_platformCallTimeout);
      return active.any((call) => call.id == callId && call.accepted);
    } catch (e) {
      developer.log(
        'activeCalls lỗi/treo (coi như chưa nghe): $e',
        name: _logName,
      );
      return false;
    }
  }

  void _rememberStopped(String callId) {
    _recentlyStopped
      ..remove(callId)
      ..add(callId);
    if (_recentlyStopped.length > _recentlyStoppedLimit) {
      _endedByApp.remove(_recentlyStopped.removeAt(0));
    }
    _ringingOnSystemUi.remove(callId);
  }

  /// Hệ thống có đang đổ chuông cho [callId] không (chưa nghe, chưa kết thúc).
  /// Không hỏi được thì coi như còn — bên gọi dùng để quyết định có tiếp tục
  /// theo dõi chuông, và bỏ theo dõi nhầm thì chuông ma không ai tắt.
  Future<bool> isRingingOnSystemUi(String callId) async {
    if (!systemOwnsCallUi) return false;
    try {
      final active = await _callkit.activeCalls().timeout(_platformCallTimeout);
      return active.any((call) => call.id == callId && !call.accepted);
    } catch (e) {
      developer.log(
        'activeCalls lỗi/treo (coi như còn chuông): $e',
        name: _logName,
      );
      return true;
    }
  }

  /// Lớp phủ trong app có nên đổ chuông cho lời mời [callId] vừa tới qua
  /// realtime không.
  ///
  /// Nơi hệ thống giữ UI cuộc gọi, màn hình của hệ điều hành là nguồn chuông
  /// duy nhất: nó xuất hiện ở mọi trạng thái app (iOS buộc mỗi push VoIP phải
  /// hiện một cuộc gọi), nên lớp phủ mà đổ chuông cùng lúc là chuông đôi. Lớp
  /// phủ chỉ còn là đường dự phòng khi máy chủ không đẩy được push VoIP.
  ///
  /// Trả false cả khi cuộc gọi đã bị tắt chuông trong lúc chờ — nếu không, một
  /// cuộc người gọi vừa hủy sẽ đổ chuông lại sau quãng chờ.
  Future<bool> shouldAppRingFor(String callId) async {
    if (!systemOwnsCallUi) return true;
    if (await _isOnSystemUi(callId)) return false;
    if (!systemCallUiExpected) return true;
    final appeared = await _waitForSystemUi(callId);
    return !appeared && !_recentlyStopped.contains(callId);
  }

  Future<bool> _isOnSystemUi(String callId) async {
    if (_ringingOnSystemUi.contains(callId)) return true;
    try {
      final active = await _callkit.activeCalls().timeout(_platformCallTimeout);
      return active.any((call) => call.id == callId);
    } catch (e) {
      developer.log(
        'activeCalls lỗi/treo (coi như chưa hiện): $e',
        name: _logName,
      );
      return false;
    }
  }

  /// Hệ thống có thể báo "đang đổ chuông" hai lần cho cùng một cuộc (push VoIP
  /// rồi push thường); lần hai không được hoàn tất lại một bên chờ đã xong.
  void _releaseSystemUiWaiter(String callId) {
    final waiter = _systemUiWaiters[callId];
    if (waiter != null && !waiter.isCompleted) waiter.complete();
  }

  Future<bool> _waitForSystemUi(String callId) async {
    final waiter = _systemUiWaiters.putIfAbsent(callId, Completer<void>.new);
    try {
      await waiter.future.timeout(_systemUiGraceTimeout);
      return true;
    } on TimeoutException {
      return false;
    } finally {
      _systemUiWaiters.remove(callId);
    }
  }

  /// Token PushKit (VoIP) của máy này, hoặc null khi nền tảng không có / hệ
  /// thống chưa cấp. Backend cần nó để đánh thức app đã tắt khi có cuộc gọi.
  Future<String?> readVoipPushToken() async {
    if (!systemOwnsCallUi) return null;
    try {
      final token = await _callkit.voipPushToken().timeout(
        _platformCallTimeout,
      );
      return (token == null || token.isEmpty) ? null : token;
    } catch (e) {
      developer.log('đọc token VoIP lỗi: $e', name: _logName);
      return null;
    }
  }

  /// Android 14+ có cho app dựng màn hình cuộc gọi đến toàn màn hình không.
  ///
  /// Từ Android 14, `USE_FULL_SCREEN_INTENT` không còn tự cấp cho app không
  /// thuộc nhóm điện thoại/báo thức. Thiếu quyền này thì cuộc gọi đến lúc máy
  /// khoá chỉ còn một thông báo dạng heads-up: không có màn "Nghe / Từ chối"
  /// phủ màn khoá, và cũng không có avatar người gọi (thông báo CallStyle của
  /// Android 14+ không mang ảnh).
  ///
  /// Trả về true khi nền tảng không áp ràng buộc này, hoặc khi không hỏi được —
  /// người dùng không bị làm phiền vì một lỗi platform channel.
  Future<bool> canShowFullScreenIncomingCall() async {
    if (!isSupportedPlatform) return true;
    try {
      return await _callkit.canUseFullScreenIntent().timeout(
        _platformCallTimeout,
      );
    } catch (e) {
      developer.log(
        'canUseFullScreenIntent lỗi (coi như đã có): $e',
        name: _logName,
      );
      return true;
    }
  }

  /// Mở màn Cài đặt hệ thống để người dùng bật quyền toàn màn hình.
  Future<void> openFullScreenIntentSettings() async {
    if (!isSupportedPlatform) return;
    try {
      await _callkit.openFullScreenIntentSettings();
    } catch (e) {
      developer.log('mở cài đặt full-screen intent lỗi: $e', name: _logName);
    }
  }

  /// Dọn sạch mọi UI/entry cuộc gọi native còn sót (đổ chuông hoặc đã nghe).
  /// Gọi khi kết thúc cuộc gọi: nếu không, entry ma còn lại khiến guard
  /// `hasActiveCall` ([_handleInvite]) tưởng máy đang bận và bỏ qua cuộc gọi
  /// đến kế tiếp khi app chạy nền — chỉ cold-start mới dọn được (FR-006).
  Future<void> endAllNativeCalls() async {
    if (!isSupportedPlatform) return;
    try {
      await _callkit.endAllCalls();
    } catch (e) {
      developer.log('endAllCalls lỗi (bỏ qua): $e', name: _logName);
    }
  }

  /// Nối phiên main isolate khi app chạy: nhận hành động Nghe (kể cả cuộc gọi
  /// đã bấm Nghe khi app còn kill — cold start) và Từ chối. [onAccept] do tầng
  /// feature cung cấp (join qua luồng accept của 017).
  ///
  /// [onDecline] cho phép từ chối qua tầng feature thay vì [CallPushApi]: client
  /// tối giản kia không tự làm mới phiên, nên access token hết hạn là lời từ
  /// chối không tới được máy chủ và người gọi phải nghe chuông tới hết giờ.
  Future<void> attachSession({
    required Future<void> Function(String callId) onAccept,
    bool Function(String callId)? isHandledInApp,
    Future<void> Function(String callId)? onDecline,
  }) async {
    if (!isSupportedPlatform) return;
    _onAccept = onAccept;
    _onDecline = onDecline;
    _isHandledInApp = isHandledInApp;
    _listenActions();

    // App mở lạnh từ nút Nghe: hành động accept đã xảy ra trước khi isolate
    // này tồn tại → đọc lại từ trạng thái callkit.
    final accepted = await _callkit.activeCalls();
    for (final call in accepted.where((c) => c.accepted)) {
      await _handleAccept(call.id);
    }
  }

  /// Nhận các việc người dùng làm trên màn hình cuộc gọi của hệ thống. Chỉ có
  /// tác dụng khi [systemOwnsCallUi]; ở nền tảng khác các sự kiện này không phát.
  void attachSystemCallUi(SystemCallUiListener listener) {
    if (!systemOwnsCallUi) return;
    _systemCallUi = listener;
    _listenActions();
  }

  void _listenActions() {
    _actionsSub ??= _callkit.actions.listen(_handleAction);
  }

  Future<void> _handleAction(CallkitAction action) async {
    // Mốc chẩn đoán thứ tư bên cạnh ba mốc của [_dispatch]: người dùng (hoặc hệ
    // thống) vừa làm gì trên UI cuộc gọi native. Lỗi ở đoạn này chỉ tái hiện được
    // trên máy thật, nơi log là thứ duy nhất nhìn thấy.
    DiagLog.log(
      '[CALLPUSH] UI native: ${action.type.name} callId=${action.callId}',
    );
    switch (action.type) {
      case CallkitActionType.accept:
        await _handleAccept(action.callId);
      case CallkitActionType.decline:
        // KHÔNG phải mọi sự kiện "decline" đều do người dùng bấm Từ chối:
        // `FlutterCallkitIncoming.endCall` phát broadcast DECLINE cho mọi entry
        // chưa kịp đánh dấu accepted (endAllCalls cũng vậy). Mà app gọi endCall
        // ở nhiều chỗ chỉ để DỌN UI native — dedupe khi lớp phủ trong app tiếp
        // quản, và ngay sau khi nhận cuộc gọi. Kèm theo việc plugin gửi sự kiện
        // ACCEPT cho Flutter TRƯỚC khi đánh dấu entry là accepted, một cú bấm
        // "Nghe" có thể biến thành REST decline → backend chốt cuộc gọi
        // ENDED(declined) ngay khi vừa nghe máy. Cuộc gọi mình đang xử lý trong
        // app thì bỏ qua; chỉ người dùng bấm Từ chối thật mới đi tiếp.
        if (_isHandledInApp?.call(action.callId) ?? false) {
          developer.log(
            'bỏ qua decline của ${action.callId} — cuộc gọi đang được xử lý '
            'trong app (dọn UI native, không phải user từ chối)',
            name: _logName,
          );
          return;
        }
        _ringingOnSystemUi.remove(action.callId);
        await _declineOnServer(action.callId);
      case CallkitActionType.timeout:
        // Server tự chốt missed qua CallRingTimeoutJob (017) — không gọi API.
        _ringingOnSystemUi.remove(action.callId);
        developer.log('ring timeout local: ${action.callId}', name: _logName);
      case CallkitActionType.ringing:
        _ringingOnSystemUi.add(action.callId);
        _releaseSystemUiWaiter(action.callId);
        _systemCallUi?.onRinging(action.callId);
      case CallkitActionType.ended:
        _ringingOnSystemUi.remove(action.callId);
        if (_endedByApp.remove(action.callId)) return;
        await _systemCallUi?.onEnded(action.callId);
      case CallkitActionType.muteChanged:
        await _systemCallUi?.onMuteChanged(action.callId, muted: action.muted);
    }
  }

  /// Best-effort: lỗi mạng chỉ log, UI local vẫn đóng, server tự chốt missed
  /// theo timeout (contract mục 3).
  Future<void> _declineOnServer(String callId) async {
    final onDecline = _onDecline;
    if (onDecline == null) {
      await _api.decline(callId);
      return;
    }
    try {
      await onDecline(callId);
    } catch (e) {
      developer.log('decline($callId) lỗi (bỏ qua): $e', name: _logName);
    }
  }

  Future<void> _handleAccept(String callId) async {
    _ringingOnSystemUi.remove(callId);
    final onAccept = _onAccept;
    if (onAccept == null) {
      // Isolate nền không join media được (không UI, không xin quyền) — app
      // đang được callkit mở, attachSession của main isolate sẽ xử lý.
      developer.log(
        'accept($callId) trong isolate nền — chờ app mở xử lý',
        name: _logName,
      );
      return;
    }
    try {
      await onAccept(callId);
    } finally {
      // App UI đã tiếp quản — chỉ ẩn UI đổ chuông native. Tuyệt đối không dùng
      // endCall ở đây: plugin gửi sự kiện ACCEPT cho Flutter TRƯỚC khi đánh dấu
      // entry là accepted, nên endCall chạy ngay sau đó sẽ phát broadcast "từ
      // chối" và giết chính cuộc gọi vừa nhận. Entry còn lại được plugin đánh
      // dấu accepted và bị dọn khi cúp máy ([endAllNativeCalls]).
      await hideNativeIncoming(callId);
    }
  }

  void dispose() {
    _actionsSub?.cancel();
    _actionsSub = null;
  }
}

/// Những việc người dùng làm trên màn hình cuộc gọi của hệ thống (CallKit) mà
/// app phải làm theo — tầng feature cài đặt, xem
/// [CallPushService.attachSystemCallUi].
abstract class SystemCallUiListener {
  /// Hệ thống vừa bắt đầu đổ chuông cho [callId].
  void onRinging(String callId);

  /// Người dùng cúp máy trên màn hình của hệ thống.
  Future<void> onEnded(String callId);

  /// Người dùng bật/tắt tiếng trên màn hình của hệ thống.
  Future<void> onMuteChanged(String callId, {required bool muted});
}
