import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/message_hit.dart';
import 'highlight_text.dart';
import '../../chat/widgets/avatar_with_presence.dart';
import 'time_format.dart';
import '../../../../l10n/app_localizations.dart';

/// Tile một kết quả tin nhắn khớp. Layout 3 cột (avatar / nội dung / thời gian)
/// giống Zalo PC.
///
/// Hàng nội dung: dòng 1 = tên peer, dòng 2 = preview `Bạn: …` hoặc
/// `<Tên người gửi>: …` với phần khớp query tô brand-blue.
class MessageHitTile extends StatelessWidget {
  const MessageHitTile({
    super.key,
    required this.hit,
    required this.query,
    required this.onTap,
  });

  final MessageHit hit;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final timeLabel = formatHitTime(hit.dateTime);
    final prefix = hit.senderIsMe ? l10n.you : hit.senderDisplayName;
    final preview = '$prefix: ${hit.snippet}';

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AvatarWithPresence(
              displayName: hit.peer.displayName,
              seed: hit.peer.id,
              avatar: hit.peer.avatar,
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          hit.peer.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        timeLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  HighlightText(
                    text: preview,
                    query: query,
                    maxLines: 2,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
