import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/status_bar_style.dart';
import '../../data/api_client.dart';
import '../../data/auth_repository.dart';
import 'two_factor_login_screen.dart';
import '../../l10n/app_localizations.dart';
import '../../core/errors/user_facing_error.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _busy = false;
  String? _error;
  bool _passwordVisible = false;
  bool _isFormValid = false;

  @override
  void initState() {
    super.initState();
    _username.addListener(_validateForm);
    _password.addListener(_validateForm);
    _usernameFocus.addListener(_onFocusChange);
    _passwordFocus.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _validateForm() {
    final isValid =
        _username.text.trim().isNotEmpty && _password.text.isNotEmpty;
    if (isValid != _isFormValid) {
      setState(() {
        _isFormValid = isValid;
      });
    }
  }

  void _onFocusChange() {
    setState(() {});
  }

  Future<void> _submit() async {
    if (!_isFormValid) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .login(_username.text.trim(), _password.text);
      if (mounted) context.go('/conversations');
    } on TwoFactorRequiredException catch (challenge) {
      // Feature 043: đúng mật khẩu, còn bước nhập mã.
      if (mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                TwoFactorLoginScreen(challengeToken: challenge.challengeToken),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _errorMessage(context, e));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _errorMessage(BuildContext context, ApiException e) {
    if (e.status == 401) {
      return AppLocalizations.of(context)!.errInvalidCredentials;
    }
    return friendlyErrorMessage(e);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: darkStatusBarIcons,
      child: Scaffold(
        backgroundColor: const Color(0xFFE5F0FF), // Soft light blue bg
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
              child: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // App Logo
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.brandBlue.withOpacity(0.25),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset(
                          'assets/app_icon.png',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'ViVi Chat',
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        color: AppColors.brandBlue,
                        letterSpacing: -1.0,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // App Logo subtext
                    Text(
                      l10n.loginSubTitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        color: AppColors.textPrimary,
                        height: 1.4,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: [
                          const BoxShadow(
                            color: Color(0x0F000000),
                            blurRadius: 16,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Tab Header: Đăng nhập với mật khẩu
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            child: Text(
                              l10n.loginWithPassword,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF323232),
                              ),
                            ),
                          ),
                          const Divider(height: 1, color: Color(0xFFEBECF0)),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 24,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 8),
                                // Username Input Row
                                Container(
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: _usernameFocus.hasFocus
                                            ? AppColors.brandBlue
                                            : const Color(0xFFEBECF0),
                                        width: _usernameFocus.hasFocus
                                            ? 1.8
                                            : 1.0,
                                      ),
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.person_outline_rounded,
                                        color: AppColors.textSecondary,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: TextField(
                                          controller: _username,
                                          focusNode: _usernameFocus,
                                          keyboardType: TextInputType.text,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            color: AppColors.textPrimary,
                                          ),
                                          decoration: InputDecoration(
                                            hintText: l10n.username,
                                            hintStyle: const TextStyle(
                                              color: AppColors.textSecondary,
                                              fontWeight: FontWeight.w400,
                                              fontSize: 14,
                                            ),
                                            border: InputBorder.none,
                                            enabledBorder: InputBorder.none,
                                            focusedBorder: InputBorder.none,
                                            filled: false,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                          onSubmitted: (_) {
                                            FocusScope.of(
                                              context,
                                            ).requestFocus(_passwordFocus);
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 24),
                                // Password Input Row
                                Container(
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: _passwordFocus.hasFocus
                                            ? AppColors.brandBlue
                                            : const Color(0xFFEBECF0),
                                        width: _passwordFocus.hasFocus
                                            ? 1.8
                                            : 1.0,
                                      ),
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.lock_outline_rounded,
                                        color: AppColors.textSecondary,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: TextField(
                                          controller: _password,
                                          focusNode: _passwordFocus,
                                          obscureText: !_passwordVisible,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            color: AppColors.textPrimary,
                                          ),
                                          decoration: InputDecoration(
                                            hintText: l10n.password,
                                            hintStyle: const TextStyle(
                                              color: AppColors.textSecondary,
                                              fontWeight: FontWeight.w400,
                                              fontSize: 14,
                                            ),
                                            border: InputBorder.none,
                                            enabledBorder: InputBorder.none,
                                            focusedBorder: InputBorder.none,
                                            filled: false,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                          onSubmitted: (_) {
                                            if (_isFormValid) _submit();
                                          },
                                        ),
                                      ),
                                      IconButton(
                                        icon: Icon(
                                          _passwordVisible
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                          color: AppColors.textSecondary,
                                          size: 20,
                                        ),
                                        onPressed: () {
                                          setState(() {
                                            _passwordVisible =
                                                !_passwordVisible;
                                          });
                                        },
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        splashRadius: 20,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 24),
                                if (_error != null) ...[
                                  Text(
                                    _error!,
                                    style: const TextStyle(
                                      color: AppColors.unreadRed,
                                      fontSize: 13,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 16),
                                ],
                                // Submit Login Button
                                MouseRegion(
                                  cursor: _isFormValid && !_busy
                                      ? SystemMouseCursors.click
                                      : SystemMouseCursors.basic,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    height: 44,
                                    child: ElevatedButton(
                                      onPressed: (_isFormValid && !_busy)
                                          ? _submit
                                          : null,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _isFormValid
                                            ? AppColors.brandBlue
                                            : const Color(0xFF99C2FF),
                                        disabledBackgroundColor: const Color(
                                          0xFF99C2FF,
                                        ),
                                        foregroundColor: Colors.white,
                                        disabledForegroundColor: const Color(
                                          0xE5FFFFFF,
                                        ),
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                      ),
                                      child: _busy
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                      Color
                                                    >(Colors.white),
                                              ),
                                            )
                                          : Text(
                                              l10n.loginWithPassword,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// A helper widget that handles hover styles in Flutter Web
class HoverText extends StatefulWidget {
  final String text;
  final TextStyle baseStyle;
  final TextStyle hoverStyle;
  final VoidCallback onTap;

  const HoverText({
    super.key,
    required this.text,
    required this.baseStyle,
    required this.hoverStyle,
    required this.onTap,
  });

  @override
  State<HoverText> createState() => _HoverTextState();
}

class _HoverTextState extends State<HoverText> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Text(
          widget.text,
          style: _isHovered ? widget.hoverStyle : widget.baseStyle,
        ),
      ),
    );
  }
}
