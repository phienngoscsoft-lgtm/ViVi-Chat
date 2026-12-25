import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/status_bar_style.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/api_client.dart' show ApiException;
import '../../data/auth_repository.dart';
import '../profile/profile_state.dart';
import '../../core/errors/user_facing_error.dart';
import '../../l10n/app_localizations.dart';

/// Che toàn bộ app bằng màn đổi mật khẩu khi mật khẩu hiện tại do admin đặt hộ.
///
/// Đây chỉ là lớp trải nghiệm — chốt chặn thật nằm ở backend
/// (`PasswordChangeEnforcementFilter` trả 403 `PASSWORD_CHANGE_REQUIRED` cho mọi
/// API trừ đổi mật khẩu). Nhờ vậy gate không cần chặn mọi route: chỉ cần bọc khu
/// vực người dùng vào ngay sau khi đăng nhập là đủ để họ không loay hoay với một
/// giao diện mà thao tác nào cũng lỗi. Phần chạy ngầm (realtime, danh sách hội
/// thoại…) không nằm dưới gate — tầng app tự giữ chúng lại theo cùng
/// [passwordChangeRequiredProvider].
class ForcedPasswordChangeGate extends ConsumerWidget {
  const ForcedPasswordChangeGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(passwordChangeRequiredProvider)) return child;
    return const _ForcedPasswordChangeScreen();
  }
}

class _ForcedPasswordChangeScreen extends ConsumerStatefulWidget {
  const _ForcedPasswordChangeScreen();

  @override
  ConsumerState<_ForcedPasswordChangeScreen> createState() =>
      _ForcedPasswordChangeScreenState();
}

class _ForcedPasswordChangeScreenState
    extends ConsumerState<_ForcedPasswordChangeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();

  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ref
          .read(authRepositoryProvider)
          .changePassword(_currentPassword.text, _newPassword.text);
      // Token mới đã được lưu cùng hồ sơ đã tắt cờ mustChangePassword; dựng lại
      // hồ sơ để gate nhường chỗ cho app ngay, không phải chờ `/api/me`.
      ref.invalidate(meProvider);
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.passwordChangedSuccess,
        );
      }
    } on ApiException catch (e) {
      setState(() {
        _error = e.code == 'INVALID_PASSWORD'
            ? AppLocalizations.of(context)!.forcedChangeWrongCurrent
            : e.message;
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: darkStatusBarIcons,
      child: Scaffold(
        backgroundColor: AppColors.paneAltBg,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.lock_reset_rounded,
                        size: 40,
                        color: AppColors.brandBlue,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        AppLocalizations.of(context)!.forcedChangeTitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        AppLocalizations.of(context)!.forcedChangeBody,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 24),
                      _PasswordField(
                        controller: _currentPassword,
                        label: AppLocalizations.of(context)!.oldPassword,
                        enabled: !_submitting,
                        validator: (value) => (value == null || value.isEmpty)
                            ? AppLocalizations.of(
                                context,
                              )!.currentPasswordRequired
                            : null,
                      ),
                      const SizedBox(height: 16),
                      _PasswordField(
                        controller: _newPassword,
                        label: AppLocalizations.of(context)!.newPassword,
                        enabled: !_submitting,
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return AppLocalizations.of(
                              context,
                            )!.newPasswordRequired;
                          }
                          if (value.length < 8)
                            return AppLocalizations.of(context)!.adminMin8Chars;
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      _PasswordField(
                        controller: _confirmPassword,
                        label: AppLocalizations.of(context)!.retypeNewPassword,
                        enabled: !_submitting,
                        validator: (value) => value != _newPassword.text
                            ? AppLocalizations.of(
                                context,
                              )!.retypePasswordMismatch
                            : null,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.unreadRed,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: _submitting ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brandBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Text(
                                AppLocalizations.of(context)!.changePassword,
                              ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => ref.read(authRepositoryProvider).logout(),
                        child: Text(
                          AppLocalizations.of(context)!.logout,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    required this.label,
    required this.enabled,
    required this.validator,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final String? Function(String?) validator;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _obscured,
      enabled: widget.enabled,
      style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
      decoration: InputDecoration(
        labelText: widget.label,
        labelStyle: const TextStyle(
          fontSize: 13,
          color: AppColors.textSecondary,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
        suffixIcon: IconButton(
          icon: Icon(
            _obscured
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            size: 20,
            color: AppColors.textSecondary,
          ),
          onPressed: () => setState(() => _obscured = !_obscured),
        ),
      ),
      validator: widget.validator,
    );
  }
}
