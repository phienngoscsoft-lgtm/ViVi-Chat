import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/my_documents_storage.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 031 (FR-012) — Nhãn "còn N ngày" trên nội dung lưu tạm.
///
/// Ba mức khẩn theo thời gian còn lại: người dùng cần thấy sự khác nhau giữa
/// "còn 25 ngày" (biết là được) và "còn 2 ngày" (phải làm gì đó ngay).
class TemporaryBadge extends StatelessWidget {
  const TemporaryBadge({
    super.key,
    required this.expiresAt,
    this.compact = false,
  });

  /// Mốc hết hạn (epoch millis). Mục dài hạn không có mốc này nên không vẽ nhãn.
  final int? expiresAt;

  /// Bản gọn cho ô lưới ảnh, chỉ còn số ngày.
  final bool compact;

  static const int urgentDays = 3;
  static const int soonDays = 7;

  @override
  Widget build(BuildContext context) {
    final at = expiresAt;
    if (at == null) return const SizedBox.shrink();

    final days = daysUntil(at);
    final color = _colorFor(days);
    final l10n = AppLocalizations.of(context)!;
    final label = days == 0 ? l10n.expiresToday : l10n.daysLeft(days);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(compact ? 4 : 6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule, size: compact ? 10 : 13, color: color),
          const SizedBox(width: 3),
          Text(
            compact ? l10n.daysShort(days) : label,
            style: TextStyle(
              fontSize: compact ? 10 : 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  static Color _colorFor(int days) {
    if (days <= urgentDays) return AppColors.danger;
    if (days <= soonDays) return const Color(0xFFE07C00);
    return AppColors.textSecondary;
  }
}
