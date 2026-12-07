import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import 'widgets/auth_chrome.dart';
import 'widgets/auth_form_fields.dart';
import '../../l10n/app_localizations.dart';

/// Màn "Quên mật khẩu". Backend hiện chưa có endpoint reset password
/// (`/api/auth/forgot-password`), nên màn này chỉ làm UI form + thông báo
/// "tính năng đang phát triển" khi user submit — KHÔNG gọi mạng để tránh
/// hứa hẹn không thực hiện được.
///
/// Khi backend mở endpoint, thay block `_submit()` bằng call repository
/// tương ứng. Visual giữ nguyên — chỉ thay state success → info banner.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _username = TextEditingController();
  bool _busy = false;
  String? _info;

  @override
  void initState() {
    super.initState();
    _username.addListener(_onChanged);
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  bool get _canSubmit => _username.text.trim().isNotEmpty;

  Future<void> _submit() async {
    if (!_canSubmit || _busy) return;
    setState(() {
      _busy = true;
      _info = null;
    });
    // Mô phỏng độ trễ network để UX có cảm giác "đang gửi"; KHÔNG fake thành
    // công cho server — chỉ báo chức năng đang phát triển.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _info = AppLocalizations.of(context)!.forgotPasswordNotAvailable;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthChrome(
      title: 'Chat',
      subtitle: AppLocalizations.of(context)!.forgotPasswordSubtitle,
      cardTitle: AppLocalizations.of(context)!.forgotPasswordTitle,
      children: [
        if (_info != null) AuthInfoBanner(message: _info!),
        AuthTextField(
          controller: _username,
          hintText: AppLocalizations.of(context)!.usernameHint,
          icon: Icons.person_outline,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 24),
        AuthPrimaryButton(
          label: AppLocalizations.of(context)!.sendRequest,
          onPressed: _submit,
          busy: _busy,
          enabled: _canSubmit,
        ),
        const SizedBox(height: 12),
        const Divider(height: 1),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: _busy ? null : () => context.go('/login'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.brandBlue,
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(AppLocalizations.of(context)!.backToSignIn),
          ),
        ),
      ],
    );
  }
}
