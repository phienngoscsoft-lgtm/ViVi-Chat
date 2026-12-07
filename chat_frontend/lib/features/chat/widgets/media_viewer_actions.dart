import 'package:flutter/widgets.dart';

import '../../../data/models/attachment.dart';
import '../state/chat_interactions_state.dart';
import 'media_gallery_models.dart';
import 'reaction_users_sheet.dart';

/// Trình xem đang được trình bày theo cách nào.
///
/// Lớp phủ trong app (web, mobile) giữ thói quen chạm nền / vuốt dọc để đóng.
/// Cửa sổ riêng trên desktop thì không: người dùng thao tác bằng chuột, bấm
/// nhầm vào nền đen mà mất ảnh là khó chịu — chỉ đóng bằng nút X của cửa sổ
/// hoặc phím Esc, giống Zalo PC.
enum MediaViewerPresentation {
  overlay,
  standaloneWindow;

  bool get closesOnBackgroundTap => this == overlay;

  bool get dragsToDismiss => this == overlay;

  /// Cửa sổ riêng đã có nút X của hệ điều hành — thêm một nút nữa trong
  /// header chỉ làm người dùng phân vân bấm cái nào.
  bool get showsCloseButton => this == overlay;
}

/// Những gì trình xem được phép làm trong một lần mở.
///
/// Suy ra ở nơi mở: khung chat cho đủ; panel Thông tin / Kho lưu trữ không có
/// ngữ cảnh hội thoại nên chỉ xem.
@immutable
class MediaViewerCapabilities {
  const MediaViewerCapabilities({
    this.myUserId,
    this.canReact = false,
    this.canViewOriginalMessage = false,
    this.canLoadMore = false,
  });

  /// Chỉ xem, không cảm xúc / xoá / thu hồi / nhảy về tin.
  static const viewOnly = MediaViewerCapabilities();

  final String? myUserId;

  /// Thả cảm xúc — đi kèm xoá ở phía tôi và thu hồi, vì cả ba đều cần biết
  /// hội thoại + người đang xem.
  final bool canReact;

  final bool canViewOriginalMessage;

  /// Có nguồn để xin thêm ảnh cũ hơn của hội thoại.
  final bool canLoadMore;

  bool get canDelete => canReact;
}

/// Mọi việc trình xem cần nhờ bên ngoài làm.
///
/// Trình xem chỉ lo hiển thị. Nó không biết mình đang chạy trong cửa sổ chính
/// (có Riverpod, router, token) hay trong cửa sổ ảnh riêng (không có gì trong
/// số đó, phải nhờ cửa sổ chính qua IPC) — hai trường hợp là hai bản cài đặt
/// của lớp này.
abstract class MediaViewerActions {
  MediaViewerCapabilities get capabilities;

  /// Báo khi cảm xúc của hội thoại đổi (của mình hoặc người khác thả).
  Listenable get reactionsChanged;

  /// Ảnh chụp hiện tại của cảm xúc — chỉ `messageReactions` có nghĩa.
  ChatInteractionsState get reactionState;

  /// Id tin vừa bị gỡ khỏi hội thoại từ nơi khác (xoá ở phía tôi, thu hồi).
  Stream<String> get removedMessageIds;

  List<ReactionUser> reactionUsersOf(String messageId);

  Future<void> toggleReaction(String messageId, String emoji);

  Future<void> deleteForMe(String messageId);

  Future<void> recall(String messageId);

  /// Đặt ảnh lên clipboard và tự báo kết quả bằng toast trên [context].
  Future<void> copyImage(BuildContext context, Attachment attachment);

  /// Mở màn chọn nơi chuyển tiếp cho [item].
  void share(MediaGalleryItem item);

  /// Đưa người dùng về khung chat, cuộn tới tin chứa ảnh. Trình xem tự đóng
  /// trước khi gọi.
  void viewOriginalMessage(String messageId);

  /// Trang ảnh cũ hơn của hội thoại; chỉ gọi khi `capabilities.canLoadMore`.
  Future<MediaGalleryPage> loadPage(DateTime? before);
}
