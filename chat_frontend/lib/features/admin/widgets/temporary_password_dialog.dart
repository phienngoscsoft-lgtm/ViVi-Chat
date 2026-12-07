import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/user.dart';
import '../../../l10n/app_localizations.dart';

/// Hiện mật khẩu tạm vừa sinh cho admin đọc lại cho nhân viên.
///
/// Đây là lần duy nhất chuỗi này xuất hiện — server chỉ lưu hash — nên hộp thoại
/// nói rõ điều đó và có nút sao chép để admin không phải gõ lại.
class TemporaryPasswordDialog extends StatelessWidget {
  final AppUser user;
  final String temporaryPassword;

  const TemporaryPasswordDialog({
    super.key,
    required this.user,
    required this.temporaryPassword,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        AppLocalizations.of(context)!.adminPasswordResetDone,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: AppColors.textPrimary,
        ),
      ),
      content: SizedBox(
        width: 400,
        // Nội dung khá dài (mật khẩu tạm + hướng dẫn đọc lại cho nhân viên) nên
        // cuộn được để màn hình điện thoại không tràn ra dải sọc vàng đen.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(
                  context,
                )!.adminTempPasswordOf(user.displayName, user.username),
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppColors.paneAltBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        temporaryPassword,
                        style: const TextStyle(
                          fontSize: 20,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.copy_rounded,
                        size: 20,
                        color: AppColors.brandBlue,
                      ),
                      tooltip: AppLocalizations.of(context)!.copyAction,
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: temporaryPassword),
                        );
                        if (context.mounted) {
                          AppToast.show(
                            context,
                            AppLocalizations.of(
                              context,
                            )!.adminTempPasswordCopied,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context)!.adminTempPasswordNote,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandBlue,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context)!.sessionNotSavedDismiss),
        ),
      ],
    );
  }
}
