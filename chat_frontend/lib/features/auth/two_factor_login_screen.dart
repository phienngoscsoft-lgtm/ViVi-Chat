import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/user_facing_error.dart';
import '../../core/theme/app_colors.dart';
import '../../data/api_client.dart' show ApiException;
import '../../data/auth_repository.dart';
import '../../l10n/app_localizations.dart';

/// Bước 2 đăng nhập (feature 043): mã 6 số từ app Authenticator hoặc mã dự phòng.
class TwoFactorLoginScreen extends ConsumerStatefulWidget {
  const TwoFactorLoginScreen({super.key, required this.challengeToken});

  final String challengeToken;

  @override
  ConsumerState<TwoFactorLoginScreen> createState() =>
      _TwoFactorLoginScreenState();
}

class _TwoFactorLoginScreenState extends ConsumerState<TwoFactorLoginScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.trim().isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .completeTwoFactorLogin(widget.challengeToken, _code.text.trim());
      if (mounted) context.go('/conversations');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = friendlyErrorMessage(e));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: const Color(0xFFE5F0FF),
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 40,
                    color: AppColors.brandBlue,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.twoFactorLoginTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.twoFactorLoginBody,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _code,
                    autofocus: true,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, letterSpacing: 4),
                    decoration: InputDecoration(
                      hintText: l10n.twoFactorCodeOrRecoveryHint,
                      hintStyle: const TextStyle(
                        fontSize: 14,
                        letterSpacing: 0,
                      ),
                      border: const OutlineInputBorder(),
                      errorText: _error,
                      errorMaxLines: 2,
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(l10n.twoFactorConfirm),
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
