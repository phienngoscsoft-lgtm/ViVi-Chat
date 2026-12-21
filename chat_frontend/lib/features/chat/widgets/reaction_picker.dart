import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/safe_hover_region.dart';
import 'emoji_image.dart';

/// Bộ 6 emoji reaction theo thứ tự thanh chọn của Viber: tim đứng đầu, rồi
/// cười, ngạc nhiên, buồn, giận, thích. Tách thành const để mọi nơi (picker /
/// badge / context menu) cùng tham chiếu.
/// Bộ cảm xúc nhanh theo thứ tự của Viber. Cảm xúc cũ (😆 😠) đã thả trước
/// đây vẫn hiển thị bình thường — chỉ bảng chọn đổi.
const List<String> kReactionEmojis = ['❤️', '😂', '😮', '😢', '😡', '👍'];

/// Bấm một lần vào nút ♡ cạnh tin là thả tim ngay (như Viber).
const String kQuickReactionEmoji = '❤️';

/// Cỡ emoji trong picker — nhỉnh hơn badge (20) vì đây là chỗ để chọn.
const double _emojiSize = 24;

/// Cạnh vùng chạm của một emoji ở chế độ pill gọn (hover chuột).
const double _buttonSize = 36;

/// Chế độ trải rộng: 6 ô chia đều bề ngang, nên khoảng cách giữa hai emoji
/// chính là phần ô còn thừa quanh emoji. Nền tròn (khi đang chọn) chỉ ôm vừa
/// emoji, còn emoji lấy phần lớn bề ngang ô để dải không bị thưa.
const double _maxWideButtonSize = 44;
const double _maxWideEmojiSize = 40;
const double _wideEmojiRatio = 0.76;

/// Lề trong của pill ở hai chế độ.
const EdgeInsets _padding = EdgeInsets.symmetric(horizontal: 6, vertical: 4);
const EdgeInsets _widePadding = EdgeInsets.symmetric(
  horizontal: 4,
  vertical: 3,
);

/// Chiều cao pill khi trải rộng — hằng số để lớp phủ định vị khối bên dưới
/// mà không cần đo widget. Nút chỉ co lại ở màn quá hẹp, lúc đó pill thấp hơn
/// con số này một chút; khối bên dưới vẫn không đè lên nhau.
const double kWideReactionPickerHeight =
    _maxWideButtonSize + 3 * 2; // _widePadding.vertical

/// Nhịp trễ giữa hai emoji liền nhau khi picker vừa mở — thứ tạo cảm giác
/// "nổi dần từ trái qua phải" kiểu Zalo.
const Duration _itemStagger = Duration(milliseconds: 35);

/// Thời gian một emoji đi trọn quãng từ chìm tới nổi hẳn.
const Duration _itemDuration = Duration(milliseconds: 170);

/// Tổng thời gian màn chào của cả dải: emoji cuối bắt đầu trễ nhất rồi vẫn
/// phải chạy đủ [_itemDuration].
const Duration _entranceDuration = Duration(milliseconds: 35 * (6 - 1) + 170);

/// Emoji nhô lên bao nhiêu pixel khi xuất hiện.
const double _riseDistance = 10;

/// Pill ngang chứa 6 emoji. Tap → callback. Dùng cho overlay khi long-press /
/// right-click một tin nhắn.
///
/// Lúc mở, 6 emoji **không** hiện cùng lúc: mỗi cái nổi lên trễ hơn cái bên
/// trái một nhịp [_itemStagger]. Chuyển động nằm trong `Transform`/`Opacity`
/// nên khung pill giữ nguyên kích thước từ frame đầu — vị trí picker không
/// nhảy, và chạm vào emoji vẫn ăn ngay cả khi nó đang nổi dở.
class ReactionPicker extends StatefulWidget {
  const ReactionPicker({
    super.key,
    required this.onSelect,
    this.selectedEmoji,
    this.wide = false,
  });

  final ValueChanged<String> onSelect;

  /// Emoji đang được chính người dùng phản ứng — highlight cho rõ.
  final String? selectedEmoji;

  /// Trải pill ra hết bề ngang chỗ đặt và phóng to emoji — dùng cho lớp phủ
  /// mobile, nơi người dùng chạm bằng ngón tay. Mặc định là pill gọn bám nội
  /// dung cho các chỗ hover bằng chuột trên desktop.
  final bool wide;

  @override
  State<ReactionPicker> createState() => _ReactionPickerState();
}

class _ReactionPickerState extends State<ReactionPicker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: _entranceDuration,
  )..forward();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Người dùng tắt hiệu ứng chuyển động ở cấp hệ điều hành → hiện thẳng.
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _entrance.value = 1;
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  /// Quãng chạy của emoji thứ [index] trong tổng màn chào, quy về 0…1.
  Animation<double> _appearanceOf(int index) {
    final total = _entranceDuration.inMilliseconds;
    final begin = (_itemStagger.inMilliseconds * index) / total;
    final end = begin + _itemDuration.inMilliseconds / total;
    return CurvedAnimation(
      parent: _entrance,
      curve: Interval(begin, end.clamp(0.0, 1.0)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = widget.wide;

    // Trải rộng: mỗi emoji nhận một ô bằng nhau (Expanded) nên dải luôn kín bề
    // ngang mà không thể tràn; ô hẹp thì emoji tự nhỏ theo.
    Widget button(int index, String emoji, double itemWidth) => _RisingEmoji(
      appearance: _appearanceOf(index),
      child: _ReactionButton(
        emoji: emoji,
        emojiSize: wide
            ? math.min(_maxWideEmojiSize, itemWidth * _wideEmojiRatio)
            : _emojiSize,
        buttonSize: wide
            ? math.min(_maxWideButtonSize, itemWidth)
            : _buttonSize,
        isSelected: emoji == widget.selectedEmoji,
        onTap: () => widget.onSelect(emoji),
      ),
    );

    Widget row(double itemWidth) => Row(
      mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (final (index, emoji) in kReactionEmojis.indexed)
          if (wide)
            Expanded(child: Center(child: button(index, emoji, itemWidth)))
          else
            button(index, emoji, itemWidth),
      ],
    );

    return Material(
      elevation: 6,
      shape: const StadiumBorder(),
      color: AppColors.paneBg,
      child: Padding(
        padding: wide ? _widePadding : _padding,
        child: wide
            ? LayoutBuilder(
                builder: (context, constraints) =>
                    row(constraints.maxWidth / kReactionEmojis.length),
              )
            : row(_buttonSize),
      ),
    );
  }
}

/// Nhấc một emoji từ dưới lên kèm mờ dần và nảy nhẹ ở cuối.
class _RisingEmoji extends StatelessWidget {
  const _RisingEmoji({required this.appearance, required this.child});

  final Animation<double> appearance;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appearance,
      child: child,
      builder: (context, child) {
        final t = appearance.value;
        // easeOutBack vọt quá 1 một chút ở cuối → cái nảy nhẹ. Chỉ dùng cho
        // scale: `Opacity` đòi giá trị trong 0…1 nên độ mờ đi theo `t` thô.
        final scale = 0.6 + 0.4 * Curves.easeOutBack.transform(t);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * _riseDistance),
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
    );
  }
}

class _ReactionButton extends StatefulWidget {
  const _ReactionButton({
    required this.emoji,
    required this.emojiSize,
    required this.buttonSize,
    required this.isSelected,
    required this.onTap,
  });

  final String emoji;
  final double emojiSize;
  final double buttonSize;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  State<_ReactionButton> createState() => _ReactionButtonState();
}

class _ReactionButtonState extends State<_ReactionButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final scale = _hovering ? 1.25 : 1.0;
    return SafeHoverRegion(
      onHoverChanged: (hovered) => setState(() => _hovering = hovered),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          width: widget.buttonSize,
          height: widget.buttonSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.isSelected
                ? AppColors.brandBlueSoft
                : Colors.transparent,
            shape: BoxShape.circle,
          ),
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 120),
            // Dùng chung bộ ảnh Fluent 3D với badge và nút thả nhanh: để
            // `Text` ở đây thì picker vẽ bằng font emoji của hệ điều hành, và
            // emoji vừa chọn đổi hình ngay khi rơi xuống badge.
            child: EmojiImage(emoji: widget.emoji, size: widget.emojiSize),
          ),
        ),
      ),
    );
  }
}
