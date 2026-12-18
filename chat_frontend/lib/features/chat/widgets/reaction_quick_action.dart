import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/widgets/safe_hover_region.dart';
import 'overlay_anchor.dart';
import 'reaction_burst.dart';
import 'reaction_picker.dart';
import 'reactions_badge.dart';

/// Nút thả cảm xúc nhanh kèm picker 6 emoji — dùng cho những chỗ KHÔNG có
/// thanh hover của bong bóng tin: ô ảnh trong cụm album và trình xem ảnh
/// fullscreen.
///
/// Hai đường mở picker, để cả chuột lẫn cảm ứng đều với tới: rê chuột vào nút
/// (desktop) hoặc nhấn giữ nút (mobile). Chạm một nhát là thả nhanh — đang thả
/// emoji nào thì chạm lại chính nó nghĩa là gỡ.
///
/// Picker neo bằng [CompositedTransformFollower] nên tự bám theo nút khi danh
/// sách cuộn, không phải đo lại toạ độ từng nhịp.
class ReactionQuickAction extends StatefulWidget {
  const ReactionQuickAction({
    super.key,
    required this.onSelect,
    this.mySelectedEmoji,
    this.onPickerOpenChanged,
  });

  final ValueChanged<String> onSelect;

  /// Emoji chính người dùng đang thả; null = chưa thả gì.
  final String? mySelectedEmoji;

  /// Báo picker vừa mở / đóng. Ô ảnh chỉ hiện nút khi con trỏ ở trên ô, nên nó
  /// cần biết để giữ nút lại trong lúc người dùng đang chọn emoji.
  final ValueChanged<bool>? onPickerOpenChanged;

  @override
  State<ReactionQuickAction> createState() => _ReactionQuickActionState();
}

class _ReactionQuickActionState extends State<ReactionQuickAction> {
  final LayerLink _link = LayerLink();
  final GlobalKey _buttonKey = GlobalKey();
  final OverlayPortalController _picker = OverlayPortalController();

  bool _onButton = false;
  bool _onPicker = false;

  /// Độ lệch ngang của picker so với mép trái nút, đã chặn để picker nằm gọn
  /// trong màn hình dù nút ở sát mép hay giữa màn hẹp.
  double _pickerDx = 0;

  Timer? _hideTimer;

  /// Bề ngang picker 6 emoji (6 × 36 + padding) — chỉ để tính chỗ căn giữa và
  /// đoán trước xem có tràn mép màn hình không.
  static const double _pickerWidthEstimate = 232;

  /// Khe dọc giữa picker và nút — chỉ đủ để hai khối không dính liền.
  static const double _gap = 2;
  static const double _screenEdgePad = 8;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _setHover(VoidCallback change) {
    if (!mounted) return;
    setState(change);
    if (_onButton || _onPicker) {
      _hideTimer?.cancel();
      _show();
    } else {
      _scheduleHide();
    }
  }

  void _show() {
    if (_picker.isShowing) return;
    // Chốt độ lệch ngang MỘT lần lúc mở: cuộn chỉ đổi toạ độ dọc nên phần
    // ngang không cần tính lại.
    final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final buttonLeft = box.localToGlobal(Offset.zero).dx;
      _pickerDx = _pickerLeftFor(buttonLeft, box.size.width) - buttonLeft;
    }
    _picker.show();
    widget.onPickerOpenChanged?.call(true);
  }

  /// Mép trái picker (toạ độ màn hình): căn giữa theo nút, chỉ trượt vào
  /// trong khi căn giữa làm picker tràn mép màn hình (nút sát mép, hoặc màn
  /// hẹp hơn cả picker).
  double _pickerLeftFor(double buttonLeft, double buttonWidth) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxLeft = screenWidth - _screenEdgePad - _pickerWidthEstimate;
    final centered = buttonLeft + buttonWidth / 2 - _pickerWidthEstimate / 2;
    return centered.clamp(
      _screenEdgePad,
      maxLeft.clamp(_screenEdgePad, double.infinity),
    );
  }

  /// Trễ một nhịp để con trỏ đi từ nút sang picker mà picker không tắt giữa
  /// đường — hai widget rời nhau nên có một khe hở không ai hover.
  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || _onButton || _onPicker) return;
      _hideNow();
    });
  }

  void _hideNow() {
    _hideTimer?.cancel();
    if (!_picker.isShowing) return;
    _picker.hide();
    widget.onPickerOpenChanged?.call(false);
  }

  void _select(String emoji) {
    // Đo nút trước khi đóng picker: pháo hoa bắn từ chính nút thả nhanh.
    celebrateReactionIfAdded(
      context,
      pickedEmoji: emoji,
      currentEmoji: widget.mySelectedEmoji,
      origin: finiteGlobalRectOf(_buttonKey.currentContext?.findRenderObject()),
    );
    _onButton = false;
    _onPicker = false;
    _hideNow();
    widget.onSelect(emoji);
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _picker,
      overlayChildBuilder: (_) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _link,
          targetAnchor: Alignment.topLeft,
          followerAnchor: Alignment.bottomLeft,
          offset: Offset(_pickerDx, -_gap),
          child: SafeHoverRegion(
            onHoverChanged: (hovered) => _setHover(() => _onPicker = hovered),
            child: ReactionPicker(
              selectedEmoji: widget.mySelectedEmoji,
              onSelect: _select,
            ),
          ),
        ),
      ),
      child: CompositedTransformTarget(
        link: _link,
        child: SafeHoverRegion(
          onHoverChanged: (hovered) => _setHover(() => _onButton = hovered),
          child: GestureDetector(
            // Cảm ứng không có hover: nhấn giữ là đường duy nhất tới picker.
            onLongPress: _show,
            child: KeyedSubtree(
              key: _buttonKey,
              child: ReactionQuickLikeButton(
                selectedEmoji: widget.mySelectedEmoji,
                onTap: () =>
                    _select(widget.mySelectedEmoji ?? kQuickReactionEmoji),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
