import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../data/message_repository.dart';
import '../../../../data/models/avatar.dart';
import '../../../global_search/widgets/highlight_text.dart';
import '../../widgets/avatar_with_presence.dart';
import '../../../../l10n/app_localizations.dart';

/// Một dòng kết quả search trong panel. Render khác nhau giữa text và file
/// hit. Tap → callback (caller xử lý scroll-to-message).
class SearchResultTile extends StatelessWidget {
  const SearchResultTile({
    super.key,
    required this.hit,
    required this.query,
    required this.senderLabel,
    required this.senderSeed,
    this.senderAvatar,
    required this.onTap,
  });

  final SearchHit hit;
  final String query;
  final String senderLabel;
  final String senderSeed;

  /// Ảnh đại diện người gửi — null thì hiện chữ cái đầu của [senderLabel].
  final Avatar? senderAvatar;
  final VoidCallback onTap;

  static final _df = DateFormat('dd/MM/yyyy · HH:mm');

  @override
  Widget build(BuildContext context) {
    final ts = _df.format(hit.createdAt.toLocal());
    return Material(
      color: Colors.transparent,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AvatarWithPresence(
                displayName: senderLabel,
                seed: senderSeed,
                avatar: senderAvatar,
                size: 36,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            senderLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          ts,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (hit.isFile)
                      _FileHitBody(hit: hit, query: query)
                    else
                      HighlightText(
                        text: hit.text ?? '',
                        query: query,
                        maxLines: 2,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                          height: 1.35,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileHitBody extends StatelessWidget {
  const _FileHitBody({required this.hit, required this.query});

  final SearchHit hit;
  final String query;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final name = hit.attachmentName ?? l10n.unnamedFile;
    final size = _humanSize(hit.attachmentSize);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.paneAltBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.brandBlue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.insert_drive_file_outlined,
              size: 18,
              color: AppColors.brandBlue,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HighlightText(
                  text: name,
                  query: query,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (size != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    size,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String? _humanSize(int? bytes) {
    if (bytes == null || bytes <= 0) return null;
    const units = ['B', 'KB', 'MB', 'GB'];
    double v = bytes.toDouble();
    int i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(v < 10 && i > 0 ? 1 : 0)} ${units[i]}';
  }
}
