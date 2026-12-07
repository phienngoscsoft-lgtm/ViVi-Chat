import 'package:flutter/material.dart';

import '../../../data/models/attachment.dart';
import '../../../data/models/shared_item.dart';
import '../state/sender_profiles_state.dart';
import '../media_window/media_viewer_launcher.dart';
import '../media_window/media_viewer_open_request.dart';
import '../widgets/media_gallery_models.dart';
import '../widgets/video_viewer.dart';

/// Mở trình xem fullscreen cho một mục Ảnh/Video được tap trong panel
/// "Thông tin hội thoại" hoặc "Kho lưu trữ".
///
/// - Video → [VideoViewer] (phát ngay, không gallery vì viewer ảnh không
///   render được video).
/// - Ảnh → [MediaViewer] chế độ gallery: chỉ gồm các ảnh trong [items], sắp
///   theo thời gian giảm dần để thứ tự vuốt khớp thứ tự hiển thị của lưới.
///
/// [senderProfiles] — bản đồ `userId → tên + avatar` lấy từ
/// `senderProfilesProvider`; API kho lưu trữ chỉ trả `senderId` nên nếu thiếu
/// bản đồ này footer sẽ hiện id thô thay vì tên người gửi.
void openMediaItemViewer(
  BuildContext context, {
  required List<MediaItem> items,
  required MediaItem tapped,
  String? headerTitle,
  Map<String, SenderProfile> senderProfiles = const {},
}) {
  final mediaList = items.toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final index = mediaList.indexWhere((m) => m.messageId == tapped.messageId);
  if (index < 0) return;
  openMediaViewer(
    context,
    MediaViewerOpenRequest(
      items: mediaList
          .map((item) => _toGalleryItem(item, senderProfiles[item.senderId]))
          .toList(growable: false),
      initialIndex: index,
      headerTitle: headerTitle,
    ),
  );
}

MediaGalleryItem _toGalleryItem(MediaItem item, SenderProfile? sender) =>
    MediaGalleryItem(
      messageId: item.messageId,
      senderId: item.senderId,
      senderName: sender?.displayName ?? item.senderId,
      senderAvatar: sender?.avatar,
      attachment: Attachment(
        url: item.url,
        mime: item.mime ?? (item.isVideo ? 'video/*' : 'image/*'),
        size: 0,
        width: item.width,
        height: item.height,
      ),
      ts: item.createdAt,
    );
