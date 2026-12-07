import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:chat_frontend/l10n/app_localizations.dart';
import 'emoji_image.dart';
import '../../../core/l10n/current_l10n.dart';

/// Nút 👍 gửi nhanh — chiếm vị trí nút Send khi composer chưa có text.
/// Tap → [onTap] (parent gọi `_send('👍')` để gửi 1 tin nhắn emoji). Widget
/// tự throttle 1 tap/[throttle] và chạy hiệu ứng pop scale + haptic light
/// (mobile). [onTap] = null → UI dim.
class QuickLikeButton extends StatefulWidget {
  const QuickLikeButton({
    super.key,
    required this.onTap,
    this.tooltip,
    this.throttle = const Duration(seconds: 2),
  });

  final VoidCallback? onTap;
  final String? tooltip;
  final Duration throttle;

  @override
  State<QuickLikeButton> createState() => _QuickLikeButtonState();
}

class _QuickLikeButtonState extends State<QuickLikeButton>
    with SingleTickerProviderStateMixin {
  /// Bằng kích thước chạm mặc định của [IconButton] — giữ nút 👍 cùng chiều cao
  /// (và cùng tâm) với nút emoji đứng cạnh nó trong composer.
  static const double _buttonSize = 48;
  static const double _iconSize = 22;

  late final AnimationController _bump;
  DateTime? _lastTap;

  @override
  void initState() {
    super.initState();
    _bump = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
  }

  @override
  void dispose() {
    _bump.dispose();
    super.dispose();
  }

  bool _isThrottled() {
    final now = DateTime.now();
    final last = _lastTap;
    if (last != null && now.difference(last) < widget.throttle) {
      return true;
    }
    _lastTap = now;
    return false;
  }

  Future<void> _handleTap() async {
    if (widget.onTap == null) return;
    if (_isThrottled()) return;
    if (!kIsWeb) {
      // HapticFeedback chỉ có ý nghĩa trên mobile; trên web một số engine
      // throw assertion khi gọi platform channel → bỏ qua.
      HapticFeedback.lightImpact();
    }
    widget.onTap!();
    await _bump.forward(from: 0);
    if (!mounted) return;
    await _bump.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final tooltipText =
        widget.tooltip ??
        (AppLocalizations.of(context) ?? currentL10n()).pollQuickLike;
    return Tooltip(
      message: tooltipText,
      child: InkResponse(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: enabled ? _handleTap : null,
        radius: 24,
        child: SizedBox.square(
          dimension: _buttonSize,
          child: Center(
            child: AnimatedBuilder(
              animation: _bump,
              builder: (_, child) {
                final scale = 1.0 + 0.25 * _bump.value;
                return Transform.scale(scale: scale, child: child);
              },
              child: Opacity(
                opacity: enabled ? 1.0 : 0.4,
                child: const EmojiImage(emoji: '👍', size: _iconSize),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
