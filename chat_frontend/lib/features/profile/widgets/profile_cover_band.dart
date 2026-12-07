import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../data/models/profile_cover.dart';

/// Dải ảnh bìa ở đầu hộp thoại hồ sơ: ảnh bìa người dùng đặt, hoặc dải màu
/// mặc định khi chưa đặt / ảnh tải hỏng. Kích thước do cha quyết định.
class ProfileCoverBand extends StatelessWidget {
  const ProfileCoverBand({super.key, required this.cover});

  final ProfileCover? cover;

  static const _fallback = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF2B5876), Color(0xFF4E4376)],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cover = this.cover;
    if (cover == null) return _fallback;
    return LayoutBuilder(
      builder: (context, constraints) {
        final physicalWidth =
            constraints.maxWidth * MediaQuery.devicePixelRatioOf(context);
        return Image(
          image: CachedNetworkImageProvider(cover.urlForWidth(physicalWidth)),
          fit: BoxFit.cover,
          // Giữ dải màu trong lúc tải để đầu hộp thoại không nháy trắng.
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) =>
              frame == null && !wasSynchronouslyLoaded ? _fallback : child,
          errorBuilder: (_, _, _) => _fallback,
        );
      },
    );
  }
}
