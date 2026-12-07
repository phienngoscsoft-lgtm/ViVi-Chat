import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../widgets/dismiss_keyboard_area.dart';
import '../../../../l10n/app_localizations.dart';

/// Feature 014 — Welcome card hiển thị khi room chưa có tin user nào (giống
/// Zalo). Thay cho việc render tin SYSTEM "Nhóm đã được tạo" dạng pill.
///
/// Bố cục:
/// - Tên nhóm bold lớn ở giữa
/// - Row 3 avatar mini của các thành viên đầu (optional)
/// - Card xám nhạt với 3 dòng hướng dẫn:
///   1. Mời thêm bạn vào nhóm (link xanh, tap → add member)
///   2. Gõ @ để Nhắc đến (link xanh)
///   3. Chọn "Trả lời" để trích dẫn
class RoomWelcomeCard extends StatelessWidget {
  const RoomWelcomeCard({
    super.key,
    required this.roomName,
    this.memberAvatarsBuilder,
    this.onInviteTap,
  });

  final String roomName;

  /// Builder render row avatar thành viên — caller cung cấp để decouple
  /// khỏi data source (composite avatar reusable).
  final WidgetBuilder? memberAvatarsBuilder;

  /// Tap "Mời thêm bạn" — caller dispatch (vd mở dialog add member).
  /// Null → text không phải link.
  final VoidCallback? onInviteTap;

  @override
  Widget build(BuildContext context) {
    // AlwaysDraggableFill chứ không phải SingleChildScrollView trần: thẻ này
    // là toàn bộ nội dung của nhóm chưa có tin, nên vuốt ở bất kỳ đâu trên
    // khung — kể cả khoảng trống quanh thẻ — phải ẩn được bàn phím.
    return AlwaysDraggableFill(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                roomName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              if (memberAvatarsBuilder != null) ...[
                memberAvatarsBuilder!(context),
                const SizedBox(height: 16),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.paneBg,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Column(
                    children: [
                      _HintRow(
                        iconBg: const Color(0xFFE5F0FF),
                        icon: Icons.group_add_outlined,
                        iconColor: AppColors.brandBlue,
                        children: [
                          _LinkSpan(
                            text: AppLocalizations.of(context)!.welcomeInvite,
                            onTap: onInviteTap,
                          ),
                          TextSpan(
                            text: AppLocalizations.of(context)!.welcomeToGroup,
                          ),
                          TextSpan(
                            text: roomName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _HintRow(
                        iconBg: const Color(0xFFFDECEC),
                        icon: Icons.alternate_email,
                        iconColor: const Color(0xFFE34D4D),
                        children: [
                          TextSpan(
                            text: AppLocalizations.of(context)!.welcomeType,
                          ),
                          const TextSpan(
                            text: '@',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(
                            text: AppLocalizations.of(context)!.welcomeTo,
                          ),
                          _LinkSpan(
                            text: AppLocalizations.of(context)!.welcomeMention,
                          ),
                          TextSpan(
                            text: AppLocalizations.of(
                              context,
                            )!.welcomeOfColleagues,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _HintRow(
                        iconBg: const Color(0xFFF3EAFB),
                        icon: Icons.format_quote_outlined,
                        iconColor: const Color(0xFF8B5CF6),
                        children: [
                          TextSpan(
                            text: AppLocalizations.of(context)!.welcomeChoose,
                          ),
                          TextSpan(
                            text: AppLocalizations.of(
                              context,
                            )!.welcomeReplyQuoted,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(
                            text: AppLocalizations.of(context)!.welcomeToQuote,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HintRow extends StatelessWidget {
  const _HintRow({
    required this.iconBg,
    required this.icon,
    required this.iconColor,
    required this.children,
  });

  final Color iconBg;
  final IconData icon;
  final Color iconColor;
  final List<InlineSpan> children;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text.rich(
              TextSpan(
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textPrimary,
                  height: 1.4,
                ),
                children: children,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Inline link span dùng cho hướng dẫn. Nếu [onTap] non-null → highlight
/// brandBlue + clickable. Null → vẫn brandBlue nhưng không tap được (text
/// như khẳng định, không phải link tương tác — fallback an toàn).
class _LinkSpan extends WidgetSpan {
  _LinkSpan({required String text, VoidCallback? onTap})
    : super(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: _LinkText(text: text, onTap: onTap),
      );
}

class _LinkText extends StatelessWidget {
  const _LinkText({required this.text, this.onTap});
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final span = Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        color: AppColors.brandBlue,
        fontWeight: FontWeight.w500,
      ),
    );
    if (onTap == null) return span;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: span),
    );
  }
}
