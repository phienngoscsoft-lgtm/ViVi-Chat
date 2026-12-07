import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/user_facing_error.dart';
import '../../../core/router.dart';
import '../../../core/utils/diag_log.dart';
import '../../../data/api_client.dart';
import '../../../data/models/attachment.dart';
import '../../../services/auth_storage.dart';
import '../../profile/settings_state.dart';
import '../search/chat_search_state.dart';
import '../widgets/copy_image_action.dart';
import '../widgets/document_source.dart';
import '../widgets/in_app_media_viewer_actions.dart';
import '../widgets/media_gallery_models.dart';
import 'media_viewer_open_request.dart';
import 'media_viewer_session.dart';
import 'media_window_codec.dart';
import 'media_window_platform.dart';
import 'media_window_protocol.dart';

/// Đợi cửa sổ ảnh mới tạo báo sẵn sàng tối đa bấy lâu. Quá hạn thì coi như
/// tạo hỏng và rơi về trình xem lớp phủ (FR-011).
const _viewerWindowStartupTimeout = Duration(seconds: 10);

enum _WindowState { none, creating, ready }

/// Một phiên đang hiện ở cửa sổ ảnh: ảnh/video, hoặc một tài liệu.
class _ActiveSession {
  _ActiveSession.media(
    MediaViewerSession session,
    InAppMediaViewerActions this.actions,
    MediaViewerOpenRequest this.request,
  ) : sessionId = session.sessionId,
      showPayload = {
        MediaWindowArg.session: MediaWindowCodec.encodeSession(session),
      },
      document = null,
      itemsById = {for (final item in session.items) item.messageId: item};

  _ActiveSession.document(DocumentViewerSession session)
    : sessionId = session.sessionId,
      showPayload = {
        MediaWindowArg.document: MediaWindowCodec.encodeDocument(session),
      },
      document = session.attachment,
      actions = null,
      request = null,
      itemsById = {};

  final String sessionId;

  /// Nội dung gửi kèm `show`.
  final Map<String, Object?> showPayload;

  /// Chỉ phiên ảnh/video có: cảm xúc, xoá, thu hồi, nạp thêm…
  final InAppMediaViewerActions? actions;
  final MediaViewerOpenRequest? request;

  /// Chỉ phiên tài liệu có: tệp đang xem.
  final Attachment? document;

  /// Mọi mục đã gửi sang cửa sổ ảnh (kể cả trang nạp thêm) — để tra tệp đính
  /// kèm khi cửa sổ ảnh xin link mới theo `messageId`.
  final Map<String, MediaGalleryItem> itemsById;

  StreamSubscription<String>? removedSub;
}

/// Lần mở đang chờ cửa sổ ảnh khởi động xong.
class _PendingOpen {
  _PendingOpen(this.active);

  final _ActiveSession active;
  final completer = Completer<void>();
}

/// Phía cửa sổ chính của trình xem ảnh cửa sổ riêng (desktop).
///
/// Giữ **một** cửa sổ ảnh duy nhất: chưa có thì tạo, có rồi thì thay nội dung
/// và đưa lên trước. Mọi hành động cửa sổ ảnh xin (thả cảm xúc, xoá, thu hồi,
/// nạp thêm ảnh…) được thực thi ở đây bằng đúng [InAppMediaViewerActions] mà
/// lớp phủ trong app dùng — cửa sổ ảnh không có token và không gọi API.
class MediaViewerWindowHost {
  MediaViewerWindowHost({
    required ProviderContainer container,
    required MediaWindowPlatform platform,
  }) : _container = container,
       _platform = platform {
    unawaited(_platform.attachHandler(_handle));
    _windowsChangedSub = _platform.windowsChanged.listen(
      (_) => unawaited(_checkViewerWindowAlive()),
    );
  }

  final ProviderContainer _container;
  final MediaWindowPlatform _platform;
  StreamSubscription<void>? _windowsChangedSub;

  _WindowState _state = _WindowState.none;
  _PendingOpen? _pending;
  _ActiveSession? _active;
  int _sessionCounter = 0;
  bool _placedOnce = false;
  bool _disposed = false;

  /// Hiện [request] trong cửa sổ ảnh.
  ///
  /// Hoàn tất khi nội dung đã tới cửa sổ ảnh — hoặc khi một lần mở mới hơn đã
  /// thay chỗ nó (người dùng bấm liên tiếp: chỉ ảnh bấm sau cùng được hiện).
  /// Ném lỗi khi không tạo/không liên lạc được cửa sổ ảnh; nơi gọi rơi về
  /// trình xem lớp phủ.
  Future<void> open(MediaViewerOpenRequest request) async {
    if (_disposed) throw StateError('MediaViewerWindowHost đã bị huỷ');
    await _present(_activateMedia(request));
  }

  /// Hiện tài liệu [attachment] (PDF / văn bản / Office) trong cửa sổ ảnh —
  /// cùng một cửa sổ, thay nội dung đang hiện. Hoàn tất / ném lỗi như [open].
  Future<void> openDocument(Attachment attachment) async {
    if (_disposed) throw StateError('MediaViewerWindowHost đã bị huỷ');
    _releaseActive();
    final active = _ActiveSession.document(
      DocumentViewerSession(
        sessionId: _nextSessionId(),
        attachment: attachment,
      ),
    );
    _active = active;
    await _present(active);
  }

  Future<void> _present(_ActiveSession active) async {
    switch (_state) {
      case _WindowState.ready:
        await _send(active);
      case _WindowState.creating:
        _queue(active);
        await _pending!.completer.future;
      case _WindowState.none:
        _queue(active);
        final pending = _pending!;
        unawaited(_createViewerWindow());
        await pending.completer.future;
    }
  }

  /// Cửa sổ chính vừa bị ẩn xuống khay — cửa sổ ảnh ẩn theo.
  Future<void> hideWithMainWindow() async {
    if (_state != _WindowState.ready || _active == null) return;
    _releaseActive();
    await _invokeQuietly(MediaWindowMethod.hide, const {});
  }

  /// Tin [messageId] vừa bị thu hồi ở nơi khác — gỡ khỏi cửa sổ ảnh nếu đang
  /// hiện.
  void dropItem(String messageId) {
    final active = _active;
    if (active == null || !active.itemsById.containsKey(messageId)) return;
    unawaited(_pushRemoved(active, [messageId]));
  }

  /// Huỷ hẳn cửa sổ ảnh — phiên đăng nhập kết thúc (FR-009).
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.completer.isCompleted) {
      pending.completer.completeError(StateError('Phiên đăng nhập đã đổi'));
    }
    _releaseActive();
    await _windowsChangedSub?.cancel();
    if (_state == _WindowState.ready) {
      await _invokeQuietly(MediaWindowMethod.dispose, const {});
    }
    _state = _WindowState.none;
    _platform.detachHandler(_handle);
  }

  // ---------------------------------------------------------------------------
  // Vòng đời cửa sổ ảnh
  // ---------------------------------------------------------------------------

  String _nextSessionId() => 'viewer-${++_sessionCounter}';

  _ActiveSession _activateMedia(MediaViewerOpenRequest request) {
    _releaseActive();
    final actions = InAppMediaViewerActions(
      container: _container,
      reactions: request.reactions,
      loadPage: request.loadPage,
      onViewOriginalMessage: request.peerId == null
          ? null
          : (messageId) => _jumpToMessage(request, messageId),
    );
    final session = MediaViewerSession(
      sessionId: _nextSessionId(),
      items: request.items,
      initialIndex: request.initialIndex,
      headerTitle: request.headerTitle,
      capabilities: actions.capabilities,
      reactions: _reactionSnapshotOf(actions),
    );
    final active = _ActiveSession.media(session, actions, request);
    actions.addListener(() => unawaited(_pushReactions(active)));
    active.removedSub = actions.removedMessageIds.listen(
      (messageId) => unawaited(_pushRemoved(active, [messageId])),
    );
    _active = active;
    return active;
  }

  void _releaseActive() {
    final active = _active;
    if (active == null) return;
    _active = null;
    unawaited(active.removedSub?.cancel());
    active.actions?.dispose();
  }

  void _queue(_ActiveSession active) {
    final superseded = _pending;
    _pending = _PendingOpen(active);
    // Lần mở trước chưa kịp hiện đã bị thay — với nó thế là xong, không lỗi.
    if (superseded != null && !superseded.completer.isCompleted) {
      superseded.completer.complete();
    }
  }

  Future<void> _createViewerWindow() async {
    _state = _WindowState.creating;
    try {
      await _platform.createViewerWindow();
    } catch (e) {
      DiagLog.log('[MEDIA-WINDOW] tạo cửa sổ ảnh lỗi: $e');
      _failPending(e);
      return;
    }
    // Cửa sổ báo `ready` qua kênh; không tới kịp thì coi như hỏng.
    final pending = _pending;
    await Future<void>.delayed(_viewerWindowStartupTimeout);
    if (_state == _WindowState.creating && identical(_pending, pending)) {
      DiagLog.log('[MEDIA-WINDOW] cửa sổ ảnh không báo sẵn sàng');
      _failPending(TimeoutException('Cửa sổ ảnh không khởi động được'));
    }
  }

  void _failPending(Object error) {
    _state = _WindowState.none;
    _releaseActive();
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.completer.isCompleted) {
      pending.completer.completeError(error);
    }
  }

  Future<void> _onViewerReady() async {
    _state = _WindowState.ready;
    final pending = _pending;
    _pending = null;
    if (pending == null) return;
    try {
      await _send(pending.active);
      if (!pending.completer.isCompleted) pending.completer.complete();
    } catch (e) {
      if (!pending.completer.isCompleted) pending.completer.completeError(e);
    }
  }

  Future<void> _send(_ActiveSession active) async {
    // Giữa lúc chờ, một lần mở mới hơn đã thay phiên này — bỏ.
    if (!identical(_active, active)) return;
    final arguments = <String, Object?>{
      ...active.showPayload,
      MediaWindowArg.locale: _container.read(appSettingsProvider).language,
    };
    if (!_placedOnce) {
      final bounds = await _platform.mainWindowBounds();
      arguments[MediaWindowArg.anchorBounds] = {
        'x': bounds.left,
        'y': bounds.top,
        'width': bounds.width,
        'height': bounds.height,
      };
    }
    try {
      await _platform.invoke(MediaWindowMethod.show, arguments);
      _placedOnce = true;
    } catch (e) {
      // Cửa sổ ảnh đã chết (hệ điều hành đóng, crash) — lần mở sau tạo lại.
      DiagLog.log('[MEDIA-WINDOW] gửi phiên sang cửa sổ ảnh lỗi: $e');
      _state = _WindowState.none;
      _placedOnce = false;
      _releaseActive();
      rethrow;
    }
  }

  Future<void> _checkViewerWindowAlive() async {
    if (_state != _WindowState.ready) return;
    if (await _platform.isViewerWindowAlive()) return;
    _state = _WindowState.none;
    _placedOnce = false;
    _releaseActive();
  }

  Future<void> _invokeQuietly(
    MediaWindowMethod method,
    Map<String, Object?> arguments,
  ) async {
    try {
      await _platform.invoke(method, arguments);
    } catch (e) {
      DiagLog.log('[MEDIA-WINDOW] ${method.name} lỗi: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Đồng bộ sang cửa sổ ảnh
  // ---------------------------------------------------------------------------

  MediaViewerReactionSnapshot _reactionSnapshotOf(
    InAppMediaViewerActions actions,
  ) {
    if (!actions.capabilities.canReact) {
      return MediaViewerReactionSnapshot.empty;
    }
    final reactions = actions.reactionState.messageReactions;
    return MediaViewerReactionSnapshot(
      messageReactions: reactions,
      usersByMessage: {
        for (final messageId in reactions.keys)
          messageId: actions.reactionUsersOf(messageId),
      },
    );
  }

  Future<void> _pushReactions(_ActiveSession active) async {
    if (!identical(_active, active) || _state != _WindowState.ready) return;
    await _invokeQuietly(MediaWindowMethod.reactionsChanged, {
      MediaWindowArg.sessionId: active.sessionId,
      MediaWindowArg.messageReactions: MediaWindowCodec.encodeReactions(
        _reactionSnapshotOf(_mediaActionsOf(active)),
      ),
    });
  }

  Future<void> _pushRemoved(_ActiveSession active, List<String> ids) async {
    if (!identical(_active, active) || _state != _WindowState.ready) return;
    await _invokeQuietly(MediaWindowMethod.itemsRemoved, {
      MediaWindowArg.sessionId: active.sessionId,
      MediaWindowArg.messageIds: ids,
    });
  }

  // ---------------------------------------------------------------------------
  // Lời gọi từ cửa sổ ảnh
  // ---------------------------------------------------------------------------

  Future<Object?> _handle(
    MediaWindowMethod method,
    Map<Object?, Object?> arguments,
  ) async {
    switch (method) {
      case MediaWindowMethod.ready:
        await _onViewerReady();
        return null;
      case MediaWindowMethod.closedByUser:
        if (_active?.sessionId == arguments[MediaWindowArg.sessionId]) {
          _releaseActive();
        }
        // Cửa sổ ảnh đợi bước này xong mới ẩn: đóng ảnh là quay về khung chat,
        // không phải về app nào đó đang nằm sau (macOS).
        await _platform.focusMainWindowIfShown();
        return null;
      default:
        return _runAction(method, _activeFor(arguments), arguments);
    }
  }

  /// Phiên mà cửa sổ ảnh đang nhắc tới — lỗi nếu đó là phiên đã bị thay.
  _ActiveSession _activeFor(Map<Object?, Object?> arguments) {
    final active = _active;
    if (active == null ||
        active.sessionId != arguments[MediaWindowArg.sessionId]) {
      throw PlatformException(code: MediaWindowError.staleViewerSession);
    }
    return active;
  }

  Future<Object?> _runAction(
    MediaWindowMethod method,
    _ActiveSession active,
    Map<Object?, Object?> arguments,
  ) async {
    final messageId = arguments[MediaWindowArg.messageId] as String?;
    try {
      switch (method) {
        case MediaWindowMethod.loadPage:
          return await _loadPage(active, arguments);
        case MediaWindowMethod.toggleReaction:
          await _mediaActionsOf(active).toggleReaction(
            messageId!,
            arguments[MediaWindowArg.emoji] as String,
          );
        case MediaWindowMethod.deleteForMe:
          await _mediaActionsOf(active).deleteForMe(messageId!);
        case MediaWindowMethod.recall:
          await _mediaActionsOf(active).recall(messageId!);
        case MediaWindowMethod.freshUrl:
          final document = active.document;
          if (document != null) return await _freshDocumentUrl(document);
          final item = active.itemsById[messageId];
          if (item == null) return null;
          return await freshAttachmentUrl(_container, item.attachment);
        case MediaWindowMethod.share:
          final item = active.itemsById[messageId];
          if (item == null) return null;
          await _platform.bringMainWindowToFront();
          _mediaActionsOf(active).share(item);
        case MediaWindowMethod.viewOriginalMessage:
          _mediaActionsOf(active).viewOriginalMessage(messageId!);
        default:
          throw MissingPluginException('Không xử lý ${method.name}');
      }
      return null;
    } on StaleSessionException {
      throw PlatformException(code: MediaWindowError.staleAccount);
    } on PlatformException {
      rethrow;
    } catch (e) {
      DiagLog.log('[MEDIA-WINDOW] ${method.name} lỗi: $e');
      throw PlatformException(
        code: MediaWindowError.actionFailed,
        message: friendlyErrorMessage(e),
      );
    }
  }

  /// Hành động chỉ phiên ảnh/video có. Phiên tài liệu mà xin thì là lỗi của
  /// cửa sổ ảnh — trả `ACTION_FAILED` như mọi hành động hỏng khác.
  InAppMediaViewerActions _mediaActionsOf(_ActiveSession active) =>
      active.actions ??
      (throw MissingPluginException('Phiên tài liệu không có hành động này'));

  /// Link mới cho tài liệu đang xem. Mất quyền (403) phải tới được trình xem
  /// để nó hiện "không có quyền"; lỗi khác thành `ACTION_FAILED` và trình xem
  /// dùng lại link cũ — như trình xem tài liệu trong app.
  Future<String> _freshDocumentUrl(Attachment document) async {
    try {
      return await InAppDocumentSource(_container, document).freshUrl();
    } on ApiException catch (e) {
      if (e.status == 403) {
        throw PlatformException(code: MediaWindowError.accessDenied);
      }
      rethrow;
    }
  }

  Future<Object?> _loadPage(
    _ActiveSession active,
    Map<Object?, Object?> arguments,
  ) async {
    final beforeMillis = arguments[MediaWindowArg.beforeMillis] as int?;
    final page = await _mediaActionsOf(active).loadPage(
      beforeMillis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(beforeMillis, isUtc: true),
    );
    for (final item in page.items) {
      active.itemsById[item.messageId] = item;
    }
    return MediaWindowCodec.encodePage(page);
  }

  /// "Xem tin nhắn gốc": dùng cơ chế nhảy tới tin của Bookmarks / tin ghim —
  /// `ChatScreen` nhận yêu cầu cả khi nó chưa mount, nên đúng kể cả khi người
  /// dùng đã chuyển sang hội thoại khác trong lúc cửa sổ ảnh mở.
  void _jumpToMessage(MediaViewerOpenRequest request, String messageId) {
    final peerId = request.peerId!;
    unawaited(_platform.bringMainWindowToFront());
    _container.read(highlightedMessageIdProvider.notifier).state =
        MessageHighlight(messageId: messageId, peerId: peerId);
    _container
        .read(routerProvider)
        .go('/chat/$peerId', extra: request.headerTitle);
  }
}

/// Host của cửa sổ ảnh cho tài khoản đang đăng nhập.
///
/// Watch [currentAccountIdProvider]: đổi tài khoản / đăng xuất là host cũ bị
/// huỷ và kéo theo cửa sổ ảnh — ảnh của người trước không nằm lại trên màn
/// hình người sau (FR-009).
final mediaViewerWindowHostProvider = Provider<MediaViewerWindowHost>((ref) {
  ref.watch(currentAccountIdProvider);
  final host = MediaViewerWindowHost(
    container: ref.container,
    platform: DesktopMediaWindowPlatform.instance,
  );
  ref.onDispose(() => unawaited(host.dispose()));
  return host;
});

/// Trình xem có mở bằng cửa sổ riêng trên nền tảng này không.
bool get supportsMediaViewerWindow =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux);
