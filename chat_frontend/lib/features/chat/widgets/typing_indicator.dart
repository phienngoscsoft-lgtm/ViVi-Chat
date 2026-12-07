import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 004 — Hiển thị "X đang soạn tin..." + 3 chấm animation.
///
/// Đặt phía trên `MessageComposer`. Nếu không có user nào đang gõ thì
/// render `SizedBox.shrink()` (không chiếm chiều cao layout) và dừng hoạt ảnh.
///
/// Hiện tại label chỉ dùng userId hoặc display name truyền vào. Khi có
/// presence/user-profile cache sau này, có thể join để hiện đẹp hơn.
class TypingIndicator extends StatefulWidget {
  final Iterable<String> userIds;

  /// Resolver tuỳ chọn để map userId → display name. Nếu trả null hoặc
  /// rỗng, fallback hiển thị userId.
  final String Function(String userId)? displayNameOf;

  const TypingIndicator({super.key, required this.userIds, this.displayNameOf});

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _animateOnlyWhileSomeoneTypes();
  }

  @override
  void didUpdateWidget(covariant TypingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _animateOnlyWhileSomeoneTypes();
  }

  // Màn chat gắn indicator này thường trực, kể cả khi không ai gõ. Để hoạt ảnh
  // chạy lúc đó thì dù không hiện gì, cả màn vẫn bị vẽ lại ~60 khung/giây khi
  // đứng yên — tốn pin, máy ấm (đo trên Vsmart Live: 184 khung trong 3 giây).
  void _animateOnlyWhileSomeoneTypes() {
    final someoneTyping = widget.userIds.isNotEmpty;
    if (someoneTyping && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!someoneTyping && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ids = widget.userIds.toList(growable: false);
    if (ids.isEmpty) return const SizedBox.shrink();

    final label = _buildLabel(context, ids);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          _AnimatedDots(controller: _ctrl),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  String _buildLabel(BuildContext context, List<String> ids) {
    final l10n = AppLocalizations.of(context)!;
    final resolver = widget.displayNameOf;
    if (ids.length == 1) {
      final name = resolver?.call(ids.first);
      final who = (name != null && name.trim().isNotEmpty) ? name : ids.first;
      return l10n.userIsTyping(who);
    }
    return l10n.usersAreTyping(ids.length);
  }
}

class _AnimatedDots extends StatelessWidget {
  final AnimationController controller;
  const _AnimatedDots({required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final t = controller.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < 3; i++) _Dot(opacity: _dotOpacity(t, i)),
          ],
        );
      },
    );
  }

  /// 3 chấm sáng lệch pha — tạo cảm giác "đang gõ".
  double _dotOpacity(double t, int index) {
    final phase = (t - index * 0.18) % 1.0;
    if (phase < 0) return 0.3;
    if (phase < 0.5) return 0.3 + phase; // 0.3 → 0.8
    return 0.8 - (phase - 0.5); // 0.8 → 0.3
  }
}

class _Dot extends StatelessWidget {
  final double opacity;
  const _Dot({required this.opacity});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      width: 5,
      height: 5,
      decoration: BoxDecoration(
        color: AppColors.textSecondary.withValues(alpha: opacity.clamp(0, 1)),
        shape: BoxShape.circle,
      ),
    );
  }
}
