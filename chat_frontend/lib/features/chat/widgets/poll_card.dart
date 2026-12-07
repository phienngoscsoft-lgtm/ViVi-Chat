import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/poll.dart';
import 'share_arrow_icon.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 026 — thẻ bình chọn hiển thị **giữa khung chat**, không phải bong
/// bóng tin nhắn lệch trái/phải: không ảnh đại diện người gửi, không giờ gửi,
/// không đuôi bong bóng.
///
/// Thẻ **chỉ để xem**. Chạm vào thẻ mở hộp thoại bỏ phiếu; chuột phải / nhấn
/// giữ mở menu hành động. Không có đường nào bỏ phiếu thẳng từ đây, nên không
/// thể chạm nhầm mà đổi phiếu.
///
/// Với [isShared] (tin bình chọn được chuyển tiếp sang hội thoại khác), thẻ chỉ
/// còn là **tham chiếu tới bình chọn gốc**: không bỏ phiếu, không mở danh sách
/// người bình chọn (server đã ẩn), chỉ còn lối "Xem bình chọn" dẫn về hội thoại
/// chứa bình chọn.
class PollCard extends StatelessWidget {
  const PollCard({
    super.key,
    required this.poll,
    required this.myUserId,
    required this.onOpenVote,
    required this.onOpenDetail,
    this.onContextMenu,
    this.isHighlighted = false,
    this.isShared = false,
    this.onOpenSource,
  });

  final Poll poll;
  final String myUserId;

  /// Thẻ là bản chia sẻ của một bình chọn thuộc hội thoại khác.
  final bool isShared;

  /// Mở hội thoại chứa bình chọn gốc — chỉ dùng khi [isShared].
  final VoidCallback? onOpenSource;

  /// Bật ~2s sau khi nhảy tới thẻ này từ banner ghim hoặc kết quả tìm kiếm —
  /// dùng cùng cặp màu vàng/cam với bong bóng tin nhắn để người dùng nhận ra
  /// đây là cùng một hiệu ứng.
  final bool isHighlighted;

  /// Mở hộp thoại bỏ phiếu (ảnh 2).
  final VoidCallback onOpenVote;

  /// Mở màn chi tiết bình chọn (ảnh 4).
  final VoidCallback onOpenDetail;

  /// Chuột phải / nhấn giữ — nhận vị trí con trỏ để đặt menu.
  final void Function(Offset globalPosition)? onContextMenu;

  static const double maxCardWidth = 290;

  // Hằng số bố cục — dùng CHUNG cho build() và [estimatePollCardHeight]. Sửa
  // một chỗ là cả hai đổi theo, nên chiều cao ước lượng không thể trôi khỏi
  // chiều cao thật.
  static const double _outerVerticalPadding = 6;
  static const double _cardPaddingTop = 10;
  static const double _cardPaddingBottom = 8;
  static const double _questionFontSize = 16;
  static const double _questionLineHeightFactor = 1.25;
  static const double _gapAfterQuestion = 2;
  static const double _kindLabelHeight = 17;
  static const double _gapAfterKindLabel = 8;
  static const double _votersLinkHeight = 22;
  static const double _gapAfterVotersLink = 8;
  static const double _gapBeforeButton = 2;
  static const double _buttonHeight = 31;
  static const double _sharedLabelHeight = 16;
  static const double _gapAfterSharedLabel = 4;

  static String get sharedLabel => currentL10n().pollSharedLabel;
  static String get openSourceLabel => currentL10n().pollViewVotes;

  bool get _votedByMe => poll.votedByMe(myUserId);

  String get _actionLabel {
    if (isShared) return openSourceLabel;
    if (poll.closed) return currentL10n().pollEnded;
    return _votedByMe ? currentL10n().pollChangeVote : currentL10n().poll;
  }

  String get _votersLabel {
    if (poll.totalVoters == 0) return currentL10n().pollNoVotersYet;
    return currentL10n().pollVotersCount(poll.totalVoters);
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: _outerVerticalPadding,
          horizontal: 12,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxCardWidth),
          child: MouseRegion(
            cursor: isShared ? MouseCursor.defer : SystemMouseCursors.click,
            child: GestureDetector(
              // Thẻ chia sẻ không mở hộp thoại bỏ phiếu — bỏ phiếu phải vào hội
              // thoại gốc, nên chạm vào thẻ ở đây không có tác dụng gì.
              onTap: isShared ? null : onOpenVote,
              onSecondaryTapDown: onContextMenu == null
                  ? null
                  : (details) => onContextMenu!(details.globalPosition),
              onLongPressStart: onContextMenu == null
                  ? null
                  : (details) => onContextMenu!(details.globalPosition),
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  12,
                  _cardPaddingTop,
                  12,
                  _cardPaddingBottom,
                ),
                decoration: BoxDecoration(
                  color: isHighlighted ? const Color(0xFFFFF3C4) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: isHighlighted
                      ? Border.all(color: const Color(0xFFE0A800), width: 2)
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isShared) ...[
                      const _SharedLabel(),
                      const SizedBox(height: _gapAfterSharedLabel),
                    ],
                    Text(
                      poll.question,
                      style: const TextStyle(
                        fontSize: _questionFontSize,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        height: _questionLineHeightFactor,
                      ),
                    ),
                    const SizedBox(height: _gapAfterQuestion),
                    // Tầng thẻ: chữ trơn, không biểu tượng (khác hộp thoại).
                    Text(
                      poll.allowMultiple
                          ? AppLocalizations.of(context)!.pollAllowMultiple
                          : AppLocalizations.of(context)!.pollAllowSingle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: _gapAfterKindLabel),
                    // Thẻ chia sẻ không có danh sách người bình chọn để mở (server
                    // ẩn để không lộ thành viên hội thoại gốc) → chữ trơn.
                    if (isShared)
                      Text(
                        _votersLabel,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      )
                    else
                      _VotersLink(label: _votersLabel, onTap: onOpenDetail),
                    const SizedBox(height: _gapAfterVotersLink),
                    for (final option in poll.options)
                      PollOptionRow(
                        option: option,
                        selected: option.voterIds.contains(myUserId),
                      ),
                    const SizedBox(height: _gapBeforeButton),
                    if (isShared)
                      _PrimaryButton(
                        label: _actionLabel,
                        onPressed: onOpenSource,
                      )
                    else
                      _PrimaryButton(
                        label: _actionLabel,
                        onPressed: poll.closed ? null : onOpenVote,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nhãn nhỏ trên đầu thẻ chia sẻ — cùng ngôn ngữ hình ảnh với nhãn "Đã chuyển
/// tiếp" của bong bóng tin nhắn thường.
class _SharedLabel extends StatelessWidget {
  const _SharedLabel();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: PollCard._sharedLabelHeight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ShareArrowIcon(size: 13, color: AppColors.textSecondary),
          const SizedBox(width: 4),
          // Thẻ hẹp (màn nhỏ, cỡ chữ hệ thống lớn) không được làm tràn hàng.
          Flexible(
            child: Text(
              PollCard.sharedLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Liên kết "N người đã bình chọn ▸" — lối vào màn chi tiết.
class _VotersLink extends StatelessWidget {
  const _VotersLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Flexible + ellipsis: nhãn dài ("12 người đã bình chọn · 34
              // lượt chọn") hoặc màn hẹp không được làm tràn hàng.
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.brandBlue,
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_right,
                size: 17,
                color: AppColors.brandBlue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Một hàng phương án: khối bo góc (nền xám, hoặc xanh nhạt khi đã chọn) với
/// số phiếu đặt **ngoài** khối, canh phải.
///
/// Dùng chung cho thẻ và hộp thoại — hộp thoại truyền thêm [leading] (ô chọn)
/// và [trailingInside] (ảnh đại diện người bỏ phiếu).
class PollOptionRow extends StatelessWidget {
  const PollOptionRow({
    super.key,
    required this.option,
    required this.selected,
    this.leading,
    this.trailingInside,
    this.onTap,
  });

  final PollOption option;
  final bool selected;

  /// Ô chọn đặt ngoài khối, bên trái (chỉ hộp thoại có).
  final Widget? leading;

  /// Ảnh đại diện người bỏ phiếu, đặt trong khối sát mép phải (chỉ hộp thoại).
  final Widget? trailingInside;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final block = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFCCE0FF) : const Color(0xFFEBECF0),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              option.text,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          if (trailingInside != null) ...[
            const SizedBox(width: 8),
            trailingInside!,
          ],
          // Thẻ không có ô chọn bên trái nên dấu tích nằm trong khối, bên phải.
          if (leading == null && selected) ...[
            const SizedBox(width: 8),
            const Icon(
              Icons.check_circle,
              size: 17,
              color: AppColors.brandBlue,
            ),
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: onTap == null
                ? block
                : InkWell(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    borderRadius: BorderRadius.circular(10),
                    onTap: onTap,
                    child: block,
                  ),
          ),
          SizedBox(
            width: 26,
            child: Text(
              '${option.voteCount}',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nút hành động chính ở đáy thẻ — viền xanh, chữ xanh, chiếm hết bề ngang.
class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: PollCard._buttonHeight,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.brandBlue,
          side: const BorderSide(color: AppColors.brandBlue),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Chiều cao ước lượng của [PollCard], dùng cho việc cuộn tới tin nhắn.
///
/// Danh sách tin nhắn ước lượng chiều cao từng phần tử để nhảy tới một tin chưa
/// được dựng (banner ghim, kết quả tìm kiếm). Thẻ bình chọn cao hơn bong bóng
/// thường vài trăm pixel và cao theo số phương án, nên thiếu hàm này thì mọi cú
/// nhảy đi qua một bình chọn đều lệch.
///
/// Đặt cạnh [PollCard] và dùng chung hằng số bố cục với `build()` — sửa thẻ là
/// thấy ngay phải sửa cả đây.
double estimatePollCardHeight(
  Poll poll, {
  int optionRowHeight = 39,
  bool isShared = false,
}) {
  // Câu hỏi dài xuống dòng — ~34 ký tự mỗi dòng ở bề rộng thẻ tối đa.
  const charsPerLine = 34;
  final questionLines = (poll.question.length / charsPerLine).ceil().clamp(
    1,
    6,
  );

  final sharedLabelHeight = isShared
      ? PollCard._sharedLabelHeight + PollCard._gapAfterSharedLabel
      : 0.0;

  return sharedLabelHeight +
      PollCard._outerVerticalPadding * 2 +
      PollCard._cardPaddingTop +
      PollCard._cardPaddingBottom +
      questionLines *
          PollCard._questionFontSize *
          PollCard._questionLineHeightFactor +
      PollCard._gapAfterQuestion +
      PollCard._kindLabelHeight +
      PollCard._gapAfterKindLabel +
      PollCard._votersLinkHeight +
      PollCard._gapAfterVotersLink +
      poll.options.length * optionRowHeight +
      PollCard._gapBeforeButton +
      PollCard._buttonHeight;
}
