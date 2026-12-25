import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:chewie/chewie.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../services/file_downloader.dart';
import '../../../services/image_clipboard.dart';
import 'avatar_with_presence.dart';
import 'in_app_media_viewer_actions.dart';
import 'media_gallery_models.dart';
import 'media_viewer_actions.dart';
import 'media_viewer_drag_recognizers.dart';
import 'media_viewer_menu.dart';
import 'reaction_quick_action.dart';
import 'reaction_users_sheet.dart';
import 'reactions_badge.dart';
import 'video_poster.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

export 'media_gallery_models.dart';

/// Mức phóng không vượt ngưỡng này coi như cỡ gốc (chừa sai số làm tròn ma trận).
const double _zoomedInScaleThreshold = 1.01;

bool _isZoomedIn(TransformationController transform) =>
    transform.value.getMaxScaleOnAxis() > _zoomedInScaleThreshold;

/// Trình xem ảnh fullscreen kiểu Zalo PC.
///
/// Hai chế độ:
/// - Single: `MediaViewer.open(context, url)` — chỉ xem 1 ảnh, không sidebar.
/// - Gallery: `MediaViewer.openGallery(context, items: …)` — swipe trái/phải
///   giữa nhiều ảnh, sidebar phải hiện thumbnail group theo ngày, header hiện
///   tên người gửi, footer hiện avatar/tên/timestamp.
class MediaViewer extends StatefulWidget {
  const MediaViewer({
    super.key,
    required this.items,
    required this.initialIndex,
    required this.actions,
    required this.presentation,
    required this.onClose,
    this.headerTitle,
  });

  final List<MediaGalleryItem> items;
  final int initialIndex;
  final String? headerTitle;
  final MediaViewerActions actions;
  final MediaViewerPresentation presentation;

  /// Đóng trình xem: lớp phủ thì pop route, cửa sổ riêng thì ẩn cửa sổ.
  final VoidCallback onClose;

  /// Single-image entry — dùng cho video placeholder hoặc khi chưa có gallery
  /// context. Không render sidebar/footer.
  static Future<void> open(BuildContext context, String url) => openGallery(
    context,
    items: [MediaGalleryItem.standalone(url)],
    initialIndex: 0,
  );

  /// Gallery entry dưới dạng lớp phủ trong app — sidebar + footer đầy đủ.
  ///
  /// [reactions] bỏ trống (vd mở từ kho lưu trữ) thì chỉ xem. [loadPage] bỏ
  /// trống thì gallery chỉ có [items]. [onViewOriginalMessage] bỏ trống thì
  /// menu không có "Xem tin nhắn gốc": ở đó không có khung chat nào để nhảy về.
  static Future<void> openGallery(
    BuildContext context, {
    required List<MediaGalleryItem> items,
    required int initialIndex,
    String? headerTitle,
    MediaViewerReactions? reactions,
    MediaGalleryPageLoader? loadPage,
    ValueChanged<String>? onViewOriginalMessage,
  }) {
    final actions = InAppMediaViewerActions(
      container: ProviderScope.containerOf(context, listen: false),
      reactions: reactions,
      loadPage: loadPage,
      onViewOriginalMessage: onViewOriginalMessage,
    );
    final navigator = Navigator.of(context, rootNavigator: true);
    return navigator
        .push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (routeContext) => MediaViewer(
              items: items,
              initialIndex: initialIndex,
              headerTitle: headerTitle,
              actions: actions,
              presentation: MediaViewerPresentation.overlay,
              onClose: () => Navigator.of(routeContext).maybePop(),
            ),
          ),
        )
        .whenComplete(actions.dispose);
  }

  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<MediaViewer>
    with SingleTickerProviderStateMixin {
  late final PageController _pageCtrl;
  late int _index;
  bool _sidebarOpen = true;
  bool _sidebarInitialized = false;

  // Drag to dismiss state
  late final AnimationController _resetAnimCtrl;
  double _dragOffset = 0.0;
  double _dragStartOffset = 0.0;

  // Rotation tính theo từng ảnh (key = messageId) để khi swipe qua lại không mất.
  final Map<String, int> _rotationQuarters = {};
  // Scale state cho nút zoom in/out: dùng TransformationController.
  final Map<String, TransformationController> _transformCtrls = {};

  // Cú kéo lướt trang đang diễn ra — do SingleFingerHorizontalDragRecognizer
  // điều khiển thay cho recognizer riêng của PageView.
  ScrollHoldController? _pageHold;
  Drag? _pageDrag;

  static const double _sidebarWidth = 160;

  /// Còn cách cuối danh sách bấy nhiêu ảnh thì xin trước trang kế — người xem
  /// lướt tới nơi là đã có ảnh, không phải đợi.
  static const int _prefetchDistance = 5;

  /// Ảnh đang có trong gallery, mới → cũ. Khởi tạo từ phần lịch sử khung chat
  /// đã tải (hiện được ngay) rồi bồi thêm từ kho phương tiện của hội thoại.
  late final List<MediaGalleryItem> _items;
  late final Set<String> _knownMessageIds;
  DateTime? _nextBefore;
  bool _loadingPage = false;
  bool _exhausted = false;

  /// Tin bị gỡ khỏi hội thoại từ nơi khác trong lúc đang xem.
  StreamSubscription<String>? _removedSub;

  bool get _isGallery => _items.length > 1;

  MediaGalleryItem get _current => _items[_index];

  bool get _currentImageZoomedIn {
    final transform = _transformCtrls[_current.messageId];
    return transform != null && _isZoomedIn(transform);
  }

  /// Ảnh đang phóng to thì kéo 1 ngón là để xem các phần của ảnh, không lướt.
  bool _canSwipePages() => _isGallery && !_currentImageZoomedIn;

  bool _canDragToDismiss() => !_currentImageZoomedIn;

  @override
  void initState() {
    super.initState();
    _items = [...widget.items];
    _knownMessageIds = {for (final item in _items) item.messageId};
    _exhausted = !widget.actions.capabilities.canLoadMore;
    _index = widget.initialIndex.clamp(0, _items.length - 1);
    _pageCtrl = PageController(initialPage: _index);
    _removedSub = widget.actions.removedMessageIds.listen(_dropItem);
    if (!_exhausted) {
      // Trang đầu xin ngay khi mở: sidebar phải đủ ảnh của hội thoại chứ không
      // chỉ những ảnh tình cờ nằm trong phần lịch sử khung chat đang giữ.
      unawaited(_loadNextPage());
    }

    _resetAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _resetAnimCtrl.addListener(() {
      setState(() {
        _dragOffset = _dragStartOffset * (1.0 - _resetAnimCtrl.value);
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_sidebarInitialized) {
      // Kiểu Viber: trình xem không có dải ảnh nhỏ bên cạnh — mặc định đóng,
      // vẫn mở được bằng nút trên thanh đầu.
      _sidebarOpen = false;
      _sidebarInitialized = true;
    }
  }

  /// Viber: mũi tên chuyển ảnh tự ẩn sau 1 giây chuột đứng yên, rê chuột là
  /// hiện lại.
  static const Duration _arrowsHideDelay = Duration(seconds: 1);
  Timer? _arrowsHideTimer;
  bool _arrowsVisible = true;

  void _revealArrows() {
    _arrowsHideTimer?.cancel();
    _arrowsHideTimer = Timer(_arrowsHideDelay, () {
      if (mounted) setState(() => _arrowsVisible = false);
    });
    if (!_arrowsVisible) setState(() => _arrowsVisible = true);
  }

  Widget _fadingArrow(Widget arrow) => AnimatedOpacity(
    opacity: _arrowsVisible ? 1 : 0,
    duration: const Duration(milliseconds: 200),
    child: IgnorePointer(ignoring: !_arrowsVisible, child: arrow),
  );

  @override
  void dispose() {
    _arrowsHideTimer?.cancel();
    unawaited(_removedSub?.cancel());
    _pageCtrl.dispose();
    _resetAnimCtrl.dispose();
    for (final c in _transformCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TransformationController _ctrlFor(String key) =>
      _transformCtrls.putIfAbsent(key, TransformationController.new);

  void _goTo(int target) {
    if (target < 0 || target >= _items.length) return;
    _pageCtrl.animateToPage(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  /// Xin trang ảnh kế tiếp (cũ hơn) của hội thoại rồi trộn vào gallery.
  ///
  /// Lỗi mạng chỉ dừng việc bồi thêm — người dùng vẫn xem được những ảnh đã có,
  /// nên không cần báo lỗi chen ngang lúc đang xem.
  Future<void> _loadNextPage() async {
    if (_loadingPage || _exhausted) return;
    _loadingPage = true;
    try {
      final page = await widget.actions.loadPage(_nextBefore);
      if (!mounted) return;
      _nextBefore = page.nextBefore;
      _exhausted = page.nextBefore == null;
      _mergeKeepingCurrent(page.items);
    } catch (_) {
      _exhausted = true;
    } finally {
      _loadingPage = false;
    }
    if (mounted) _prefetchIfNearEnd();
  }

  /// Trộn ảnh mới vào danh sách, giữ nguyên ảnh người dùng đang xem.
  ///
  /// Ảnh xen vào có thể nằm TRƯỚC ảnh hiện tại (trang kho trả cả ảnh mới hơn
  /// phần lịch sử đã tải), nên phải bám theo `messageId` để tính lại chỉ số —
  /// bám theo số thứ tự thì màn hình tự nhảy sang ảnh khác.
  void _mergeKeepingCurrent(List<MediaGalleryItem> incoming) {
    final fresh = incoming
        .where((item) => _knownMessageIds.add(item.messageId))
        .toList();
    if (fresh.isEmpty) return;

    final currentId = _current.messageId;
    setState(() {
      _items
        ..addAll(fresh)
        ..sort((a, b) => b.ts.compareTo(a.ts));
      final moved = _items.indexWhere((item) => item.messageId == currentId);
      if (moved >= 0 && moved != _index) {
        _index = moved;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageCtrl.hasClients) _pageCtrl.jumpToPage(_index);
        });
      }
    });
  }

  void _prefetchIfNearEnd() {
    if (_index >= _items.length - _prefetchDistance) {
      unawaited(_loadNextPage());
    }
  }

  void _rotateCw() {
    setState(() {
      final key = _current.messageId;
      _rotationQuarters[key] = ((_rotationQuarters[key] ?? 0) + 1) % 4;
    });
  }

  void _zoom(double factor) {
    final ctrl = _ctrlFor(_current.messageId);
    final current = ctrl.value.getMaxScaleOnAxis();
    final target = (current * factor).clamp(1.0, 6.0);
    final m = Matrix4.identity()..scaleByDouble(target, target, target, 1);
    ctrl.value = m;
  }

  Future<void> _download() async {
    final att = _current.attachment;
    await downloadFile(att.url, filename: att.name, context: context);
  }

  Future<void> _copyImage() async {
    await widget.actions.copyImage(context, _current.attachment);
  }

  /// Menu chuột phải / nhấn giữ trên ảnh đang xem — cùng bộ hành động với menu
  /// của bong bóng tin, rút gọn còn những gì có nghĩa khi xem toàn màn hình.
  Future<void> _showImageMenu(Offset globalPosition) async {
    final item = _current;
    if (item.isUnsent) return;
    final action = await showMediaViewerMenu(
      context,
      globalPosition: globalPosition,
      canCopyImage: item.attachment.isImage && supportsImageClipboard,
      // Ảnh tổng hợp của chế độ single không có tin nhắn nào để nhảy về.
      canViewOriginalMessage:
          widget.actions.capabilities.canViewOriginalMessage &&
          item.senderId.isNotEmpty,
      canDelete: widget.actions.capabilities.canDelete,
      canRecall: _canRecall(item),
    );
    if (action == null || !mounted) return;

    switch (action) {
      case MediaViewerMenuAction.copyImage:
        await _copyImage();
      case MediaViewerMenuAction.share:
        _share();
      case MediaViewerMenuAction.viewOriginalMessage:
        widget.onClose();
        widget.actions.viewOriginalMessage(item.messageId);
      case MediaViewerMenuAction.download:
        await _download();
      case MediaViewerMenuAction.deleteForMe:
        await _deleteForMe(item);
      case MediaViewerMenuAction.recall:
        await _recall(item);
    }
  }

  /// Thu hồi chỉ dành cho ảnh của chính mình và trong 24 giờ đầu — cùng ràng
  /// buộc backend áp cho `POST /api/messages/{id}/recall`.
  bool _canRecall(MediaGalleryItem item) {
    final capabilities = widget.actions.capabilities;
    if (!capabilities.canReact || item.senderId != capabilities.myUserId) {
      return false;
    }
    return DateTime.now().difference(item.ts).inHours < 24;
  }

  Future<void> _deleteForMe(MediaGalleryItem item) async {
    if (!widget.actions.capabilities.canDelete) return;
    try {
      await widget.actions.deleteForMe(item.messageId);
      if (!mounted) return;
      AppToast.show(context, AppLocalizations.of(context)!.deletedForYouToast);
      _dropItem(item.messageId);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.deleteFailed,
        );
    }
  }

  Future<void> _recall(MediaGalleryItem item) async {
    if (!_canRecall(item)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.recallSelectedConfirmTitle),
        content: Text(AppLocalizations.of(context)!.recallImageConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(
              AppLocalizations.of(context)!.recallSelectedConfirmAction,
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.actions.recall(item.messageId);
      if (!mounted) return;
      _dropItem(item.messageId);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.recallFailed,
        );
    }
  }

  /// Gỡ ảnh vừa bị xoá/thu hồi khỏi gallery: nó không còn trong hội thoại nên
  /// cũng không được nằm lại trong trình xem. Hết ảnh thì đóng viewer.
  void _dropItem(String messageId) {
    final removedIndex = _items.indexWhere((e) => e.messageId == messageId);
    if (removedIndex < 0) return;

    if (_items.length == 1) {
      widget.onClose();
      return;
    }

    setState(() {
      _items.removeAt(removedIndex);
      _knownMessageIds.remove(messageId);
      _transformCtrls.remove(messageId)?.dispose();
      _rotationQuarters.remove(messageId);
      _index = _index.clamp(0, _items.length - 1);
    });
    // PageView giữ trang cũ theo chỉ số; nhảy thẳng để trang đang hiện khớp
    // với ảnh vừa dồn lên chỗ trống.
    _pageCtrl.jumpToPage(_index);
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: _current.attachment.url));
    if (!mounted) return;
    AppToast.show(context, AppLocalizations.of(context)!.toastLinkCopied);
  }

  /// Chia sẻ ảnh/video đang xem tới hội thoại khác qua màn hình Forward.
  void _share() => widget.actions.share(_current);

  // Năm hàm _onPageDrag* làm đúng việc Scrollable vẫn làm với recognizer kéo
  // của nó: giữ trang khi chạm, kéo theo ngón, thả thì để physics bắt trang.
  void _onPageDragDown(DragDownDetails details) {
    if (!_pageCtrl.hasClients) return;
    _pageHold = _pageCtrl.position.hold(() => _pageHold = null);
  }

  void _onPageDragStart(DragStartDetails details) {
    if (!_pageCtrl.hasClients) return;
    _pageDrag = _pageCtrl.position.drag(details, () => _pageDrag = null);
    // Hoạt động kéo đã thay chỗ hoạt động giữ; huỷ cái giữ cũ lúc này sẽ ngắt
    // ngang cú kéo.
    _pageHold = null;
  }

  void _onPageDragUpdate(DragUpdateDetails details) =>
      _pageDrag?.update(details);

  void _onPageDragEnd(DragEndDetails details) => _pageDrag?.end(details);

  void _onPageDragCancel() {
    _pageHold?.cancel();
    _pageDrag?.cancel();
  }

  /// Lướt trang và vuốt-để-đóng dùng recognizer riêng thay cho của PageView /
  /// GestureDetector — lý do ở `media_viewer_drag_recognizers.dart`.
  Map<Type, GestureRecognizerFactory> _swipeGestures(BuildContext context) {
    final scrollBehavior = ScrollConfiguration.of(context);
    // Thông số fling lấy từ physics nền tảng như Scrollable vẫn làm, để cảm
    // giác lướt không đổi so với PageView tự kéo.
    final platformPhysics = scrollBehavior.getScrollPhysics(context);
    final gestureSettings = MediaQuery.maybeGestureSettingsOf(context);
    return {
      SingleFingerHorizontalDragRecognizer:
          GestureRecognizerFactoryWithHandlers<
            SingleFingerHorizontalDragRecognizer
          >(
            () => SingleFingerHorizontalDragRecognizer(
              canStart: _canSwipePages,
              supportedDevices: scrollBehavior.dragDevices,
            ),
            (recognizer) => recognizer
              ..onDown = _onPageDragDown
              ..onStart = _onPageDragStart
              ..onUpdate = _onPageDragUpdate
              ..onEnd = _onPageDragEnd
              ..onCancel = _onPageDragCancel
              ..minFlingDistance = platformPhysics.minFlingDistance
              ..minFlingVelocity = platformPhysics.minFlingVelocity
              ..maxFlingVelocity = platformPhysics.maxFlingVelocity
              ..velocityTrackerBuilder = scrollBehavior.velocityTrackerBuilder(
                context,
              )
              ..multitouchDragStrategy = scrollBehavior
                  .getMultitouchDragStrategy(context)
              ..gestureSettings = gestureSettings
              ..supportedDevices = scrollBehavior.dragDevices,
          ),
      if (widget.presentation.dragsToDismiss)
        SingleFingerVerticalDragRecognizer:
            GestureRecognizerFactoryWithHandlers<
              SingleFingerVerticalDragRecognizer
            >(
              () => SingleFingerVerticalDragRecognizer(
                canStart: _canDragToDismiss,
              ),
              (recognizer) => recognizer
                ..onStart = _onVerticalDragStart
                ..onUpdate = _onVerticalDragUpdate
                ..onEnd = _onVerticalDragEnd
                ..gestureSettings = gestureSettings,
            ),
    };
  }

  void _onVerticalDragStart(DragStartDetails details) {
    if (_resetAnimCtrl.isAnimating) {
      _resetAnimCtrl.stop();
    }
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    setState(() {
      _dragOffset += details.delta.dy;
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_dragOffset.abs() > 100) {
      widget.onClose();
    } else {
      _dragStartOffset = _dragOffset;
      _resetAnimCtrl.forward(from: 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (_isGallery && _index < _items.length - 1) {
            _goTo(_index + 1); // Xem ảnh cũ hơn (quá khứ)
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (_isGallery && _index > 0) {
            _goTo(_index - 1); // Xem ảnh mới hơn (tương lai)
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          // Viber: nền đen 95%.
          backgroundColor: Colors.black.withValues(
            alpha: 0.95 * (1.0 - (_dragOffset.abs() / 400.0)).clamp(0.0, 1.0),
          ),
          body: Transform.translate(
            offset: Offset(0, _dragOffset),
            child: SafeArea(
              child: Column(
                children: [
                  _Header(
                    title: widget.headerTitle ?? _current.senderName,
                    onClose: widget.presentation.showsCloseButton
                        ? widget.onClose
                        : null,
                    onToggleSidebar: _isGallery
                        ? () => setState(() => _sidebarOpen = !_sidebarOpen)
                        : null,
                    sidebarOpen: _sidebarOpen,
                    // Footer (có nút tải về) chỉ hiện khi có context người gửi.
                    // Chế độ single (senderId rỗng) không có footer → đưa nút
                    // "Tải về máy" lên header để luôn tải được (Feature 019).
                    onDownload: _current.senderId.isEmpty && !_current.isUnsent
                        ? _download
                        : null,
                    // Chế độ single không có footer → nút copy ảnh lên header.
                    onCopyImage:
                        _current.senderId.isEmpty &&
                            !_current.isUnsent &&
                            _current.attachment.isImage &&
                            supportsImageClipboard
                        ? _copyImage
                        : null,
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(child: _buildStage()),
                        if (_isGallery &&
                            _sidebarOpen &&
                            !usesMobileUi(context))
                          _Sidebar(
                            width: _sidebarWidth,
                            items: _items,
                            currentIndex: _index,
                            onTap: _goTo,
                            onPrev: _index > 0 ? () => _goTo(_index - 1) : null,
                            onNext: _index < _items.length - 1
                                ? () => _goTo(_index + 1)
                                : null,
                            // Cuộn tới cuối danh sách là tín hiệu người dùng
                            // đang tìm ảnh cũ hơn → xin thêm trang.
                            onReachEnd: _loadNextPage,
                            loadingMore: _loadingPage,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStage() {
    return MouseRegion(
      onHover: (_) => _revealArrows(),
      child: Stack(
        children: [
          // Khu vực ảnh: PageView cho swipe (khi gallery), InteractiveViewer cho zoom/pan.
          // GestureDetector(opaque) bao ngoài để tap vào ảnh hoặc vùng nền đen
          // đều đóng viewer (giống Zalo). InteractiveViewer chỉ dùng scale/pan
          // recognizer nên tap đơn lẻ vẫn fall-through tới detector này. Header /
          // sidebar / footer nằm ở layer khác nên không bị ảnh hưởng.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.presentation.closesOnBackgroundTap
                  ? widget.onClose
                  : null,
              onSecondaryTapDown: (details) =>
                  unawaited(_showImageMenu(details.globalPosition)),
              onLongPressStart: (details) =>
                  unawaited(_showImageMenu(details.globalPosition)),
              child: RawGestureDetector(
                gestures: _swipeGestures(context),
                child: PageView.builder(
                  controller: _pageCtrl,
                  // PageView không tự nhận kéo: recognizer của nó giành mất cú
                  // chụm zoom. Lướt trang do _swipeGestures điều khiển.
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (i) {
                    setState(() => _index = i);
                    _prefetchIfNearEnd();
                  },
                  itemCount: _items.length,
                  itemBuilder: (_, i) {
                    final item = _items[i];
                    if (item.attachment.mime.startsWith('video/')) {
                      return _VideoStage(item: item, isVisible: _index == i);
                    }
                    return _ImageStage(
                      item: item,
                      rotationQuarters: _rotationQuarters[item.messageId] ?? 0,
                      transform: _ctrlFor(item.messageId),
                    );
                  },
                ),
              ),
            ),
          ),
          // Mũi tên trái/phải (chỉ gallery, lớn để dễ click trên desktop).
          if (_isGallery &&
              _index < _items.length - 1 &&
              !usesMobileUi(context))
            Positioned(
              left: 12,
              top: 0,
              bottom: 0,
              child: Center(
                child: _fadingArrow(
                  _NavArrow(
                    icon: AppIcons.previous,
                    onTap: () => _goTo(_index + 1), // Xem ảnh cũ hơn (quá khứ)
                  ),
                ),
              ),
            ),
          if (_isGallery && _index > 0 && !usesMobileUi(context))
            Positioned(
              right: 12,
              top: 0,
              bottom: 0,
              child: Center(
                child: _fadingArrow(
                  _NavArrow(
                    icon: AppIcons.next,
                    onTap: () =>
                        _goTo(_index - 1), // Xem ảnh mới hơn (tương lai)
                  ),
                ),
              ),
            ),
          // Footer overlay: avatar + tên + timestamp + toolbar.
          if (_current.senderId.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _Footer(
                item: _current,
                reactions: widget.actions.capabilities.canReact
                    ? widget.actions
                    : null,
                onShare: _share,
                // Video và tệp không đặt được lên clipboard dưới dạng ảnh; Linux
                // desktop thì không đặt được ảnh nào (xem supportsImageClipboard).
                onCopyImage:
                    _current.attachment.isImage && supportsImageClipboard
                    ? _copyImage
                    : null,
                onCopyLink: _copyLink,
                onDownload: _download,
                onRotate: _rotateCw,
                onZoomIn: () => _zoom(1.4),
                onZoomOut: () => _zoom(1 / 1.4),
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.onClose,
    required this.onToggleSidebar,
    required this.sidebarOpen,
    this.onDownload,
    this.onCopyImage,
  });

  final String title;

  /// Null khi trình xem nằm trong cửa sổ riêng — ở đó đóng bằng nút X của
  /// cửa sổ.
  final VoidCallback? onClose;
  final VoidCallback? onToggleSidebar;
  final bool sidebarOpen;

  /// Nút "Tải về máy" trên header — chỉ dùng ở chế độ single (không có footer).
  final VoidCallback? onDownload;

  /// Nút "Copy hình ảnh" — cũng chỉ dùng ở chế độ single, vì lý do như trên.
  final VoidCallback? onCopyImage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final showSidebarToggle = onToggleSidebar != null && !usesMobileUi(context);
    // Kiểu Viber: tên ở trái, các nút biểu tượng nét mảnh ở giữa/phải, chữ
    // "Đóng" ở góc phải.
    return Container(
      height: 52,
      color: Colors.black,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onCopyImage != null)
            IconButton(
              tooltip: l10n.copyImage,
              icon: const Icon(AppIcons.copy, color: Colors.white, size: 22),
              onPressed: onCopyImage,
            ),
          if (onDownload != null)
            IconButton(
              tooltip: l10n.downloadToDevice,
              icon: const Icon(
                AppIcons.download,
                color: Colors.white,
                size: 22,
              ),
              onPressed: onDownload,
            ),
          if (showSidebarToggle)
            IconButton(
              tooltip: sidebarOpen ? l10n.hideImageList : l10n.showImageList,
              icon: Icon(
                sidebarOpen ? AppIcons.thumbnailsActive : AppIcons.thumbnails,
                color: Colors.white,
                size: 22,
              ),
              onPressed: onToggleSidebar,
            ),
          if (onClose != null) ...[
            const SizedBox(width: 4),
            TextButton(
              onPressed: onClose,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              child: Text(l10n.close),
            ),
          ],
        ],
      ),
    );
  }
}

class _ImageStage extends StatelessWidget {
  const _ImageStage({
    required this.item,
    required this.rotationQuarters,
    required this.transform,
  });

  final MediaGalleryItem item;
  final int rotationQuarters;
  final TransformationController transform;

  /// Ở cỡ gốc, InteractiveViewer KHÔNG được giành cú kéo 1 ngón — cú đó thuộc
  /// về lướt ảnh / vuốt đóng. Ngưỡng pan vô hạn khiến recognizer zoom chỉ còn
  /// nhận chụm 2 ngón (ngưỡng chụm không đọc từ gestureSettings). Không có dòng
  /// này, cú lướt nhanh (sự kiện đầu đã vượt cả 2 ngưỡng) rơi vào tay zoom vì
  /// recognizer zoom nằm sâu hơn nên xét sự kiện trước.
  static const _pinchOnlyGestureSettings = DeviceGestureSettings(
    touchSlop: double.infinity,
  );

  @override
  Widget build(BuildContext context) {
    // Cố ý KHÔNG dùng Hero ở phía viewer: Flutter Web có bug
    // `mouse_tracker.dart:199` khi Hero + InteractiveViewer + PageView cùng
    // tồn tại (tương tự lý do router project chuyển sang NoTransitionPage).
    // Bubble vẫn giữ Hero của riêng nó — không có dest → không flight → an toàn.
    const brokenImage = Icon(
      Icons.broken_image,
      color: Colors.white54,
      size: 64,
    );
    final unsentBytes = item.unsentBytes;
    Widget image = unsentBytes != null
        ? Image.memory(
            unsentBytes,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => brokenImage,
          )
        : CachedNetworkImage(
            imageUrl: item.attachment.url,
            fit: BoxFit.contain,
            placeholder: (_, _) => const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
            errorWidget: (_, _, _) => brokenImage,
          );
    if (rotationQuarters != 0) {
      image = RotatedBox(quarterTurns: rotationQuarters, child: image);
    }
    return ListenableBuilder(
      listenable: transform,
      builder: (context, centeredImage) {
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: _isZoomedIn(transform)
              ? mediaQuery
              : mediaQuery.copyWith(gestureSettings: _pinchOnlyGestureSettings),
          child: InteractiveViewer(
            transformationController: transform,
            minScale: 1,
            maxScale: 6,
            child: centeredImage!,
          ),
        );
      },
      child: Center(child: image),
    );
  }
}

class _VideoStage extends StatefulWidget {
  const _VideoStage({required this.item, required this.isVisible});

  final MediaGalleryItem item;
  final bool isVisible;

  @override
  State<_VideoStage> createState() => _VideoStageState();
}

class _VideoStageState extends State<_VideoStage> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  Object? _initError;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  @override
  void didUpdateWidget(covariant _VideoStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible && !widget.isVisible) {
      _videoController?.pause();
    }
  }

  Future<void> _initializePlayer() async {
    final video = VideoPlayerController.networkUrl(
      Uri.parse(widget.item.attachment.url),
    );
    try {
      await video.initialize();
      if (!mounted) {
        await video.dispose();
        return;
      }
      setState(() {
        _videoController = video;
        _chewieController = ChewieController(
          videoPlayerController: video,
          autoPlay: widget.isVisible,
          looping: false,
          allowFullScreen: false,
          allowMuting: true,
          aspectRatio: video.value.aspectRatio,
          materialProgressColors: ChewieProgressColors(
            playedColor: AppColors.brandBlue,
            handleColor: AppColors.brandBlue,
          ),
          errorBuilder: (_, message) => Center(
            child: Text(message, style: const TextStyle(color: Colors.white70)),
          ),
        );
      });
    } catch (error) {
      await video.dispose();
      if (!mounted) return;
      setState(() => _initError = error);
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, color: Colors.white54, size: 56),
            SizedBox(height: 12),
            Text(
              AppLocalizations.of(context)!.cannotLoadVideo,
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
      );
    }
    final chewie = _chewieController;
    if (chewie == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    return Center(child: Chewie(controller: chewie));
  }
}

class _NavArrow extends StatelessWidget {
  const _NavArrow({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Kiểu Viber: mũi tên mảnh ‹ › trên nền gần như trong suốt.
    return Material(
      color: Colors.white.withValues(alpha: 0.08),
      shape: const CircleBorder(),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, color: Colors.white, size: 26),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.item,
    required this.reactions,
    required this.onShare,
    required this.onCopyImage,
    required this.onCopyLink,
    required this.onDownload,
    required this.onRotate,
    required this.onZoomIn,
    required this.onZoomOut,
  });

  final MediaGalleryItem item;

  /// Null khi trình xem chỉ để xem (mở từ kho lưu trữ).
  final MediaViewerActions? reactions;
  final VoidCallback onShare;

  /// Null khi nội dung đang xem không phải ảnh, hoặc nền tảng không ghi được
  /// ảnh lên clipboard — nút ẩn hẳn thay vì bấm rồi không có gì xảy ra.
  final VoidCallback? onCopyImage;

  final VoidCallback onCopyLink;
  final VoidCallback onDownload;
  final VoidCallback onRotate;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  @override
  Widget build(BuildContext context) {
    final wide = !usesMobileUi(context);
    final actions = <Widget>[
      _ToolbarButton(
        icon: const Icon(AppIcons.forward),
        tooltip: AppLocalizations.of(context)!.share,
        onTap: onShare,
      ),
      if (onCopyImage != null)
        _ToolbarButton(
          icon: const Icon(AppIcons.copy),
          tooltip: AppLocalizations.of(context)!.copyImage,
          onTap: onCopyImage!,
        ),
      _ToolbarButton(
        icon: const Icon(AppIcons.link),
        tooltip: AppLocalizations.of(context)!.copyLink,
        onTap: onCopyLink,
      ),
      _ToolbarButton(
        icon: const Icon(AppIcons.download),
        tooltip: AppLocalizations.of(context)!.download,
        onTap: onDownload,
      ),
    ];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black87],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _FooterSender(item: item)),
              if (reactions != null)
                _ViewerReactions(item: item, actions: reactions!),
              if (wide) ...[
                if (reactions != null) const _Sep(),
                ...actions,
                const _Sep(),
                _ToolbarButton(
                  icon: const Icon(AppIcons.rotate),
                  tooltip: 'Xoay',
                  onTap: onRotate,
                ),
                _ToolbarButton(
                  icon: const Icon(AppIcons.zoomIn),
                  tooltip: AppLocalizations.of(context)!.zoomIn,
                  onTap: onZoomIn,
                ),
                _ToolbarButton(
                  icon: const Icon(AppIcons.zoomOut),
                  tooltip: AppLocalizations.of(context)!.zoomOut,
                  onTap: onZoomOut,
                ),
              ],
            ],
          ),
          // Điện thoại không đủ bề ngang cho cả người gửi lẫn hàng nút trên một
          // dòng: dồn chung thì cột tên/giờ bị ép về ~0px và giờ rớt thành mỗi
          // ký tự một dòng. Tách hàng nút xuống dưới, giãn đều cho dễ bấm.
          if (!wide)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: actions,
              ),
            ),
        ],
      ),
    );
  }
}

/// Avatar + tên + giờ gửi của nội dung đang xem.
class _FooterSender extends StatelessWidget {
  const _FooterSender({required this.item});

  final MediaGalleryItem item;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AvatarWithPresence(
          displayName: item.senderName,
          seed: item.senderId,
          avatar: item.senderAvatar,
          size: 32,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.senderName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                _formatFooterTime(item.ts),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Cụm cảm xúc của ảnh đang xem: badge tổng hợp + nút thả nhanh.
///
/// Đọc từ cùng nguồn cảm xúc với bong bóng tin (qua [MediaViewerActions]) nên
/// số lượt trong viewer và dưới bong bóng luôn là một — thả ở đây, đóng viewer
/// ra là thấy ngay, và người khác thả thì viewer cũng tự cập nhật theo realtime.
class _ViewerReactions extends StatelessWidget {
  const _ViewerReactions({required this.item, required this.actions});

  final MediaGalleryItem item;
  final MediaViewerActions actions;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: actions.reactionsChanged,
      builder: (context, _) {
        final reactions = actions.reactionState;
        final emojis = reactions.emojisOf(item.messageId);
        final users = actions.reactionUsersOf(item.messageId);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (emojis.isNotEmpty) ...[
              ReactionsBadge(
                emojis: emojis,
                totalCount: reactions.countOf(item.messageId),
                users: users,
                onTap: () => showReactionUsers(context, users),
              ),
              const SizedBox(width: 6),
            ],
            ReactionQuickAction(
              mySelectedEmoji: reactions.reactionOf(
                item.messageId,
                actions.capabilities.myUserId ?? '',
              ),
              onSelect: (emoji) => actions
                  .toggleReaction(item.messageId, emoji)
                  .catchError((Object e) {
                    if (context.mounted) {
                      showErrorToast(
                        context,
                        e,
                        action: AppLocalizations.of(context)!.reactFailed,
                      );
                    }
                  }),
            ),
          ],
        );
      },
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  /// Widget icon (thường là [Icon]) — cỡ và màu do thanh công cụ áp qua
  /// `IconTheme`.
  final Widget icon;

  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: IconTheme.merge(
        data: const IconThemeData(color: Colors.white, size: 20),
        child: icon,
      ),
      onPressed: onTap,
      splashRadius: 18,
    );
  }
}

class _Sep extends StatelessWidget {
  const _Sep();
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 18,
    color: Colors.white24,
    margin: const EdgeInsets.symmetric(horizontal: 6),
  );
}

class _Sidebar extends StatefulWidget {
  const _Sidebar({
    required this.width,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    required this.onPrev,
    required this.onNext,
    this.onReachEnd,
    this.loadingMore = false,
  });

  final double width;
  final List<MediaGalleryItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  /// Gọi khi cuộn gần chạm đáy — nơi mở viewer nạp thêm ảnh cũ hơn.
  final VoidCallback? onReachEnd;

  /// Đang xin thêm ảnh → chân danh sách hiện vòng quay để người xem biết còn
  /// ảnh đang về, thay vì tưởng kho chỉ có bấy nhiêu.
  final bool loadingMore;

  @override
  State<_Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<_Sidebar> {
  final ScrollController _scroll = ScrollController();
  // Map index → key của thumbnail item để có thể scroll-to-ensure-visible.
  final Map<int, GlobalKey> _itemKeys = {};

  @override
  void didUpdateWidget(covariant _Sidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ensureVisible());
    }
  }

  void _ensureVisible() {
    final key = _itemKeys[widget.currentIndex];
    final ctx = key?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 200),
      alignment: 0.5,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Nhóm các item theo ngày (DD/MM) — keep nguyên thứ tự items đầu vào (đã
  /// sort theo thời gian từ caller). Trả về list <header | thumb> để render
  /// trên một ListView duy nhất.
  List<_SidebarRow> _buildRows() {
    final rows = <_SidebarRow>[];
    DateTime? prevKey;
    for (int i = 0; i < widget.items.length; i++) {
      final dt = widget.items[i].ts;
      final key = DateTime(dt.year, dt.month, dt.day);
      if (prevKey == null || prevKey != key) {
        rows.add(_SidebarRow.header(_formatHeader(dt)));
        prevKey = key;
      }
      rows.add(_SidebarRow.thumb(i));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _buildRows();
    return Container(
      width: widget.width,
      color: const Color(0xFF1A1A1A),
      child: Stack(
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                final metrics = notification.metrics;
                if (widget.onReachEnd != null &&
                    metrics.axis == Axis.vertical &&
                    metrics.pixels >= metrics.maxScrollExtent - 240) {
                  widget.onReachEnd!();
                }
                return false;
              },
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: rows.length + (widget.loadingMore ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i == rows.length) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white54,
                          ),
                        ),
                      ),
                    );
                  }
                  final r = rows[i];
                  if (r.isHeader) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                      child: Text(
                        r.headerLabel!,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    );
                  }
                  final idx = r.itemIndex!;
                  final item = widget.items[idx];
                  final selected = idx == widget.currentIndex;
                  final k = _itemKeys.putIfAbsent(idx, GlobalKey.new);
                  return Padding(
                    key: k,
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                    child: _Thumb(
                      item: item,
                      selected: selected,
                      onTap: () => widget.onTap(idx),
                    ),
                  );
                },
              ),
            ),
          ),
          // Mũi tên prev/next nổi bên phải để chuyển nhanh trong sidebar.
          Positioned(
            right: 4,
            top: 0,
            bottom: 0,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _SideArrow(icon: Icons.keyboard_arrow_up, onTap: widget.onPrev),
                const SizedBox(height: 12),
                _SideArrow(
                  icon: Icons.keyboard_arrow_down,
                  onTap: widget.onNext,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SideArrow extends StatelessWidget {
  const _SideArrow({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.3,
      child: Material(
        color: Colors.black54,
        shape: const CircleBorder(),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final MediaGalleryItem item;
  final bool selected;
  final VoidCallback onTap;

  /// Ảnh không đang xem bị làm mờ để ảnh hiện tại nổi bật trong dải thumbnail.
  static const double _unselectedOpacity = 0.4;
  static const Duration _opacityTransition = Duration(milliseconds: 150);

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedOpacity(
          opacity: selected ? 1 : _unselectedOpacity,
          duration: _opacityTransition,
          child: _buildFramedPreview(),
        ),
      ),
    );
  }

  Widget _buildFramedPreview() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: selected ? Colors.white : Colors.transparent,
          width: 2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: AspectRatio(
          aspectRatio: 1,
          child: item.attachment.mime.startsWith('video/')
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    VideoPoster(
                      url: item.attachment.url,
                      placeholderColor: Colors.white12,
                    ),
                    const Center(
                      child: Icon(
                        Icons.play_circle_fill,
                        color: Colors.white54,
                        size: 28,
                      ),
                    ),
                  ],
                )
              : _buildImagePreview(),
        ),
      ),
    );
  }

  Widget _buildImagePreview() {
    const brokenImage = ColoredBox(
      color: Colors.white12,
      child: Icon(Icons.broken_image, color: Colors.white38, size: 18),
    );
    final unsentBytes = item.unsentBytes;
    if (unsentBytes != null) {
      return Image.memory(
        unsentBytes,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => brokenImage,
      );
    }
    return CachedNetworkImage(
      imageUrl: item.attachment.url,
      fit: BoxFit.cover,
      memCacheWidth: 120,
      memCacheHeight: 120,
      placeholder: (_, _) => Container(color: Colors.white12),
      errorWidget: (_, _, _) => brokenImage,
    );
  }
}

class _SidebarRow {
  const _SidebarRow._({this.headerLabel, this.itemIndex});

  factory _SidebarRow.header(String label) => _SidebarRow._(headerLabel: label);
  factory _SidebarRow.thumb(int index) => _SidebarRow._(itemIndex: index);

  final String? headerLabel;
  final int? itemIndex;

  bool get isHeader => headerLabel != null;
}

String _formatHeader(DateTime dt) {
  final dd = dt.day.toString().padLeft(2, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  return '$dd/$mm';
}

String _formatFooterTime(DateTime dt) {
  final hh = dt.hour.toString().padLeft(2, '0');
  final mi = dt.minute.toString().padLeft(2, '0');
  final dd = dt.day.toString().padLeft(2, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  return '$hh:$mi $dd/$mm/${dt.year}';
}
