import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../data/models/shared_item.dart';

/// Ảnh thu nhỏ của một [MediaItem] trong panel thông tin và kho lưu trữ.
///
/// Gom về một chỗ hai quy tắc mà mọi ô ảnh ở đây phải theo, kẻo hội thoại
/// đông ảnh làm app nặng dần:
/// - Giải mã theo cỡ ô, không theo cỡ gốc: ảnh 12MP giải mã nguyên cỡ chiếm
///   ~48MB RAM trong khi ô chỉ rộng ~100px — cuộn kho vài chục ảnh trên
///   Android máy yếu là hệ điều hành giết app.
/// - Khoá cache theo tin nhắn, không theo URL: URL là presigned GET, ký lại
///   (đổi chữ ký) ở mỗi lượt gọi API — khoá theo URL thì lần mở panel nào,
///   hay mỗi ảnh mới tới khi panel đang mở, cũng tải lại cả lưới.
class MediaThumbImage extends StatelessWidget {
  const MediaThumbImage({
    super.key,
    required this.item,
    required this.errorWidget,
    this.placeholder,
  });

  final MediaItem item;
  final Widget errorWidget;
  final Widget? placeholder;

  /// Cỡ giải mã làm tròn lên bội số này: kéo giãn cửa sổ desktop làm cỡ ô đổi
  /// từng pixel — không làm tròn thì khung hình nào cũng giải mã lại cả lưới.
  static const int _decodeStepPx = 128;

  /// Chỉ dùng khi ô không có cỡ hữu hạn; mọi lưới hiện tại đều cố định cỡ ô.
  static const double _fallbackCellSide = 120;

  @override
  Widget build(BuildContext context) {
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final decodePx = decodeSizeFor(constraints, devicePixelRatio);
        // Chỉ đặt MỘT chiều giải mã: đặt cả hai thì ảnh bị ép đúng khung (như
        // BoxFit.fill) — ảnh không vuông bị méo. Chọn chiều ngắn của ảnh để
        // bản giải mã vẫn phủ kín ô sau BoxFit.cover; tin cũ thiếu kích thước
        // gốc thì giải mã theo bề ngang.
        final isLandscape = (item.width ?? 0) > (item.height ?? 0);
        return CachedNetworkImage(
          // Cùng cacheKey thì provider được coi là một ảnh dù URL đổi, nên ô
          // đang lỗi vì link hết hạn (panel hiện trang cache trước khi có
          // trang mới) sẽ kẹt lỗi mãi. Đổi key theo URL buộc dựng lại ô; ảnh
          // đã tải thì vẫn trúng cache theo cacheKey, không tải lại.
          key: ValueKey(item.url),
          imageUrl: item.url,
          cacheKey: item.messageId,
          fit: BoxFit.cover,
          memCacheWidth: isLandscape ? null : decodePx,
          memCacheHeight: isLandscape ? decodePx : null,
          placeholder: placeholder == null ? null : (_, _) => placeholder!,
          errorWidget: (_, _, _) => errorWidget,
        );
      },
    );
  }

  /// Số pixel thật theo cạnh dài của ô, làm tròn lên bội [_decodeStepPx].
  @visibleForTesting
  static int decodeSizeFor(
    BoxConstraints constraints,
    double devicePixelRatio,
  ) {
    final finiteSides = [
      constraints.maxWidth,
      constraints.maxHeight,
    ].where((side) => side.isFinite);
    final cellSide = finiteSides.isEmpty
        ? _fallbackCellSide
        : finiteSides.reduce(math.max);
    final steps = (cellSide * devicePixelRatio / _decodeStepPx).ceil();
    return math.max(1, steps) * _decodeStepPx;
  }
}
