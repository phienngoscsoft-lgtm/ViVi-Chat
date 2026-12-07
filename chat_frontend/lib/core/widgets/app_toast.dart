import 'package:flutter/material.dart';

/// Toast tối giản style Zalo — pill đen mờ ở giữa-dưới màn hình, fade in/out
/// tự động. KHÔNG dùng [SnackBar] (slide-from-bottom, chiếm full width) cho
/// các thông báo nhẹ (vd "Đã ghim", "Đã bỏ ghim").
///
/// Cùng lúc chỉ 1 toast hiện; gọi liên tiếp sẽ replace toast cũ.
class AppToast {
  AppToast._();

  static OverlayEntry? _current;

  static const Duration _defaultDuration = Duration(seconds: 2);
  static const Duration _fadeDuration = Duration(milliseconds: 180);

  /// Thời gian hiện lâu hơn khi toast có nút hành động — người dùng cần kịp
  /// đọc rồi bấm (vd "Hoàn tác" sau khi xoá tin).
  static const Duration _withActionDuration = Duration(seconds: 5);

  static void show(
    BuildContext context,
    String message, {
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final hasAction = actionLabel != null && onAction != null;

    // Replace toast cũ ngay (không animate ra) — UX bám sát action mới nhất.
    _current?.remove();

    late OverlayEntry entry;
    void dismiss() {
      if (_current == entry) {
        entry.remove();
        _current = null;
      }
    }

    entry = OverlayEntry(
      builder: (_) => _ToastWidget(
        message: message,
        totalDuration:
            duration ?? (hasAction ? _withActionDuration : _defaultDuration),
        fadeDuration: _fadeDuration,
        actionLabel: actionLabel,
        onAction: hasAction
            ? () {
                dismiss();
                onAction();
              }
            : null,
        onDismiss: dismiss,
      ),
    );
    overlay.insert(entry);
    _current = entry;
  }
}

class _ToastWidget extends StatefulWidget {
  const _ToastWidget({
    required this.message,
    required this.totalDuration,
    required this.fadeDuration,
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final Duration totalDuration;
  final Duration fadeDuration;
  final VoidCallback onDismiss;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<_ToastWidget> createState() => _ToastWidgetState();
}

class _ToastWidgetState extends State<_ToastWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.fadeDuration);
    _opacity = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _ctrl.forward();
    Future.delayed(widget.totalDuration - widget.fadeDuration, () async {
      if (!mounted) return;
      await _ctrl.reverse();
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onAction = widget.onAction;
    final actionLabel = widget.actionLabel;
    final hasAction = onAction != null && actionLabel != null;

    final pill = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  widget.message,
                  textAlign: hasAction ? TextAlign.start : TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    height: 1.3,
                  ),
                ),
              ),
              if (hasAction) ...[
                const SizedBox(width: 12),
                InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  onTap: onAction,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      actionLabel,
                      style: const TextStyle(
                        color: Color(0xFF4EA1FF),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    // Không có hành động → chặn mọi tương tác để toast không "ăn" tap. Có hành
    // động thì chỉ riêng pill nhận tap (Center chỉ hit-test đúng phần con).
    return Positioned.fill(
      child: FadeTransition(
        opacity: _opacity,
        child: Center(child: hasAction ? pill : IgnorePointer(child: pill)),
      ),
    );
  }
}
