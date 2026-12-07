import 'package:flutter/foundation.dart';

import '../widgets/media_gallery_models.dart';

/// Yêu cầu mở trình xem ảnh — cùng một dạng cho lớp phủ lẫn cửa sổ riêng.
@immutable
class MediaViewerOpenRequest {
  const MediaViewerOpenRequest({
    required this.items,
    required this.initialIndex,
    this.headerTitle,
    this.peerId,
    this.reactions,
    this.loadPage,
    this.onViewOriginalMessage,
  });

  /// Một tệp mở thẳng từ URL (bong bóng ảnh/video đơn) — không footer, chỉ xem.
  factory MediaViewerOpenRequest.standalone(
    String url, {
    String mime = 'image/*',
    String? title,
  }) => MediaViewerOpenRequest(
    items: [MediaGalleryItem.standalone(url, mime: mime)],
    initialIndex: 0,
    headerTitle: title,
  );

  /// Mới → cũ.
  final List<MediaGalleryItem> items;
  final int initialIndex;
  final String? headerTitle;

  /// Hội thoại chứa các ảnh — cửa sổ riêng dùng để nhảy về tin gốc. Bỏ trống
  /// khi mở từ nơi không có khung chat (kho lưu trữ).
  final String? peerId;

  /// Bỏ trống thì trình xem chỉ để xem: không cảm xúc / xoá / thu hồi.
  final MediaViewerReactions? reactions;

  /// Nguồn ảnh cũ hơn của hội thoại. Bỏ trống thì chỉ có [items].
  final MediaGalleryPageLoader? loadPage;

  /// Lớp phủ trong app: đóng trình xem rồi cuộn khung chat tới tin. Cửa sổ
  /// riêng không dùng — nó nhảy tới tin qua [peerId] (khung chat gốc có thể đã
  /// đóng trong lúc cửa sổ ảnh mở).
  final ValueChanged<String>? onViewOriginalMessage;
}
