import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router.dart';
import '../../../data/models/message.dart';
import '../state/chat_interactions_state.dart';
import 'copy_image_action.dart';
import 'media_gallery_models.dart';
import 'media_viewer_actions.dart';
import 'reaction_users_sheet.dart';

/// Hành động của trình xem chạy ngay trong cửa sổ chính của app.
///
/// Đi qua đúng những notifier / router mà khung chat dùng, nên thả cảm xúc hay
/// xoá trong trình xem là khung chat thấy ngay và ngược lại. Cửa sổ ảnh riêng
/// trên desktop cũng nhờ chính lớp này thực thi (qua host) — logic hành động
/// chỉ có một bản.
///
/// Người tạo phải gọi [dispose] khi trình xem đóng: lớp này giữ một lượt
/// lắng nghe `chatInteractionsProvider`, thứ vốn tự huỷ khi không ai nghe.
class InAppMediaViewerActions extends ChangeNotifier
    implements MediaViewerActions {
  InAppMediaViewerActions({
    required ProviderContainer container,
    MediaViewerReactions? reactions,
    MediaGalleryPageLoader? loadPage,
    ValueChanged<String>? onViewOriginalMessage,
  }) : _container = container,
       _reactions = reactions,
       _loadPage = loadPage,
       _onViewOriginalMessage = onViewOriginalMessage {
    final binding = reactions;
    if (binding != null) {
      _subscription = container.listen<ChatInteractionsState>(
        chatInteractionsProvider(binding.channel),
        _onInteractionsChanged,
      );
    }
  }

  final ProviderContainer _container;
  final MediaViewerReactions? _reactions;
  final MediaGalleryPageLoader? _loadPage;
  final ValueChanged<String>? _onViewOriginalMessage;
  ProviderSubscription<ChatInteractionsState>? _subscription;
  final _removed = StreamController<String>.broadcast();

  @override
  MediaViewerCapabilities get capabilities => MediaViewerCapabilities(
    myUserId: _reactions?.myUserId,
    canReact: _reactions != null,
    canViewOriginalMessage: _onViewOriginalMessage != null,
    canLoadMore: _loadPage != null,
  );

  @override
  Listenable get reactionsChanged => this;

  @override
  ChatInteractionsState get reactionState =>
      _subscription?.read() ?? const ChatInteractionsState();

  @override
  Stream<String> get removedMessageIds => _removed.stream;

  void _onInteractionsChanged(
    ChatInteractionsState? previous,
    ChatInteractionsState next,
  ) {
    final before = previous?.locallyDeletedIds ?? const <String>{};
    for (final id in next.locallyDeletedIds.difference(before)) {
      _removed.add(id);
    }
    if (!identical(previous?.messageReactions, next.messageReactions)) {
      notifyListeners();
    }
  }

  ChatInteractionsNotifier get _interactions =>
      _container.read(chatInteractionsProvider(_reactions!.channel).notifier);

  @override
  List<ReactionUser> reactionUsersOf(String messageId) =>
      _reactions?.usersOf(messageId) ?? const [];

  @override
  Future<void> toggleReaction(String messageId, String emoji) =>
      _interactions.toggleMyReaction(
        messageId: messageId,
        myUserId: _reactions!.myUserId,
        emoji: emoji,
      );

  @override
  Future<void> deleteForMe(String messageId) =>
      _interactions.deleteForMe(messageId);

  @override
  Future<void> recall(String messageId) => _interactions.recall(messageId);

  @override
  Future<void> copyImage(BuildContext context, Attachment attachment) =>
      copyAttachmentImage(context, attachment);

  /// Dựng `ChatMessage` tối thiểu từ mục đang xem — màn chuyển tiếp chỉ dùng
  /// `id` để gọi API (giống media_thumb_action_handler).
  @override
  void share(MediaGalleryItem item) {
    final attachment = item.attachment;
    final message = ChatMessage(
      id: item.messageId,
      from: item.senderId,
      // Field `to` không được forward dùng tới — để rỗng làm placeholder.
      to: '',
      text: '',
      ts: item.ts.millisecondsSinceEpoch,
      contentType: attachment.mime.startsWith('video/') ? 'video' : 'image',
      attachment: attachment,
    );
    _container.read(routerProvider).push('/forward', extra: [message]);
  }

  @override
  void viewOriginalMessage(String messageId) =>
      _onViewOriginalMessage?.call(messageId);

  @override
  Future<MediaGalleryPage> loadPage(DateTime? before) => _loadPage!(before);

  @override
  void dispose() {
    _subscription?.close();
    _subscription = null;
    unawaited(_removed.close());
    super.dispose();
  }
}
