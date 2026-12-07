import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/diag_log.dart';
import '../../services/call_push_service.dart';
import '../../l10n/app_localizations.dart';

/// Khoá lưu mốc lần cuối hỏi người dùng về quyền hiện cuộc gọi toàn màn hình.
/// Thuộc THIẾT BỊ chứ không thuộc tài khoản (quyền do OS cấp cho app), nên cố ý
/// dùng prefs chung, không gắn theo accountId.
const String fullScreenIntentLastAskedKey = 'call_fsi_last_asked_ms';

/// Người dùng bỏ qua thì im lặng chừng này rồi mới nhắc lại — đủ lâu để không
/// phiền, đủ ngắn để người lỡ tay bấm "Để sau" không mất cuộc gọi mãi mãi.
const Duration fullScreenIntentAskCooldown = Duration(days: 7);

/// Có nên nhắc người dùng bật quyền hiện cuộc gọi toàn màn hình lúc này không.
///
/// Đã có quyền → không bao giờ hỏi. Chưa hỏi lần nào → hỏi. Đã hỏi rồi → chờ
/// hết [fullScreenIntentAskCooldown]; không lặp lại mỗi lần mở app.
bool shouldAskFullScreenIntent({
  required bool granted,
  required DateTime? lastAskedAt,
  required DateTime now,
}) {
  if (granted) return false;
  if (lastAskedAt == null) return true;
  return now.difference(lastAskedAt) >= fullScreenIntentAskCooldown;
}

/// Nhắc bật quyền hiện cuộc gọi toàn màn hình (Android 14+) nếu đang thiếu.
///
/// Giải thích ngắn gọn hậu quả trước khi đẩy người dùng sang màn Cài đặt của
/// Android — mở thẳng Settings mà không nói gì thì người dùng không hiểu vì sao
/// và thường thoát ra ngay.
Future<void> promptFullScreenIntentIfNeeded(
  BuildContext context,
  CallPushService pushService,
) async {
  if (!CallPushService.isSupportedPlatform) return;

  final granted = await pushService.canShowFullScreenIncomingCall();
  final prefs = await SharedPreferences.getInstance();
  final lastAskedMs = prefs.getInt(fullScreenIntentLastAskedKey);

  final shouldAsk = shouldAskFullScreenIntent(
    granted: granted,
    lastAskedAt: lastAskedMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(lastAskedMs),
    now: DateTime.now(),
  );
  // Log để truy được vì sao hộp thoại không hiện: quyền đã có, hay vừa hỏi rồi.
  DiagLog.log(
    '[CALL] quyền toàn màn hình: đã cấp=$granted, lần hỏi cuối=$lastAskedMs, '
    'sẽ hỏi=$shouldAsk',
  );
  if (!shouldAsk) return;

  if (!context.mounted) return;
  final openSettings = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(AppLocalizations.of(context)!.fullScreenIntentTitle),
      content: Text(AppLocalizations.of(context)!.fullScreenIntentBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(AppLocalizations.of(context)!.appUpdateLater),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(AppLocalizations.of(context)!.openSettings),
        ),
      ],
    ),
  );

  // Ghi mốc cho CẢ hai lựa chọn: người bấm "Mở Cài đặt" nhưng không bật thật
  // cũng không nên bị hỏi lại ngay lần mở app kế tiếp.
  await prefs.setInt(
    fullScreenIntentLastAskedKey,
    DateTime.now().millisecondsSinceEpoch,
  );

  if (openSettings ?? false) {
    DiagLog.log(
      '[CALL] mở cài đặt quyền toàn màn hình theo yêu cầu người dùng',
    );
    await pushService.openFullScreenIntentSettings();
  }
}
