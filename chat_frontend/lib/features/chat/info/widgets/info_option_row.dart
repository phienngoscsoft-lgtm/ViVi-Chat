import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Một dòng tuỳ chọn của bảng Info kiểu Viber: cao 44px, biểu tượng xám nhỏ,
/// nhãn ở trái; bên phải là công tắc (khi [toggleValue] khác null) hoặc không
/// có gì. Dùng chung cho bảng Info tin nhắn riêng và bảng Info nhóm.
class InfoOptionRow extends StatelessWidget {
  const InfoOptionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.toggleValue,
    this.enabled = true,
    this.danger = false,
  });

  static const double height = 44;

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Khác null → vẽ công tắc bật/tắt ở bên phải, bấm vào dòng hay công tắc
  /// đều gọi [onTap].
  final bool? toggleValue;

  /// False = làm mờ nhưng vẫn bấm được, để [onTap] giải thích vì sao chưa
  /// dùng được.
  final bool enabled;

  /// Dòng nguy hiểm (vd "Rời nhóm") — chữ đỏ như "Block this contact" của Viber.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final foreground = danger
        ? AppColors.unreadRed
        : (enabled ? AppColors.textPrimary : AppColors.textSecondary);
    final toggle = toggleValue;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppColors.infoSectionGap, width: 1),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: danger ? AppColors.unreadRed : AppColors.textSecondary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                // Nhãn nút cũ có thể chứa xuống dòng ("Thêm\nthành viên").
                label.replaceAll('\n', ' '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: foreground),
              ),
            ),
            if (toggle != null)
              Transform.scale(
                scale: 0.7,
                child: Switch(
                  value: toggle && enabled,
                  onChanged: (_) => onTap(),
                  activeTrackColor: AppColors.brandBlue,
                  inactiveTrackColor: AppColors.paneAltBg,
                  inactiveThumbColor: AppColors.textSecondary,
                  trackOutlineColor: WidgetStateProperty.all(AppColors.divider),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
