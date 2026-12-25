import 'package:flutter/foundation.dart';

import '../../../data/models/avatar.dart';
import '../../../data/models/message.dart';
import 'reaction_users_sheet.dart';

/// Một mục ảnh trong gallery của một conversation. Bao đủ metadata để viewer
/// render header (tên người gửi) + footer (avatar/tên/timestamp) + sidebar
/// (group theo ngày). Bóc tách khỏi `ChatMessage` để viewer không cần biết
/// model rộng hơn — dễ tái sử dụng cho room sau này.
class MediaGalleryItem {
  const MediaGalleryItem({
    required this.messageId,
    required this.senderId,
    required this.senderName,
    this.senderAvatar,
    required this.attachment,
    required this.ts,
    this.unsentBytes,
  });

  /// Một tệp đứng riêng, không gắn với tin nhắn nào — ảnh/video mở thẳng từ
  /// URL. Không có người gửi nên trình xem không vẽ footer; URL làm id.
  factory MediaGalleryItem.standalone(String url, {String mime = 'image/*'}) =>
      MediaGalleryItem(
        messageId: url,
        senderId: '',
        senderName: '',
        attachment: Attachment(url: url, mime: mime, size: 0),
        ts: DateTime.now(),
      );

  /// Ảnh còn nằm trong ô soạn, chưa gửi: chưa có trên máy chủ nên không có URL,
  /// trình xem vẽ thẳng từ [bytes]. [id] chỉ cần khác nhau trong một lần mở.
  factory MediaGalleryItem.unsent({
    required String id,
    required Uint8List bytes,
    required String mime,
  }) => MediaGalleryItem(
    messageId: id,
    senderId: '',
    senderName: '',
    attachment: Attachment(url: '', mime: mime, size: bytes.length),
    ts: DateTime.now(),
    unsentBytes: bytes,
  );

  final String messageId;
  final String senderId;
  final String senderName;

  /// Ảnh đại diện người gửi — null thì footer hiện chữ cái đầu của [senderName].
  final Avatar? senderAvatar;
  final Attachment attachment;
  final DateTime ts;

  /// Nội dung ảnh chưa gửi; null với mọi ảnh đã nằm trên máy chủ.
  final Uint8List? unsentBytes;

  /// Ảnh chưa gửi thì chỉ xem được: tải về, copy, chia sẻ đều cần URL.
  bool get isUnsent => unsentBytes != null;
}

/// Một trang ảnh/video nạp thêm cho gallery: [items] xếp mới → cũ,
/// [nextBefore] là con trỏ thời gian để xin trang cũ hơn (null = đã hết kho).
@immutable
class MediaGalleryPage {
  const MediaGalleryPage({required this.items, this.nextBefore});

  final List<MediaGalleryItem> items;
  final DateTime? nextBefore;
}

/// Nguồn ảnh của **cả hội thoại** cho gallery.
///
/// Khung chat chỉ giữ phần lịch sử đã tải, nên nếu danh sách bên trái viewer
/// chỉ dựng từ đó thì nó khuyết ảnh cũ — người xem tưởng viewer đang lọc theo
/// loại tin. Truyền loader này để viewer tự xin thêm từ kho phương tiện của
/// hội thoại, [before] = null nghĩa là xin trang mới nhất.
typedef MediaGalleryPageLoader =
    Future<MediaGalleryPage> Function(DateTime? before);

/// Cho phép thả cảm xúc ngay trong trình xem ảnh.
///
/// Viewer không tự biết mình đang mở từ hội thoại nào, nên nơi mở (khung chat)
/// truyền kênh + id người dùng để viewer đọc đúng nhóm cảm xúc và ghi lại qua
/// CÙNG notifier với bong bóng tin — thả trong viewer là thấy ngay ngoài khung
/// chat và ngược lại. Bỏ trống (vd mở từ panel Kho lưu trữ) thì viewer chỉ xem.
@immutable
class MediaViewerReactions {
  const MediaViewerReactions({
    required this.channel,
    required this.myUserId,
    required this.usersOf,
  });

  /// Kênh Centrifugo của hội thoại — khoá của `chatInteractionsProvider`.
  final String channel;
  final String myUserId;

  /// Tra tên + avatar người đã thả để hiện danh sách khi chạm badge. Viewer
  /// chỉ có `userId`, còn tên thành viên nằm ở khung chat.
  final List<ReactionUser> Function(String messageId) usersOf;
}
