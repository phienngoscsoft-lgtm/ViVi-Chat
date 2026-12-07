import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../profile/settings_state.dart';

/// Chrome dùng chung cho 3 màn auth (login / register / forgot password).
///
/// Layout:
///   - Nền gradient nhẹ trắng → xanh nhạt (cảm giác Zalo Web).
///   - Logo lớn ở trên + subtitle.
///   - Card trắng centered (max 420dp) chứa nội dung do caller cung cấp.
///   - Footer ngôn ngữ (mock, không action — placeholder cho future i18n).
class AuthChrome extends StatelessWidget {
  const AuthChrome({
    super.key,
    required this.title,
    required this.subtitle,
    required this.cardTitle,
    required this.children,
    this.footer,
  });

  /// Logo lớn (vd "Chat").
  final String title;

  /// Dòng mô tả nhỏ phía dưới logo (vd "Đăng nhập tài khoản…").
  final String subtitle;

  /// Tiêu đề trong card (vd "Đăng nhập với mật khẩu").
  final String cardTitle;

  /// Nội dung body của card (fields, buttons, links).
  final List<Widget> children;

  /// Widget tuỳ chọn hiển thị ngay dưới card (vd banner CTA).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFEFF3FF), Color(0xFFFFFFFF)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.brandBlue,
                        fontSize: 48,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _AuthCard(title: cardTitle, children: children),
                    if (footer != null) ...[
                      const SizedBox(height: 16),
                      footer!,
                    ],
                    const SizedBox(height: 32),
                    const _LanguageSwitcher(),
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

class _AuthCard extends StatelessWidget {
  const _AuthCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }
}

class _LanguageSwitcher extends ConsumerWidget {
  const _LanguageSwitcher();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(appSettingsProvider).language;
    final notifier = ref.read(appSettingsProvider.notifier);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _LanguageOption(
          label: 'Tiếng Việt',
          selected: language == 'vi',
          onTap: () => notifier.updateLanguage('vi'),
        ),
        const SizedBox(width: 16),
        _LanguageOption(
          label: 'English',
          selected: language == 'en',
          onTap: () => notifier.updateLanguage('en'),
        ),
      ],
    );
  }
}

/// Tên ngôn ngữ luôn viết bằng chính ngôn ngữ đó (không dịch) để người không
/// đọc được ngôn ngữ đang hiện vẫn tìm ra lựa chọn của mình.
class _LanguageOption extends StatelessWidget {
  const _LanguageOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: selected ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: selected ? null : onTap,
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.brandBlue : AppColors.textSecondary,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}
