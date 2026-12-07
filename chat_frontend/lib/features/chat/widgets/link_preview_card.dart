import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/link_preview.dart';

/// Feature 017 — Rich card render link preview (giống Zalo).
///
/// Layout từ trên xuống:
///   - URL gốc (link xanh, max 2 dòng) — bỏ khi [showUrl] = false
///   - Image og:image (16:9, fallback grey placeholder)
///   - Title (bold)
///   - Site name (caption xám)
///   - Domain (link xanh nhỏ)
///
/// Tap toàn card → mở URL ở browser/tab mới. Không hiển thị description
/// để giữ card gọn (giống Zalo).
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({
    super.key,
    required this.preview,
    this.isMe = true,
    this.showUrl = true,
  });

  final LinkPreview preview;

  /// Có in dòng URL gốc ở đầu thẻ không. Tắt khi thẻ nằm dưới nội dung tin
  /// nhắn: URL đã có sẵn trong phần chữ, in lại chỉ lặp.
  final bool showUrl;

  /// Bubble của tôi (xanh nhạt) vs peer (trắng) — quyết định màu link/URL.
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final urlColor = isMe ? AppColors.brandBlue : AppColors.brandBlue;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => _openUrl(preview.url),
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // URL gốc — wrap tự nhiên 2 dòng max
          if (showUrl)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
              child: Text(
                preview.url,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  color: urlColor,
                  decoration: TextDecoration.underline,
                  decorationColor: urlColor,
                  height: 1.3,
                ),
              ),
            ),
          // Image preview (nếu có og:image)
          if (preview.imageUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: AspectRatio(
                aspectRatio: 16 / 10,
                child: CachedNetworkImage(
                  imageUrl: preview.imageUrl!,
                  fit: BoxFit.cover,
                  memCacheWidth: 400,
                  memCacheHeight: 250,
                  placeholder: (c, _) => Container(color: Colors.white),
                  errorWidget: (c, _, _) => Container(
                    color: AppColors.paneAltBg,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.image_outlined,
                      color: AppColors.textSecondary,
                      size: 32,
                    ),
                  ),
                ),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
              padding: const EdgeInsets.symmetric(vertical: 24),
              alignment: Alignment.center,
              child: const Icon(
                Icons.public,
                color: AppColors.textSecondary,
                size: 32,
              ),
            ),
          // Title (bold)
          if (preview.title != null) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                preview.title!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  height: 1.3,
                ),
              ),
            ),
          ],
          // Site name (caption)
          if (preview.siteName != null) ...[
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                preview.siteName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
          // Domain — link nhỏ
          if (preview.domain != null) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                preview.domain!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: urlColor),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
