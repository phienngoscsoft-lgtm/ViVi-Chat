import 'dart:async';

import 'package:flutter/foundation.dart';

/// Khoảng chờ giữa các lần thử đăng ký token FCM với backend.
///
/// Lý do phải thử lại: trên máy VỪA CÀI app, `FirebaseMessaging.getToken()` hay
/// trả null hoặc ném `SERVICE_NOT_AVAILABLE` vì Google Play Services chưa đăng
/// ký xong với FCM. Trước đây lần hỏng đó bị nuốt và không thử lại, nên backend
/// không có token nào của máy → mọi push (kể cả `call_invite`) bị bỏ ngay ở
/// `PushNotificationService` và người dùng KHÔNG đổ chuông cho tới lần mở app
/// sau. Tổng thời gian bám theo ~2.5 phút, đủ dài cho lần đăng ký đầu tiên mà
/// vẫn kết thúc thay vì bám vô hạn.
const List<Duration> defaultTokenRegisterRetryDelays = [
  Duration(seconds: 3),
  Duration(seconds: 10),
  Duration(seconds: 30),
  Duration(seconds: 60),
  Duration(seconds: 60),
];

const String _logPrefix = 'PushTokenRegistration';

/// Lấy token FCM rồi gửi lên backend, thử lại theo [retryDelays] cho tới khi
/// thành công. Trả về `true` nếu đã đăng ký được.
///
/// [readToken] và [sendToken] được tiêm vào để tách hoàn toàn khỏi Firebase và
/// HTTP — đây là phần nghiệp vụ duy nhất đáng test của luồng đăng ký token.
///
/// [isStale] cho phép huỷ giữa chừng khi lượt đăng ký này không còn ý nghĩa
/// (người dùng đã đăng xuất, hoặc một lượt mới hơn đã bắt đầu). Kiểm tra trước
/// mỗi lần thử để không gắn token của máy vào tài khoản vừa đăng xuất.
Future<bool> registerDeviceTokenWithRetry({
  required Future<String?> Function() readToken,
  required Future<void> Function(String token) sendToken,
  bool Function()? isStale,
  List<Duration> retryDelays = defaultTokenRegisterRetryDelays,
  Future<void> Function(Duration)? wait,
}) async {
  final sleep = wait ?? ((Duration d) => Future<void>.delayed(d));

  for (var attempt = 0; attempt <= retryDelays.length; attempt++) {
    if (isStale?.call() ?? false) {
      debugPrint('$_logPrefix: bỏ lượt đăng ký token (đã cũ)');
      return false;
    }

    try {
      final token = await readToken();
      if (token != null && token.isNotEmpty) {
        await sendToken(token);
        debugPrint(
          '$_logPrefix: đăng ký token thành công (lần ${attempt + 1})',
        );
        return true;
      }
      debugPrint('$_logPrefix: chưa lấy được token FCM (lần ${attempt + 1})');
    } catch (e) {
      debugPrint('$_logPrefix: đăng ký token lỗi (lần ${attempt + 1}): $e');
    }

    if (attempt == retryDelays.length) break;
    await sleep(retryDelays[attempt]);
  }

  debugPrint(
    '$_logPrefix: bỏ cuộc sau ${retryDelays.length + 1} lần — máy này sẽ không '
    'nhận được push cho tới lần mở app sau',
  );
  return false;
}
