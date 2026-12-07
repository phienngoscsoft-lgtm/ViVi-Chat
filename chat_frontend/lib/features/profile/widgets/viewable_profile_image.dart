import 'package:flutter/material.dart';

import '../../../data/models/avatar.dart';
import '../../../data/models/profile_cover.dart';
import '../../chat/media_window/media_viewer_launcher.dart';
import '../../chat/media_window/media_viewer_open_request.dart';

/// Cỡ avatar mở ra xem — bản lớn nhất backend lưu (512px).
const double _avatarFullSizePx = 512;

/// Bọc ảnh đại diện / ảnh bìa trong hộp thoại hồ sơ: bấm vào là mở trình xem
/// ảnh như mọi ảnh khác trong app (desktop: cửa sổ ảnh riêng; web/mobile: lớp
/// phủ toàn màn hình). [url] null (chưa đặt ảnh) → không bấm được, chỉ vẽ
/// [child].
class ViewableProfileImage extends StatelessWidget {
  const ViewableProfileImage({
    super.key,
    required this.url,
    required this.title,
    required this.child,
  });

  /// URL ảnh đại diện cỡ lớn nhất, hoặc null khi chưa có ảnh đại diện.
  static String? avatarUrlOf(Avatar? avatar) =>
      avatar?.urlForSize(_avatarFullSizePx);

  /// URL ảnh bìa cỡ lớn nhất, hoặc null khi chưa có ảnh bìa.
  static String? coverUrlOf(ProfileCover? cover) =>
      cover?.urlForWidth(double.infinity);

  final String? url;

  /// Tiêu đề trên trình xem — tên người có ảnh.
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    if (url == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        // Vùng chạm phủ cả khung, kể cả khi [child] là hộp trong suốt.
        behavior: HitTestBehavior.opaque,
        onTap: () => openMediaViewer(
          context,
          MediaViewerOpenRequest.standalone(url, title: title),
        ),
        child: child,
      ),
    );
  }
}
