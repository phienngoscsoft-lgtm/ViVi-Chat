import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/pin.dart';
import '../../../l10n/app_localizations.dart';

/// System message dạng chip ở giữa timeline cho 1 sự kiện ghim/bỏ ghim.
///
/// Style theo Zalo: nền xám nhạt bo tròn, icon pin (có dấu × nếu unpin), text
/// "Bạn/{peer} đã (bỏ) ghim tin nhắn **{preview}** .", kèm link "Xem" (chỉ cho
/// hành động ghim — bỏ ghim không có "Xem").
class PinEventChip extends StatelessWidget {
  const PinEventChip({
    super.key,
    required this.event,
    required this.actorLabel,
    required this.onTapMessage,
  });

  final PinEventEntry event;

  /// Tên hiển thị actor — "Bạn" nếu actor == myId, ngược lại là peer display name.
  final String actorLabel;

  /// Callback khi user tap link "Xem" → scroll tới tin nhắn gốc.
  /// Bỏ qua nếu null (vd: tin gốc đã bị xoá ở client).
  final VoidCallback? onTapMessage;

  @override
  Widget build(BuildContext context) {
    final isPin = event.action == PinEventAction.pin;
    final l10n = AppLocalizations.of(context)!;
    final verb = isPin ? l10n.verbPinned : l10n.verbUnpinned;
    final previewText = event.messagePreview.isEmpty
        ? l10n.fallbackMessagePreview
        : event.messagePreview;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.paneAltBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.divider),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isPin ? Icons.push_pin : Icons.push_pin_outlined,
                  size: 14,
                  color: isPin ? AppColors.brandBlue : AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                      children: [
                        TextSpan(text: '$actorLabel $verb '),
                        TextSpan(
                          text: previewText,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const TextSpan(text: ' .'),
                      ],
                    ),
                  ),
                ),
                if (isPin && onTapMessage != null) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    onTap: onTapMessage,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        l10n.view,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.brandBlue,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
