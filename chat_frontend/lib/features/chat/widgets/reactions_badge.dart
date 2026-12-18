import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import 'emoji_image.dart';
import 'reaction_users_sheet.dart';

/// Chiều cao chung của cụm reaction dán ở mép dưới bubble (badge + nút thả
/// nhanh). Bubble dùng hằng này để tính phần tràn ra ngoài mép, nên hai bên
/// luôn khớp nhau.
const double kReactionsBarHeight = 22;

/// Cỡ emoji trong badge — chiếm gần trọn chiều cao badge, chỉ chừa lề mỏng, để
/// emoji là thứ đập vào mắt chứ không phải cái vỏ bao quanh nó.
const double _badgeEmojiSize = 16;

/// Số **loại** emoji tối đa hiện trên badge (kiểu Zalo). Loại thứ tư trở đi
/// không hiện icon riêng, chỉ cộng vào tổng số lượt — badge giữ được bề ngang
/// vừa với bubble tin ngắn, và ai muốn xem đủ thì mở danh sách.
const int kMaxBadgeEmojis = 3;

/// Lề ngang trong badge (mỗi bên).
const double _badgePaddingH = 4;

/// Bề ngang **ước lượng** của cụm reaction (badge + nút thả nhanh) — bubble
/// dùng để chừa min-width sao cho cụm không bị cắt. Ước lượng, không phải đo
/// thật: chỉ cần đủ sát để bubble không hụt trong các trường hợp thường gặp.
double reactionsClusterWidth({
  required int distinctEmojiCount,
  required bool withQuickLike,
}) {
  final shownEmojis = distinctEmojiCount.clamp(0, kMaxBadgeEmojis);
  const emojiSlot = _badgeEmojiSize + 3; // emoji + khe phải
  const countSlot = 16.0; // chỗ cho số lượt tối đa 2 chữ số ở fontSize 12
  final badge = 2 * _badgePaddingH + shownEmojis * emojiSlot + countSlot;
  return withQuickLike ? badge + 4 + kReactionsBarHeight : badge;
}

/// Badge gom các emoji đã thả + tổng số, dán ở mép dưới bubble.
///
/// Số lượt luôn hiển thị (kể cả khi mới có 1 người thả) — đọc được ngay có
/// bao nhiêu người phản ứng mà không phải mở danh sách.
class ReactionsBadge extends StatelessWidget {
  const ReactionsBadge({
    super.key,
    required this.emojis,
    required this.totalCount,
    required this.onTap,
    this.users = const [],
  });

  final List<String> emojis;
  final int totalCount;
  final VoidCallback onTap;

  /// Người đã thả — dùng cho tooltip hover. Rỗng (vd caller chưa tra được tên)
  /// → badge vẫn hiện bình thường, chỉ không có tooltip.
  final List<ReactionUser> users;

  @override
  Widget build(BuildContext context) {
    if (emojis.isEmpty) return const SizedBox.shrink();
    final tooltip = reactionUsersTooltip(users);
    final badge = _buildBadge();
    if (tooltip == null) return badge;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 300),
      textStyle: const TextStyle(fontSize: 12.5, color: Colors.white),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.brandBlue,
        borderRadius: BorderRadius.circular(8),
      ),
      child: badge,
    );
  }

  Widget _buildBadge() {
    return Material(
      color: AppColors.paneBg,
      elevation: 1,
      shape: const StadiumBorder(
        side: BorderSide(color: AppColors.divider, width: 1),
      ),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: kReactionsBarHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _badgePaddingH),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final emoji in emojis.take(kMaxBadgeEmojis))
                  Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: EmojiImage(emoji: emoji, size: _badgeEmojiSize),
                  ),
                if (totalCount > 0)
                  Text(
                    '$totalCount',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cỡ emoji khi nút thả nhanh đang mang chính biểu cảm của người dùng — nhỏ
/// hơn badge một chút vì khung tròn hẹp hơn khung stadium của badge.
const double _quickLikeEmojiSize = 15;

/// Nút tròn đứng cạnh [ReactionsBadge]. Trên desktop, hover vào nút này mở
/// picker 6 emoji (bubble quản lý phần đó qua overlay).
///
/// Hai trạng thái:
/// - Chưa thả gì → 👍 nét viền, chạm là thả nhanh một lượt thích.
/// - Đã thả emoji nào đó → nút mang chính emoji ấy trên nền xanh nhạt, chạm là
///   **gỡ** biểu cảm. Nếu vẫn hiện 👍 thì chạm sẽ đổi emoji chứ không gỡ, và
///   người dùng không còn đường gỡ nào ngoài việc mò ra picker.
class ReactionQuickLikeButton extends StatelessWidget {
  const ReactionQuickLikeButton({
    super.key,
    required this.onTap,
    this.selectedEmoji,
  });

  final VoidCallback onTap;

  /// Emoji chính người dùng đang thả lên tin này; null = chưa thả gì.
  final String? selectedEmoji;

  @override
  Widget build(BuildContext context) {
    final myEmoji = selectedEmoji;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: kReactionsBarHeight,
          height: kReactionsBarHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            // Nền xanh nhạt khi đang mang biểu cảm của mình — cùng ngôn ngữ
            // với emoji được chọn trong picker.
            color: myEmoji == null ? AppColors.paneBg : AppColors.brandBlueSoft,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.divider, width: 1),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
          // Nét viền đơn sắc — nút lúc này là "thả nhanh", không phải một
          // reaction đã có, nên không tô màu như emoji trong badge kế bên.
          child: myEmoji == null
              ? const Icon(
                  AppIcons.react,
                  size: 14,
                  color: AppColors.textSecondary,
                )
              : EmojiImage(emoji: myEmoji, size: _quickLikeEmojiSize),
        ),
      ),
    );
  }
}
