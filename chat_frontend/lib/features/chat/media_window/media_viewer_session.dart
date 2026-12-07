import 'package:flutter/foundation.dart';

import '../../../data/models/attachment.dart';
import '../widgets/media_gallery_models.dart';
import '../widgets/media_viewer_actions.dart';
import '../widgets/reaction_users_sheet.dart';

/// Cảm xúc của hội thoại tại một thời điểm, dạng gửi được qua IPC.
@immutable
class MediaViewerReactionSnapshot {
  const MediaViewerReactionSnapshot({
    this.messageReactions = const {},
    this.usersByMessage = const {},
  });

  static const empty = MediaViewerReactionSnapshot();

  /// messageId → (userId → emoji), đúng hình dạng của `ChatInteractionsState`.
  final Map<String, Map<String, String>> messageReactions;

  /// messageId → người đã thả kèm tên/avatar. Tính sẵn ở cửa sổ chính vì tên
  /// thành viên chỉ có ở đó.
  final Map<String, List<ReactionUser>> usersByMessage;
}

/// Một lần mở trình xem trong cửa sổ ảnh riêng.
///
/// Mỗi lần mở có [sessionId] mới: yêu cầu hay sự kiện mang id cũ là của nội
/// dung đã bị thay, hai phía đều bỏ qua.
@immutable
class MediaViewerSession {
  MediaViewerSession({
    required this.sessionId,
    required this.items,
    required int initialIndex,
    required this.capabilities,
    this.headerTitle,
    this.reactions = MediaViewerReactionSnapshot.empty,
  }) : initialIndex = items.isEmpty
           ? 0
           : initialIndex.clamp(0, items.length - 1) {
    if (items.isEmpty) {
      throw ArgumentError.value(items, 'items', 'phiên xem ảnh phải có ảnh');
    }
  }

  final String sessionId;

  /// Mới → cũ, cùng thứ tự với trình xem trong app.
  final List<MediaGalleryItem> items;
  final int initialIndex;
  final String? headerTitle;
  final MediaViewerCapabilities capabilities;
  final MediaViewerReactionSnapshot reactions;
}

/// Một lần mở tài liệu (PDF / văn bản / Office) trong cửa sổ xem riêng.
///
/// Dùng chung [sessionId] với phiên ảnh: mở tài liệu là thay nội dung đang
/// hiện, yêu cầu mang id cũ bị bỏ qua như phiên ảnh.
@immutable
class DocumentViewerSession {
  const DocumentViewerSession({
    required this.sessionId,
    required this.attachment,
  });

  final String sessionId;

  /// `url` là link tươi xin lúc mở; hết hạn thì trình xem xin lại qua IPC.
  final Attachment attachment;
}
