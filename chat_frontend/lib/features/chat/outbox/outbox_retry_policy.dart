import 'dart:math';

import '../../../data/outbox/outbox_entry.dart';

/// Lịch tự gửi lại của hàng đợi (research R5).
class OutboxRetryPolicy {
  static const initialDelay = Duration(seconds: 2);

  /// Trần giãn cách: mất mạng lâu vẫn giữ số request thấp; khi có mạng lại thì
  /// trigger mạng/tiền cảnh gửi ngay chứ không đợi hết khoảng này.
  static const maxDelay = Duration(seconds: 60);

  /// Lệch ngẫu nhiên để nhiều máy mất mạng cùng lúc không dội server cùng nhịp.
  static const jitterRatio = 0.2;

  /// Quá hạn này tin thành "gửi lỗi" thay vì tự bật ra giữa cuộc trò chuyện (FR-009).
  static const retryWindow = Duration(hours: 24);

  final Random _random;

  OutboxRetryPolicy({Random? random}) : _random = random ?? Random();

  /// Khoảng chờ trước lần thử thứ [attempt] (bắt đầu từ 1).
  Duration delayForAttempt(int attempt) {
    final exponent = max(0, attempt - 1);
    final baseMs = min(
      initialDelay.inMilliseconds * pow(2, min(exponent, 16)),
      maxDelay.inMilliseconds,
    ).toDouble();
    final jitter = 1 + (_random.nextDouble() * 2 - 1) * jitterRatio;
    return Duration(milliseconds: (baseMs * jitter).round());
  }

  bool isExpired(OutboxEntry entry, DateTime now) =>
      now.millisecondsSinceEpoch - entry.windowStartedAt >
      retryWindow.inMilliseconds;
}
