import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/admin_user_repository.dart';
import '../../../data/api_client.dart' show ApiException;
import '../../../data/models/user.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Hộp thoại mở khoá tài khoản.
///
/// Mật khẩu cũ vẫn dùng được sau khi mở khoá, nên ô đặt lại mật khẩu là tuỳ chọn.
/// Trường hợp cần dùng tới: tài khoản bị khoá từ trước bản V62, khi đó thao tác
/// khoá đã ghi đè mật khẩu bằng chuỗi ngẫu nhiên và không ai đăng nhập được nữa.
class ReactivateUserDialog extends StatefulWidget {
  final AppUser user;
  final VoidCallback onUserReactivated;

  const ReactivateUserDialog({
    super.key,
    required this.user,
    required this.onUserReactivated,
  });

  @override
  State<ReactivateUserDialog> createState() => _ReactivateUserDialogState();
}

class _ReactivateUserDialogState extends State<ReactivateUserDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit(WidgetRef ref) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ref
          .read(adminUserRepositoryProvider)
          .reactivateUser(
            widget.user.id,
            password: _password.text.isEmpty ? null : _password.text,
          );
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(
            context,
          )!.adminUnlockedToast(widget.user.displayName),
        );
        widget.onUserReactivated();
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e);
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          title: Text(
            AppLocalizations.of(context)!.adminUnlockTitle,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          content: Form(
            key: _formKey,
            child: SizedBox(
              width: 400,
              // Cuộn được vì ô mật khẩu kéo bàn phím ảo lên: chiều cao khả dụng
              // tụt gần một nửa và nội dung cố định sẽ tràn ra dải sọc vàng đen.
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.adminUnlockBody(
                        widget.user.displayName,
                        widget.user.username,
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                        height: 1.4,
                      ),
                    ),
                    // Tài khoản LDAP: mật khẩu thuộc hệ thống công ty (feature 041).
                    if (!widget.user.isLdapAccount) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        style: const TextStyle(color: AppColors.textPrimary),
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(
                            context,
                          )!.adminNewPasswordOptional,
                          labelStyle: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                          hintText: AppLocalizations.of(
                            context,
                          )!.adminMin8Chars,
                          hintStyle: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                        validator: (val) {
                          if (val != null && val.isNotEmpty && val.length < 8) {
                            return AppLocalizations.of(
                              context,
                            )!.adminNewPasswordMin8;
                          }
                          return null;
                        },
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.unreadRed,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _submitting ? null : () => Navigator.of(context).pop(),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: _submitting ? null : () => _submit(ref),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandBlue,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(AppLocalizations.of(context)!.adminUnlock),
            ),
          ],
        );
      },
    );
  }
}
