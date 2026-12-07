import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/group_hit.dart';
import 'highlight_text.dart';
import '../../../l10n/app_localizations.dart';

/// Tile cho một group room trong kết quả search. Hiển thị icon/avatar nhóm + tên nhóm
/// với phần khớp query được tô brand-blue và số lượng thành viên.
class GroupHitTile extends StatelessWidget {
  const GroupHitTile({
    super.key,
    required this.group,
    required this.query,
    this.isHidden = false,
    required this.onTap,
  });

  final GroupHit group;
  final String query;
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
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.brandBlue,
              ),
              child: const Icon(Icons.group, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HighlightText(
                    text: group.name,
                    query: query,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppLocalizations.of(
                      context,
                    )!.memberCount(group.memberCount),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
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
