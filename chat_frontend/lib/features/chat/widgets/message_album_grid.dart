import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/safe_hover_region.dart';
import '../../../data/models/attachment.dart';
import '../album_layout.dart';
import '../message_album.dart';
import 'bubble_anchor.dart';
import 'message_bubble_image.dart';
import 'reaction_quick_action.dart';
import 'reaction_users_sheet.dart';
import 'reactions_badge.dart';

/// Một ô ảnh trong album. Mỗi ô vẫn là MỘT tin nhắn độc lập — thu hồi, chuyển
/// tiếp, thả cảm xúc hay chọn nhiều tin đều tác động lên đúng ảnh được chạm,
/// không lên cả cụm.
@immutable
class AlbumImageCell {
  const AlbumImageCell({
    required this.messageId,
    required this.attachment,
    this.cellKey,
    this.onTap,
    this.onLongPressAt,
    this.onReply,
    this.onForward,
    this.isSelected = false,
    this.isHighlighted = false,
    this.reactionEmojis = const [],
    this.reactionCount = 0,
    this.reactionUsers = const [],
    this.mySelectedEmoji,
    this.onReactionSelect,
  });

  final String messageId;
  final Attachment attachment;

  /// Key của tin nhắn tương ứng — khung chat cần một `GlobalKey` sống trên
  /// từng ảnh để `ensureVisible` nhảy được tới đúng ô (kết quả tìm kiếm, thanh
  /// ghim), chứ không chỉ tới cụm.
  final GlobalKey? cellKey;

  final VoidCallback? onTap;
  final void Function(BubbleAnchor anchor)? onLongPressAt;

  /// Trả lời / chuyển tiếp ĐÚNG ảnh này. Thanh hover của cụm dùng hai callback
  /// này cho ô con trỏ vừa đi qua — nếu không, hai nút đó luôn tác động lên ảnh
  /// cuối cụm (tin đại diện của khung ngoài).
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  final bool isSelected;
  final bool isHighlighted;
  final List<String> reactionEmojis;
  final int reactionCount;
  final List<ReactionUser> reactionUsers;

  /// Biểu cảm chính người dùng đang thả lên ảnh này; null = chưa thả gì.
  final String? mySelectedEmoji;

  /// Thả / gỡ cảm xúc cho ĐÚNG ảnh này. Null = không cho thả (đang chọn nhiều
  /// tin). Trên desktop, rê chuột vào ô sẽ lộ nút 👍 gắn với callback này —
  /// khung ngoài của cụm không có nút nào vì nó không biết ảnh nào đang được
  /// nhắm tới.
  final ValueChanged<String>? onReactionSelect;
}

/// Cụm ảnh kiểu Zalo cho nhiều ảnh gửi liền nhau (xem [canJoinAlbum]).
///
/// Các ảnh cùng dáng đứng chung một hàng (tối đa 3, cùng chiều cao, bề ngang
/// chia theo tỉ lệ từng ảnh); ảnh lệch dáng hoặc quá khổ chiếm trọn một hàng.
/// Mọi ô giữ ĐÚNG tỉ lệ gốc nên không ảnh nào bị cắt hay kéo giãn — quy tắc
/// xếp hàng nằm ở [computeAlbumLayout].
///
/// Quá [kAlbumMaxVisibleImages] ảnh thì ảnh cuối phủ "+N" — chạm vào mở trình
/// xem ảnh, nơi lướt được hết.
class MessageAlbumGrid extends StatelessWidget {
  const MessageAlbumGrid({
    super.key,
    required this.cells,
    this.maxWidth = kAlbumMaxWidth,
    this.onTileHovered,
    this.alignRowsToEnd = false,
  });

  /// Bề ngang tối đa của cả khối album, giúp ảnh hiển thị to rõ chuẩn Zalo.
  static const double kAlbumMaxWidth = 320;

  static const double _radius = 10;

  final List<AlbumImageCell> cells;
  final double maxWidth;

  /// Hàng hẹp hơn cả cụm (ảnh dọc quá khổ bị hạ chiều cao) phải nép về phía
  /// bong bóng đứng: tin của mình căn phải, nếu không mép ảnh hụt vào trong
  /// trong khi các hàng rộng vẫn sát lề.
  final bool alignRowsToEnd;

  /// Báo lên bong bóng cụm mỗi khi con trỏ vào một ảnh.
  ///
  /// Thanh hover của cụm (trả lời / chuyển tiếp / "…") nằm **ngoài** cụm, nên
  /// lúc người dùng với tay tới nút thì con trỏ đã rời ảnh. Không nhớ lại ảnh
  /// vừa trỏ thì mọi hành động mở từ thanh đó âm thầm rơi vào ảnh cuối cụm.
  final ValueChanged<AlbumImageCell>? onTileHovered;

  /// Chiều cao cả cụm — khung chat phải ước lượng trước khi ảnh kịp vẽ để
  /// tính cú nhảy cuộn.
  static double estimatedHeightFor(
    List<Attachment> attachments, {
    double width = kAlbumMaxWidth,
  }) {
    return computeAlbumLayout(
      aspectRatios: [
        for (final attachment in attachments.take(kAlbumMaxVisibleImages))
          attachment.aspectRatio,
      ],
      width: width,
    ).height;
  }

  @override
  Widget build(BuildContext context) {
    // Trên điện thoại, bong bóng hẹp hơn [kAlbumMaxWidth] sau khi trừ avatar và
    // lề. Cụm phải co theo chỗ THẬT SỰ còn lại, nếu không ảnh vẫn dựng theo bề
    // ngang tối đa và phần thừa bị ClipRRect cắt cụt.
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final width = available.isFinite && available < maxWidth
            ? available
            : maxWidth;
        return _buildRows(width);
      },
    );
  }

  Widget _buildRows(double width) {
    final visible = cells.take(kAlbumMaxVisibleImages).toList();
    final hiddenCount = cells.length - visible.length;
    final layout = computeAlbumLayout(
      aspectRatios: [for (final cell in visible) cell.attachment.aspectRatio],
      width: width,
    );

    // Con trỏ chạy dọc danh sách ô để ghép từng ảnh với khung của nó.
    var index = 0;
    final rows = <Widget>[];
    for (final row in layout.rows) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: kAlbumTileGap));
      final tiles = <Widget>[];
      for (final box in row.tiles) {
        if (tiles.isNotEmpty) tiles.add(const SizedBox(width: kAlbumTileGap));
        tiles.add(
          _buildTile(
            visible[index],
            box: box,
            // Số ảnh còn lại chỉ hiện trên ảnh CUỐI của cụm.
            hiddenCount: index == visible.length - 1 ? hiddenCount : 0,
          ),
        );
        index++;
      }
      rows.add(Row(mainAxisSize: MainAxisSize.min, children: tiles));
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(_radius),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: alignRowsToEnd
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }

  Widget _buildTile(
    AlbumImageCell cell, {
    required AlbumTileBox box,
    required int hiddenCount,
  }) {
    return KeyedSubtree(
      key: cell.cellKey,
      child: _AlbumTile(
        key: ValueKey('album_tile_${cell.messageId}'),
        cell: cell,
        onHovered: onTileHovered,
        width: box.width,
        height: box.height,
        hiddenCount: hiddenCount,
      ),
    );
  }
}

class _AlbumTile extends StatefulWidget {
  const _AlbumTile({
    super.key,
    required this.cell,
    required this.width,
    required this.height,
    required this.hiddenCount,
    this.onHovered,
  });

  final AlbumImageCell cell;
  final ValueChanged<AlbumImageCell>? onHovered;
  final double width;
  final double height;
  final int hiddenCount;

  @override
  State<_AlbumTile> createState() => _AlbumTileState();
}

class _AlbumTileState extends State<_AlbumTile> {
  /// Bọc riêng từng ô để menu tương tác chụp được ĐÚNG ảnh được chạm — lớp phủ
  /// kiểu Zalo mobile vẽ lại ảnh đó nổi trên nền mờ.
  final GlobalKey _boundaryKey = GlobalKey();

  /// Picker đang mở thì nút 👍 phải ở lại dù con trỏ đã rời ô — nếu không,
  /// vừa rê sang chọn emoji là nút biến mất kéo theo cả picker.
  bool _onTile = false;
  bool _pickerOpen = false;

  bool get _canReact => widget.cell.onReactionSelect != null;

  /// [pointer] null khi menu không mở từ một thao tác trỏ vào ô — vd bấm "…"
  /// trên thanh hover của cụm; khi đó menu neo theo chính ô ảnh này.
  void _openMenu(Offset? pointer) {
    final onLongPressAt = widget.cell.onLongPressAt;
    if (onLongPressAt == null) return;
    final anchor = captureBubbleAnchor(context, _boundaryKey, pointer: pointer);
    if (anchor != null) onLongPressAt(anchor);
  }

  void _handleHoverChanged(bool hovered) {
    setState(() => _onTile = hovered);
    // Chỉ báo lúc VÀO ô: thanh hover của cụm nằm ngoài lưới nên khi con trỏ rời
    // ô để với tới nút "…", cụm vẫn phải nhớ ô này.
    if (hovered) widget.onHovered?.call(widget.cell);
  }

  @override
  Widget build(BuildContext context) {
    final cell = widget.cell;
    final showQuickLike = _canReact && (_onTile || _pickerOpen);

    final tile = RepaintBoundary(
      key: _boundaryKey,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MessageBubbleImage(
              attachment: cell.attachment,
              heroTag: 'img_${cell.attachment.url}',
              tileSize: widget.width,
              onTap: cell.onTap,
            ),
            if (widget.hiddenCount > 0)
              // Ô cuối gánh phần dư: nền tối + "+N" là cách duy nhất nói được
              // "còn nữa" mà không phá nhịp lưới.
              IgnorePointer(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.45),
                  alignment: Alignment.center,
                  child: Text(
                    '+${widget.hiddenCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (cell.isHighlighted)
              // Dải vàng mờ đủ để mắt bắt được ô vừa nhảy tới mà vẫn nhìn
              // xuyên qua thấy ảnh.
              IgnorePointer(
                child: Container(
                  color: AppColors.jumpHighlightBand.withValues(alpha: 0.55),
                ),
              ),
            if (cell.isSelected)
              IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.brandBlue.withValues(alpha: 0.25),
                    border: Border.all(color: AppColors.brandBlue, width: 2),
                  ),
                  alignment: Alignment.topRight,
                  padding: const EdgeInsets.all(4),
                  child: const Icon(
                    Icons.check_circle,
                    size: 18,
                    color: AppColors.brandBlue,
                  ),
                ),
              ),
            if (cell.reactionEmojis.isNotEmpty || showQuickLike)
              Positioned(
                right: 4,
                bottom: 4,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (cell.reactionEmojis.isNotEmpty)
                      ReactionsBadge(
                        emojis: cell.reactionEmojis,
                        totalCount: cell.reactionCount,
                        users: cell.reactionUsers,
                        onTap: () =>
                            showReactionUsers(context, cell.reactionUsers),
                      ),
                    if (showQuickLike) ...[
                      if (cell.reactionEmojis.isNotEmpty)
                        const SizedBox(width: 4),
                      ReactionQuickAction(
                        mySelectedEmoji: cell.mySelectedEmoji,
                        onSelect: cell.onReactionSelect!,
                        onPickerOpenChanged: (open) =>
                            setState(() => _pickerOpen = open),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    Widget result = tile;
    if (cell.onLongPressAt != null) {
      result = GestureDetector(
        // Ảnh bên trong đã bắt tap; ở đây chỉ thêm hai cửa mở menu tương tác.
        onLongPressStart: (details) => _openMenu(details.globalPosition),
        onSecondaryTapDown: (details) => _openMenu(details.globalPosition),
        child: result,
      );
    }

    // Theo dõi hover cả khi ô không thả cảm xúc được: cụm vẫn cần biết con trỏ
    // đang ở ảnh nào để thanh hover nhắm đúng ảnh đó.
    return SafeHoverRegion(onHoverChanged: _handleHoverChanged, child: result);
  }
}
