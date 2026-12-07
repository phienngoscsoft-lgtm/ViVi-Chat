import 'package:flutter/material.dart';

/// Icon "chia sẻ / chuyển tiếp" dùng chung cho mọi lối vào chia sẻ (hover
/// toolbar, menu ngữ cảnh, thanh chọn nhiều tin, kho phương tiện…).
///
/// Material không có glyph mũi tên cong hướng phải nên phải lật ngang
/// [Icons.reply]; `Icons.shortcut` (mũi tên gập vuông) trông thô so với các
/// icon bo tròn xung quanh. Gom vào một widget để mọi nơi cùng một hình.
class ShareArrowIcon extends StatelessWidget {
  const ShareArrowIcon({super.key, this.size, this.color});

  /// Bỏ trống để lấy theo `IconTheme` của nơi đặt.
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Transform.scale(
    scaleX: -1,
    child: Icon(Icons.reply, size: size, color: color),
  );
}
