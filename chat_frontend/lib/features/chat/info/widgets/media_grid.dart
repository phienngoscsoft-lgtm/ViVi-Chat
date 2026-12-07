import 'package:flutter/material.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/shared_item.dart';
import '../../widgets/video_poster.dart';
import 'empty_state.dart';
import 'media_thumb_actions.dart';
import 'media_thumb_image.dart';

/// Lưới 4×2 = 8 thumbnail ảnh/video gần nhất — Feature 013 US2.
/// Video có icon play overlay góc dưới-phải để phân biệt với ảnh tĩnh.
/// Khi items rỗng → hiển thị empty state văn xuôi (FR-017).
///
/// Khi `myUserId` được truyền → wrap mỗi thumbnail bằng `MediaThumbWithActions`
/// (hover → 2 icon Chia sẻ / Tuỳ chọn → popup menu). `onAction` được gọi khi
/// user chọn một mục trong menu.
class MediaGrid extends StatelessWidget {
  const MediaGrid({
    super.key,
    required this.items,
    this.onTap,
    this.myUserId,
    this.onAction,
    this.maxItems = _defaultMaxItems,
    this.markOverflow = false,
  });

  static const int _defaultMaxItems = 8;

  final List<MediaItem> items;
  final void Function(MediaItem)? onTap;

  /// Id user hiện tại — dùng để xác định tin do user gửi (`canRecall`).
  /// Null = không hiện hover-action (mobile hoặc context chưa biết myId).
  final String? myUserId;

  /// Callback nhận (item, action) khi user chọn 1 mục trong popup menu hoặc
  /// click icon Chia sẻ. Null → không gắn hover-action.
  final void Function(MediaItem, MediaThumbActionType)? onAction;

  /// Số ô tối đa được vẽ (lưới luôn 4 cột).
  final int maxItems;

  /// True = khi còn ảnh chưa vẽ hết, ô cuối phủ tối + "•••" (kiểu Zalo) để
  /// người dùng biết bấm vào sẽ xem tiếp.
  final bool markOverflow;

  @override
  Widget build(BuildContext context) {
    final filtered = items.where((m) => !m.isGif).toList(growable: false);
    if (filtered.isEmpty) {
      return InfoSectionEmpty(
        message: AppLocalizations.of(context)!.noMediaShared,
      );
    }
    final shown = filtered.take(maxItems).toList(growable: false);
    final hasOverflow = markOverflow && filtered.length > shown.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 1,
        ),
        itemCount: shown.length,
        itemBuilder: (context, i) {
          final m = shown[i];
          final thumb = _Thumbnail(
            item: m,
            onTap: onTap == null ? null : () => onTap!(m),
            showMoreOverlay: hasOverflow && i == shown.length - 1,
          );
          if (onAction == null || myUserId == null) return thumb;
          return MediaThumbWithActions(
            canRecall: m.senderId == myUserId,
            onAction: (a) => onAction!(m, a),
            child: thumb,
          );
        },
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    required this.item,
    this.onTap,
    this.showMoreOverlay = false,
  });

  final MediaItem item;
  final bool showMoreOverlay;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Backend không sinh thumbnail cho video → lấy frame đầu qua
            // VideoPoster. Tin image dùng MediaThumbImage.
            if (item.isVideo)
              VideoPoster(url: item.url)
            else
              MediaThumbImage(
                item: item,
                placeholder: Container(color: AppColors.paneAltBg),
                errorWidget: Container(
                  color: AppColors.paneAltBg,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.broken_image_outlined,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            if (showMoreOverlay)
              const ColoredBox(
                color: Colors.black45,
                child: Center(
                  child: Icon(Icons.more_horiz, color: Colors.white, size: 28),
                ),
              )
            else if (item.isVideo)
              const Positioned(
                right: 4,
                bottom: 4,
                child: Icon(
                  Icons.play_circle_filled,
                  color: Colors.white,
                  size: 22,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
