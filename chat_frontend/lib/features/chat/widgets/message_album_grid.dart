import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/safe_hover_region.dart';
import '../../../data/models/attachment.dart';
import '../album_layout.dart';
import '../message_album.dart';
import '../outbox/unsent_message_actions.dart';
import 'bubble_anchor.dart';
import 'message_bubble_image.dart';
import 'message_mark_icons.dart';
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
    this.isUploading = false,
    this.onTap,
    this.onLongPressAt,
    this.onReply,
    this.onForward,
    this.isSelected = false,
    this.isHighlighted = false,
    this.isPinned = false,
    this.isBookmarked = false,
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

  /// Ảnh chưa lên tới server nên chưa có URL: ô vẽ bản xem trước giữ trên máy
  /// kèm vòng tiến trình, tra theo [messageId] (chính là mã tin tạm).
  final bool isUploading;

  final VoidCallback? onTap;
  final void Function(BubbleAnchor anchor)? onLongPressAt;

  /// Trả lời / chuyển tiếp ĐÚNG ảnh này. Thanh hover của cụm dùng hai callback
  /// này cho ô con trỏ vừa đi qua — nếu không, hai nút đó luôn tác động lên ảnh
  /// cuối cụm (tin đại diện của khung ngoài).
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  final bool isSelected;
  final bool isHighlighted;

  /// Dấu ghim / đánh dấu của ĐÚNG ảnh này, vẽ ở góc ô — cụm gồm nhiều tin nên
  /// dòng giờ chung phía dưới không nói được dấu đó thuộc ảnh nào.
  final bool isPinned;
  final bool isBookmarked;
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
/// Ảnh xếp theo dáng: giữ tỉ lệ gốc và chung hàng khi còn đủ chỗ, nhiều ảnh dọc
/// liền nhau thì thành lưới ô vuông — quy tắc nằm ở [computeAlbumLayout].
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

  /// Bề ngang tối đa của cả khối album, bằng Zalo PC: ảnh chụp màn hình máy
  /// tính chiếm trọn hàng vẫn đọc được chữ.
  static const double kAlbumMaxWidth = 446;

  static const double _radius = 10;

  final List<AlbumImageCell> cells;
  final double maxWidth;

  /// Hàng hẹp hơn cả cụm (hàng cuối thiếu ảnh, ảnh dọc đứng một mình) phải nép
  /// về phía bong bóng đứng: tin của mình căn phải, nếu không mép ảnh hụt vào
  /// trong trong khi các hàng đủ vẫn sát lề.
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
      for (final tileSize in row) {
        if (tiles.isNotEmpty) tiles.add(const SizedBox(width: kAlbumTileGap));
        tiles.add(
          _buildTile(
            visible[index],
            size: tileSize,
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
    required Size size,
    required int hiddenCount,
  }) {
    return KeyedSubtree(
      key: cell.cellKey,
      child: _AlbumTile(
        key: ValueKey('album_tile_${cell.messageId}'),
        cell: cell,
        onHovered: onTileHovered,
        size: size,
        hiddenCount: hiddenCount,
      ),
    );
  }
}

class _AlbumTile extends StatefulWidget {
  const _AlbumTile({
    super.key,
    required this.cell,
    required this.size,
    required this.hiddenCount,
    this.onHovered,
  });

  final AlbumImageCell cell;
  final ValueChanged<AlbumImageCell>? onHovered;
  final Size size;
  final int hiddenCount;

  @override
  State<_AlbumTile> createState() => _AlbumTileState();
}

class _AlbumTileState extends State<_AlbumTile> {
  /// Xám trung tính chứ không phải đen: phủ đen lên ảnh chụp màn hình tối thì
  /// không thấy khác gì.
  static const Color _hoverTint = Color(0x40808080);
  static const Duration _hoverTintDuration = Duration(milliseconds: 120);
  static const double _uploadingOpacity = 0.6;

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

  /// Chỉ làm mờ đúng ô đang gửi: các ảnh gửi xong trong cùng cụm vẫn rõ, nhìn
  /// là biết đã đi được tới đâu.
  Widget _buildImage(AlbumImageCell cell) => cell.isUploading
      ? Opacity(
          opacity: _uploadingOpacity,
          child: PendingAttachmentPreview(
            clientMessageId: cell.messageId,
            attachment: cell.attachment,
            isSending: true,
            tileSize: widget.size,
          ),
        )
      : MessageBubbleImage(
          attachment: cell.attachment,
          heroTag: 'img_${cell.attachment.url}',
          tileSize: widget.size,
          onTap: cell.onTap,
        );

  @override
  Widget build(BuildContext context) {
    final cell = widget.cell;
    final showQuickLike = _canReact && (_onTile || _pickerOpen);

    final tile = RepaintBoundary(
      key: _boundaryKey,
      child: SizedBox.fromSize(
        size: widget.size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildImage(cell),
            // Cho biết con trỏ đang nhắm vào ảnh nào trong cụm.
            IgnorePointer(
              child: AnimatedOpacity(
                key: const ValueKey('album_tile_hover_tint'),
                opacity: _onTile ? 1 : 0,
                duration: _hoverTintDuration,
                child: const ColoredBox(color: _hoverTint),
              ),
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
            if (cell.isPinned || cell.isBookmarked)
              Positioned(
                left: 4,
                top: 4,
                child: IgnorePointer(
                  child: DecoratedBox(
                    // Nền sáng để dấu vẫn rõ trên ảnh tối hoặc nhiều chi tiết.
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: MessageMarkIcons(
                        isPinned: cell.isPinned,
                        isBookmarked: cell.isBookmarked,
                      ),
                    ),
                  ),
                ),
              ),
            if (cell.reactionEmojis.isNotEmpty || showQuickLike)
              Positioned(
                left: 4,
                right: 4,
                bottom: 4,
                // Ô nhỏ (điện thoại) không đủ chỗ cho nhiều loại cảm xúc cạnh
                // nhau: thu nhỏ cả cụm thay vì để tràn ra ngoài ảnh.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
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
