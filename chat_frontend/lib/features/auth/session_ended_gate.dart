import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/router.dart';
import '../../core/theme/app_colors.dart';
import '../../data/api_client.dart';
import '../../data/auth_repository.dart';
import '../../services/auth_storage.dart';
import '../../core/l10n/current_l10n.dart';

/// Đưa người dùng ra khỏi app khi máy chủ báo phiên đăng nhập đã chấm dứt — vì
/// quản trị viên khoá tài khoản, hoặc vì mật khẩu vừa được đổi / đặt lại.
///
/// Backend chặn mọi API của phiên đã chết (`AccountStatusEnforcementFilter`),
/// nhưng chặn không thôi thì người dùng chỉ thấy một giao diện mà thao tác nào
/// cũng lỗi. Lớp này biến tín hiệu đó thành một lần đăng xuất thật: dọn token,
/// hàng đợi gửi và cache máy, rồi về màn đăng nhập kèm lý do.
///
/// Đặt bọc ngoài cùng (xem `app.dart`) vì lời gọi API hỏng có thể đến từ bất kỳ
/// màn hình nào.
class SessionEndedGate extends ConsumerStatefulWidget {
  const SessionEndedGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<SessionEndedGate> createState() => _SessionEndedGateState();
}

class _SessionEndedGateState extends ConsumerState<SessionEndedGate> {
  /// Chặn đăng xuất chạy nhiều lần: nhiều request song song cùng trả 403 thì
  /// notifier nhận nhiều lượt set, nhưng phiên chỉ cần dọn một lần.
  bool _signedOut = false;

  @override
  void initState() {
    super.initState();
    sessionEndedNotice.addListener(_onNoticeChanged);
    if (sessionEndedNotice.value != null) _onNoticeChanged();
  }

  @override
  void dispose() {
    sessionEndedNotice.removeListener(_onNoticeChanged);
    super.dispose();
  }

  void _onNoticeChanged() {
    if (sessionEndedNotice.value == null || _signedOut) return;
    _signedOut = true;
    // Không await trong listener: việc dọn phiên chạy nền, lớp phủ hiện ngay để
    // người dùng không kịp thao tác tiếp trên dữ liệu của phiên đã chết.
    ref.read(authRepositoryProvider).logout();
  }

  /// Điều hướng qua [routerProvider] chứ không phải `GoRouter.of(context)`:
  /// gate sống trong `builder` của `MaterialApp.router`, phía trên nơi go_router
  /// đặt inherited widget của mình — tra theo context ở đây sẽ ném.
  ///
  /// Cố ý KHÔNG bật lại [_signedOut] ở đây: lúc lớp phủ hiện ra thường còn vài
  /// request khác của phiên đã chết đang bay, và chúng lần lượt trả về cùng mã
  /// lỗi. Reset theo thao tác đóng thì những câu trả lời muộn ấy dựng lại lớp
  /// phủ ngay trên màn đăng nhập, có khi còn đá người dùng ra giữa lúc họ vừa
  /// gõ xong mật khẩu.
  void _dismiss() {
    sessionEndedNotice.value = null;
    ref.read(routerProvider).go('/login');
  }

  @override
  Widget build(BuildContext context) {
    // Đăng nhập xong là một phiên MỚI, chưa từng bị chấm dứt — mở lại cửa để lần
    // sau tài khoản này bị khoá thì gate còn làm việc. Đây là mốc duy nhất đủ
    // chắc chắn để bật lại cờ; xem [_dismiss].
    ref.listen<String?>(currentAccountIdProvider, (previous, next) {
      if (next != null && next != previous) {
        _signedOut = false;
        sessionEndedNotice.value = null;
      }
    });

    return ValueListenableBuilder<SessionEndedNotice?>(
      valueListenable: sessionEndedNotice,
      builder: (context, notice, _) {
        if (notice == null) return widget.child;
        return Stack(
          children: [
            widget.child,
            Positioned.fill(
              child: _SessionEndedOverlay(notice: notice, onDismiss: _dismiss),
            ),
          ],
        );
      },
    );
  }
}

class _SessionEndedOverlay extends StatelessWidget {
  const _SessionEndedOverlay({required this.notice, required this.onDismiss});

  final SessionEndedNotice notice;
  final VoidCallback onDismiss;

  static final _revokedAtFormat = DateFormat('HH:mm, dd/MM/yyyy');

  /// Mỗi lý do dẫn tới một lời khuyên khác hẳn: bị khoá thì phải gặp quản trị
  /// viên, bị đặt lại mật khẩu thì đăng nhập bằng mật khẩu mới, tự dưng thấy
  /// mật khẩu bị đổi thì có thể tài khoản đã bị chiếm, còn bị máy khác đẩy ra
  /// thì đăng nhập lại là xong (và máy kia sẽ bị đẩy nếu đã đủ suất).
  String get _title => switch ((notice.reason, notice.revocationCause)) {
    (SessionEndedReason.accountDeactivated, _) =>
      currentL10n().accountLockedTitle,
    (_, SessionRevocationCause.passwordChanged) =>
      currentL10n().sessionEndedPasswordChanged,
    (_, SessionRevocationCause.passwordReset) =>
      currentL10n().sessionEndedPasswordReset,
    (_, SessionRevocationCause.deviceLimitReached) =>
      currentL10n().sessionEndedDeviceLimit,
    (SessionEndedReason.sessionRevoked, null) =>
      currentL10n().sessionEndedGeneric,
  };

  /// Giờ theo máy người dùng — đối chiếu được với lúc họ (hoặc ai đó) đổi mật khẩu.
  String? get _revokedAtLabel {
    final revokedAt = notice.revokedAt;
    if (revokedAt == null) return null;
    return currentL10n().sessionEndedAt(
      _revokedAtFormat.format(revokedAt.toLocal()),
    );
  }

  IconData get _icon => switch (notice.reason) {
    SessionEndedReason.accountDeactivated => Icons.lock_person_outlined,
    SessionEndedReason.sessionRevoked => Icons.key_off_outlined,
  };

  String get _actionLabel => switch (notice.reason) {
    SessionEndedReason.accountDeactivated =>
      currentL10n().sessionEndedBackToLogin,
    SessionEndedReason.sessionRevoked => currentL10n().sessionEndedSignInAgain,
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
              decoration: BoxDecoration(
                color: AppColors.paneBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFDECEA),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(_icon, size: 32, color: AppColors.danger),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    notice.message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (_revokedAtLabel case final label?) ...[
                    const SizedBox(height: 8),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.danger,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: onDismiss,
                      child: Text(
                        _actionLabel,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
