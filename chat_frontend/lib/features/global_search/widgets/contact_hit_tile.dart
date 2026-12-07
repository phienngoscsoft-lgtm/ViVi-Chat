import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/user_summary.dart';
import '../../chat/widgets/avatar_with_presence.dart';
import 'highlight_text.dart';

/// Tile cho một contact trong kết quả search. Hiển thị avatar tròn + tên hiển
/// thị với phần khớp query được tô brand-blue.
class ContactHitTile extends StatelessWidget {
  const ContactHitTile({
    super.key,
    required this.user,
    required this.query,
    this.subtitle,
    this.isHidden = false,
    required this.onTap,
  });

  final UserSummary user;
  final String query;
  final String? subtitle;
  final bool isHidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            AvatarWithPresence(
              displayName: user.displayName,
              seed: user.id,
              avatar: user.avatar,
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HighlightText(
                    text: user.displayName,
                    query: query,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    HighlightText(
                      text: subtitle!,
                      query: query,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (isHidden) ...[
              const SizedBox(width: 8),
              const Icon(
                Icons.lock_outline,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
