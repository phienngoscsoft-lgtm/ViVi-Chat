import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Một nút trong hàng hành động lộ ra khi vuốt trái một dòng hội thoại.
class SwipeAction {
  const SwipeAction({
    required this.icon,
    required this.label,
    required this.background,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final Color background;

  /// Chạy sau khi panel đã đóng, nên callback được phép mở dialog/menu.
  final VoidCallback onPressed;
}

/// Bảng màu nút vuốt — theo quy ước iOS: xám cho nhóm hành động phụ, đỏ cho
/// hành động phá hủy, xanh cho hành động an toàn.
abstract final class SwipeActionColors {
  static const Color neutral = Color(0xFF8E8E93);
  static const Color destructive = Color(0xFFFF3B30);
  static const Color safe = Color(0xFF007AFF);
}

/// Cử chỉ vuốt chỉ có ý nghĩa trên thiết bị cảm ứng. Desktop/web giữ nguyên
/// chuột phải + long-press vì kéo ngang ở đó dễ nhầm với thao tác chọn.
bool get isSwipeActionsSupportedPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Khóa của panel đang mở. Zalo/iOS chỉ cho phép một dòng mở tại một thời
/// điểm — mở dòng mới thì dòng cũ tự đóng.
final ValueNotifier<Object?> _openPanelKey = ValueNotifier<Object?>(null);

/// Bọc một dòng danh sách để vuốt trái lộ hàng nút hành động (tham chiếu Zalo).
///
/// Hàng nút vẽ từ trái sang phải đúng thứ tự [actions]; đặt hành động an toàn
/// ở cuối danh sách để nó nằm ngoài cùng, xa ngón tay nhất khi vuốt hụt.
/// Widget cố ý KHÔNG hỗ trợ vuốt-mạnh-để-kích-hoạt: người dùng luôn phải bấm
/// đúng nút, nên không có thao tác phá hủy nào xảy ra chỉ vì vuốt quá đà.
class ConversationSwipeActions extends StatefulWidget {
  const ConversationSwipeActions({
    super.key,
    required this.panelKey,
    required this.actions,
    required this.child,
  });

  /// Định danh dòng này trong danh sách — dùng để biết panel nào đang mở.
  final Object panelKey;

  final List<SwipeAction> actions;
  final Widget child;

  @override
  State<ConversationSwipeActions> createState() =>
      _ConversationSwipeActionsState();
}

class _ConversationSwipeActionsState extends State<ConversationSwipeActions>
    with SingleTickerProviderStateMixin {
  /// Bề rộng mỗi nút — đủ chỗ cho icon + nhãn một dòng ở cỡ chữ 12.
  static const double _actionWidth = 76;
  static const Duration _snapDuration = Duration(milliseconds: 180);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _snapDuration,
  );

  double get _maxOffset => widget.actions.length * _actionWidth;

  bool get _isOpen => _controller.value > 0;

  @override
  void initState() {
    super.initState();
    _openPanelKey.addListener(_closeWhenAnotherRowOpens);
  }

  @override
  void dispose() {
    _openPanelKey.removeListener(_closeWhenAnotherRowOpens);
    if (_openPanelKey.value == widget.panelKey) {
      _openPanelKey.value = null;
    }
    _controller.dispose();
    super.dispose();
  }

  void _closeWhenAnotherRowOpens() {
    if (_openPanelKey.value != widget.panelKey && _isOpen) {
      _controller.animateTo(0, duration: _snapDuration, curve: Curves.easeOut);
    }
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (_maxOffset == 0) return;
    // Vuốt sang TRÁI (delta âm) mở panel → đảo dấu để value tăng dần 0…1.
    final next = _controller.value - details.primaryDelta! / _maxOffset;
    _controller.value = next.clamp(0.0, 1.0);
  }

  void _handleDragEnd(DragEndDetails details) {
    const flingVelocity = 300.0;
    final velocity = details.primaryVelocity ?? 0;
    final shouldOpen = velocity < -flingVelocity
        ? true
        : velocity > flingVelocity
        ? false
        : _controller.value >= 0.5;
    _animateTo(shouldOpen ? 1 : 0);
  }

  void _animateTo(double target) {
    if (target > 0) {
      _openPanelKey.value = widget.panelKey;
    } else if (_openPanelKey.value == widget.panelKey) {
      _openPanelKey.value = null;
    }
    _controller.animateTo(
      target,
      duration: _snapDuration,
      curve: Curves.easeOut,
    );
  }

  /// Đóng panel rồi mới chạy hành động: dialog xác nhận hay menu bật lên khi
  /// dòng vẫn đang lệch sang trái trông như lỗi dựng hình.
  Future<void> _runAction(SwipeAction action) async {
    await _controller.animateTo(
      0,
      duration: _snapDuration,
      curve: Curves.easeOut,
    );
    if (!mounted) return;
    action.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.actions.isEmpty) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final offset = _controller.value * _maxOffset;
        return GestureDetector(
          onHorizontalDragUpdate: _handleDragUpdate,
          onHorizontalDragEnd: _handleDragEnd,
          child: Stack(
            children: [
              Positioned.fill(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (final action in widget.actions)
                      _ActionButton(
                        action: action,
                        width: _actionWidth,
                        // Nút chỉ bấm được khi panel đã lộ ra đủ rộng.
                        onPressed: offset > _actionWidth / 2
                            ? () => _runAction(action)
                            : null,
                      ),
                  ],
                ),
              ),
              Transform.translate(
                offset: Offset(-offset, 0),
                child: _isOpen
                    // Panel đang mở: chạm vào dòng là đóng lại, không mở hội
                    // thoại — giống iOS. IgnorePointer chặn tap chạm tới tile.
                    ? GestureDetector(
                        // opaque: con là IgnorePointer nên hit test không bao
                        // giờ tới được nó — deferToChild mặc định sẽ nuốt mất
                        // cú chạm và panel không đóng được.
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _animateTo(0),
                        child: IgnorePointer(child: child),
                      )
                    : child,
              ),
            ],
          ),
        );
      },
      child: widget.child,
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.action,
    required this.width,
    required this.onPressed,
  });

  final SwipeAction action;
  final double width;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: action.background,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onPressed,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(action.icon, color: Colors.white, size: 22),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
