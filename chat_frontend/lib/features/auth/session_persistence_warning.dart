import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_toast.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_storage.dart';

/// Báo cho người dùng biết phiên đăng nhập không ghi được xuống máy.
///
/// Không có cảnh báo này thì sự cố hoàn toàn im lặng: đăng nhập xong dùng bình
/// thường, đến lần mở app sau lại thấy màn Login mà không rõ vì sao — người
/// dùng chỉ biết mô tả là "app tự đăng xuất", và không ai lần ra được nguyên
/// nhân nằm ở kho mật khẩu của máy.
///
/// Dựng dưới dạng dialog thay vì toast: người dùng cần đọc hết hậu quả và cầm
/// theo mã lỗi + đường dẫn nhật ký để báo kỹ thuật, không kịp với một dòng chữ
/// tự tắt sau vài giây. Bọc quanh app giống [LicenseLockedGate].
class SessionPersistenceWarning extends StatefulWidget {
  const SessionPersistenceWarning({super.key, required this.child});

  final Widget child;

  @override
  State<SessionPersistenceWarning> createState() =>
      _SessionPersistenceWarningState();
}

class _SessionPersistenceWarningState extends State<SessionPersistenceWarning> {
  /// Sự cố đã báo rồi thì thôi — `save()` còn chạy lại ở mỗi lần làm mới token,
  /// không chặn thì dialog bật lên liên tục suốt phiên.
  SessionPersistenceFailure? _announced;

  @override
  void initState() {
    super.initState();
    sessionPersistenceFailure.addListener(_onFailureChanged);
    _onFailureChanged();
  }

  @override
  void dispose() {
    sessionPersistenceFailure.removeListener(_onFailureChanged);
    super.dispose();
  }

  void _onFailureChanged() {
    final failure = sessionPersistenceFailure.value;
    if (failure == null || identical(failure, _announced)) return;
    _announced = failure;
    // Chờ hết frame hiện tại: listener có thể chạy giữa lúc cây widget đang
    // dựng (ngay sau khi đăng nhập điều hướng sang màn chính).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => _SessionNotSavedDialog(failure: failure),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SessionNotSavedDialog extends StatelessWidget {
  const _SessionNotSavedDialog({required this.failure});

  final SessionPersistenceFailure failure;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final logPath = failure.logPath;

    return AlertDialog(
      icon: const Icon(Icons.key_off_outlined, color: AppColors.danger),
      title: Text(l10n.sessionNotSavedTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.sessionNotSavedBody),
            const SizedBox(height: 16),
            SelectableText(
              l10n.sessionNotSavedErrorCode(failure.code),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (failure.message.isNotEmpty)
              SelectableText(
                failure.message,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (logPath != null) ...[
              const SizedBox(height: 16),
              Text(
                l10n.sessionNotSavedLogHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              SelectableText(
                logPath,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              // Đường dẫn dài và nằm sâu trong AppData — chép tay rất dễ sai.
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: logPath));
                  if (context.mounted) {
                    AppToast.show(context, l10n.sessionNotSavedCopied);
                  }
                },
                icon: const Icon(Icons.copy, size: 16),
                label: Text(l10n.sessionNotSavedCopyLog),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.sessionNotSavedDismiss),
        ),
      ],
    );
  }
}
