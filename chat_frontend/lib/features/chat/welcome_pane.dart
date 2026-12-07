import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';

/// Empty state cho pane phải khi chưa chọn cuộc trò chuyện (chế độ wide).
/// Logo + tiêu đề + sub-copy + vài gợi ý tính năng, không có carousel.
class WelcomePane extends StatelessWidget {
  const WelcomePane({super.key});

  static List<_FeatureHint> _hints(AppLocalizations l10n) => [
    _FeatureHint(Icons.chat_bubble_outline_rounded, l10n.welcomeHintMessaging),
    _FeatureHint(Icons.videocam_outlined, l10n.welcomeHintCalls),
    _FeatureHint(Icons.folder_open_outlined, l10n.welcomeHintDocuments),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.paneBg, AppColors.paneAltBg],
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _LogoBadge(),
                const SizedBox(height: 28),
                Text(
                  AppLocalizations.of(context)!.welcomeTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  AppLocalizations.of(context)!.welcomeBody,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: _hints(
                    AppLocalizations.of(context)!,
                  ).map((hint) => _HintChip(hint)).toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LogoBadge extends StatelessWidget {
  const _LogoBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.paneBg,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: AppColors.divider),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandBlue.withValues(alpha: 0.12),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Image.asset(
          'assets/app_icon.png',
          width: 84,
          height: 84,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

class _FeatureHint {
  const _FeatureHint(this.icon, this.label);

  final IconData icon;
  final String label;
}

class _HintChip extends StatelessWidget {
  const _HintChip(this.hint);

  final _FeatureHint hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.brandBlueSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(hint.icon, size: 16, color: AppColors.brandBlue),
          const SizedBox(width: 7),
          Text(
            hint.label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.brandBlueDark,
            ),
          ),
        ],
      ),
    );
  }
}
