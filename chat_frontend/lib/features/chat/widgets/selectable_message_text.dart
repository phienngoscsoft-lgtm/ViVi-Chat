import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/layout/responsive.dart';

/// Cho phép bôi đen **một phần** chữ trong bubble tin nhắn rồi sao chép bằng
/// `Ctrl/⌘ + C` — hành vi quen thuộc của Zalo PC.
///
/// Chỉ bật ở layout rộng (PC / web desktop): trên mobile, long-press là cử chỉ
/// mở lớp phủ hành động tin nhắn, còn `SelectionArea` cũng bắt long-press để
/// bung tay cầm chọn chữ — hai cử chỉ tranh nhau thì menu tin nhắn biến mất.
/// Mobile vẫn sao chép được cả tin qua menu "Sao chép".
///
/// Hai điều chỉnh so với `SelectionArea` trần, đều vì bubble đã có menu riêng:
/// - Toolbar chọn chữ mặc định của Flutter bị tắt ([contextMenuBuilder] rỗng).
/// - Chuột phải được bắt bằng [Listener] **ngoài** vùng chọn: `SelectableRegion`
///   thắng gesture arena trước `GestureDetector` bọc bubble, nên nếu không tự
///   chuyển tiếp thì chuột phải vào chữ sẽ không mở được menu tin nhắn.
class SelectableMessageText extends StatelessWidget {
  const SelectableMessageText({
    super.key,
    required this.child,
    this.onSecondaryTapAt,
  });

  final Widget child;

  /// Mở menu tin nhắn tại vị trí con trỏ (toạ độ global). Null → không chuyển
  /// tiếp chuột phải.
  final void Function(Offset globalPosition)? onSecondaryTapAt;

  @override
  Widget build(BuildContext context) {
    if (usesMobileUi(context)) return child;

    final selectable = SelectionArea(
      contextMenuBuilder: (_, _) => const SizedBox.shrink(),
      child: child,
    );

    if (onSecondaryTapAt == null) return selectable;

    return Listener(
      onPointerDown: (event) {
        if (event.kind != PointerDeviceKind.mouse) return;
        if (event.buttons & kSecondaryMouseButton == 0) return;
        onSecondaryTapAt!(event.position);
      },
      child: selectable,
    );
  }
}
