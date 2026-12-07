import 'dart:async';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../../../core/errors/user_facing_error.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/api_client.dart';
import '../../../data/models/message.dart';
import '../../../services/image_clipboard.dart';
import '../state/chat_interactions_state.dart';
import '../widgets/media_gallery_models.dart';
import '../widgets/media_viewer_actions.dart';
import '../widgets/reaction_users_sheet.dart';
import 'media_viewer_session.dart';
import 'media_window_codec.dart';
import 'media_window_protocol.dart';
import '../../../l10n/app_localizations.dart';

/// Gửi một lời gọi IPC sang cửa sổ chính.
typedef MediaWindowCall =
    Future<Object?> Function(
      MediaWindowMethod method,
      Map<String, Object?> arguments,
    );

/// Hành động của trình xem trong cửa sổ ảnh riêng: mọi việc có tác dụng phụ
/// đều nhờ cửa sổ chính làm qua IPC.
///
/// Cửa sổ ảnh không có token, không gọi API, không có Riverpod của app — xem
/// research QĐ-2. Lớp này chỉ gói tham số, gắn `sessionId` và đổi lỗi IPC
/// thành ngoại lệ mà trình xem đã biết cách báo.
class RemoteMediaViewerActions extends ChangeNotifier
    implements MediaViewerActions {
  RemoteMediaViewerActions({
    required MediaViewerSession session,
    required MediaWindowCall call,
  }) : _session = session,
       _call = call,
       _reactions = session.reactions;

  final MediaViewerSession _session;
  final MediaWindowCall _call;
  MediaViewerReactionSnapshot _reactions;
  final _removed = StreamController<String>.broadcast();

  String get sessionId => _session.sessionId;

  /// Cửa sổ chính báo cảm xúc của hội thoại vừa đổi.
  void applyReactions(MediaViewerReactionSnapshot snapshot) {
    _reactions = snapshot;
    notifyListeners();
  }

  /// Cửa sổ chính báo các tin này không còn trong hội thoại.
  void removeItems(Iterable<String> messageIds) {
    messageIds.forEach(_removed.add);
  }

  @override
  MediaViewerCapabilities get capabilities => _session.capabilities;

  @override
  Listenable get reactionsChanged => this;

  @override
  ChatInteractionsState get reactionState =>
      ChatInteractionsState(messageReactions: _reactions.messageReactions);

  @override
  Stream<String> get removedMessageIds => _removed.stream;

  @override
  List<ReactionUser> reactionUsersOf(String messageId) =>
      _reactions.usersByMessage[messageId] ?? const [];

  @override
  Future<void> toggleReaction(String messageId, String emoji) => _invoke(
    MediaWindowMethod.toggleReaction,
    {MediaWindowArg.messageId: messageId, MediaWindowArg.emoji: emoji},
  );

  @override
  Future<void> deleteForMe(String messageId) => _invoke(
    MediaWindowMethod.deleteForMe,
    {MediaWindowArg.messageId: messageId},
  );

  @override
  Future<void> recall(String messageId) =>
      _invoke(MediaWindowMethod.recall, {MediaWindowArg.messageId: messageId});

  @override
  void share(MediaGalleryItem item) => unawaited(
    _invoke(MediaWindowMethod.share, {
      MediaWindowArg.messageId: item.messageId,
    }).catchError((_) => null),
  );

  @override
  void viewOriginalMessage(String messageId) => unawaited(
    _invoke(MediaWindowMethod.viewOriginalMessage, {
      MediaWindowArg.messageId: messageId,
    }).catchError((_) => null),
  );

  @override
  Future<MediaGalleryPage> loadPage(DateTime? before) async {
    final raw = await _invoke(MediaWindowMethod.loadPage, {
      MediaWindowArg.beforeMillis: before?.toUtc().millisecondsSinceEpoch,
    });
    return MediaWindowCodec.decodePage(raw);
  }

  @override
  Future<void> copyImage(BuildContext context, Attachment attachment) async {
    if (!attachment.isImage) return;
    try {
      final bytes = await _imageBytesOf(attachment);
      final copied = await copyImageToClipboard(bytes, mime: attachment.mime);
      if (!context.mounted) return;
      AppToast.show(
        context,
        copied
            ? AppLocalizations.of(context)!.imageCopied
            : AppLocalizations.of(context)!.imageCopyFailed,
      );
    } catch (e) {
      if (context.mounted) {
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.imageCopyFailedShort,
        );
      }
    }
  }

  /// Ảnh đang hiện gần như luôn đã nằm trong cache của cửa sổ này (khoá là
  /// URL, như `CachedNetworkImage` của trình xem). Không có thì xin cửa sổ
  /// chính link mới — link trong tin là presigned ngắn hạn, có thể đã chết.
  Future<Uint8List> _imageBytesOf(Attachment attachment) async {
    final cached = await CachedNetworkImageProvider.defaultCacheManager
        .getFileFromCache(attachment.url);
    if (cached != null) return cached.file.readAsBytes();

    final item = _session.items.firstWhere(
      (candidate) => candidate.attachment.url == attachment.url,
      orElse: () => MediaGalleryItem.standalone(attachment.url),
    );
    final fresh = await _invoke(MediaWindowMethod.freshUrl, {
      MediaWindowArg.messageId: item.messageId,
    });
    final response = await http.get(
      Uri.parse(fresh as String? ?? attachment.url),
    );
    if (response.statusCode != 200) {
      throw Exception('Mã lỗi HTTP: ${response.statusCode}');
    }
    return response.bodyBytes;
  }

  Future<Object?> _invoke(
    MediaWindowMethod method,
    Map<String, Object?> arguments,
  ) async {
    try {
      return await _call(method, {
        MediaWindowArg.sessionId: sessionId,
        ...arguments,
      });
    } on WindowChannelException catch (e) {
      throw _userFacingErrorOf(e);
    }
  }

  @override
  void dispose() {
    unawaited(_removed.close());
    super.dispose();
  }
}

/// Lỗi IPC → ngoại lệ mà `showErrorToast` đã biết cách xử lý.
///
/// Phiên cũ / tài khoản đã đổi thành [StaleSessionException] để toast im lặng;
/// lỗi hành động mang sẵn câu đã làm sạch ở cửa sổ chính. Cửa sổ chính không
/// trả lời được (đang tắt, chưa sẵn handler) thì báo lỗi chung.
Exception _userFacingErrorOf(WindowChannelException error) {
  switch (error.code) {
    case MediaWindowError.staleViewerSession:
    case MediaWindowError.staleAccount:
      return const StaleSessionException();
    case MediaWindowError.actionFailed:
      return SanitizedErrorMessage(error.message);
    default:
      return SanitizedErrorMessage(defaultErrorMessage);
  }
}
