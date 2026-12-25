import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/attachment_repository.dart';
import '../../../data/models/attachment.dart';
import '../media_window/media_viewer_launcher.dart';
import '../media_window/media_viewer_open_request.dart';
import 'single_media_box.dart';

/// Feature 008 — Render ảnh inline trong bubble. Tap → mở [MediaViewer]
/// fullscreen với Hero animation. Aspect ratio dùng từ metadata
/// `width/height`; nếu thiếu, fallback box 240×240 vuông.
///
/// Feature 016 — URL là presigned GET ngắn hạn: dùng `cacheKey = attachment.id`
/// để cache ổn định dù URL đổi chữ ký; nếu link đã quá hạn (hoặc server trả
/// lỗi khi tải) thì tự xin link mới qua [AttachmentRepository.refreshUrl] —
/// người dùng không thấy trạng thái lỗi trung gian (FR-004).
class MessageBubbleImage extends ConsumerStatefulWidget {
  const MessageBubbleImage({
    super.key,
    required this.attachment,
    required this.heroTag,
    this.onTap,
    this.tileSize,
    this.maxWidth = double.infinity,
    this.borderRadius = kDefaultBorderRadius,
  });

  final Attachment attachment;
  final Object heroTag;

  /// Override hành vi tap. Khi null → mở `MediaViewer` ở chế độ single-image.
  /// Truyền non-null khi parent muốn mở viewer ở gallery mode (swipe trong
  /// danh sách ảnh của conversation).
  final VoidCallback? onTap;

  /// Non-null → ảnh LẤP ĐẦY ô của cụm album (`BoxFit.cover`, không bo góc
  /// riêng vì cụm tự bo góc ngoài). Giá trị là kích thước ô, dùng làm gợi ý
  /// kích thước giải mã ảnh.
  final Size? tileSize;

  /// Bề ngang bong bóng chừa cho ảnh gửi lẻ. Khung cha đã tự chặn kích thước vẽ;
  /// con số này chỉ để không giải mã ảnh lớn hơn chỗ nó thật sự chiếm.
  final double maxWidth;

  /// Bo góc của ảnh gửi lẻ. Bong bóng có khung truyền giá trị khác để ảnh dán
  /// sát mép khung.
  final BorderRadius borderRadius;

  static const kDefaultBorderRadius = BorderRadius.all(Radius.circular(10));

  @override
  ConsumerState<MessageBubbleImage> createState() => _MessageBubbleImageState();
}

class _MessageBubbleImageState extends ConsumerState<MessageBubbleImage> {
  /// URL mới sau refresh — ưu tiên hơn URL trong payload khi non-null.
  String? _freshUrl;

  /// Chỉ refresh một lần cho mỗi vòng đời widget — tránh loop khi server
  /// từ chối (vd mất quyền do rời nhóm).
  bool _refreshTried = false;

  /// Đang chờ server cấp link mới: ô ảnh giữ trạng thái "đang tải" thay vì nháy
  /// biểu tượng ảnh hỏng rồi mới hiện ảnh.
  bool _isRefreshing = false;

  /// Tăng mỗi lần có link mới: server cấp lại, hoặc tin nhắn được nạp lại.
  int _urlGeneration = 0;

  /// Đợt link mà lượt tải hiện tại dùng, đồng thời là khoá của ô ảnh. Nhỏ hơn
  /// [_urlGeneration] nghĩa là đã có link mới hơn mà ô ảnh chưa thử.
  ///
  /// Ảnh cache theo `attachment.id` nên thư viện coi link cũ và link mới là MỘT
  /// ảnh: đổi link không khiến nó tải lại, ô đã lỗi sẽ kẹt lỗi mãi. Đổi khoá
  /// để dựng lại ô là cách duy nhất ép nó tải bằng link mới.
  int _attemptedUrlGeneration = 0;

  Attachment get _attachment => widget.attachment;

  String get _currentUrl => _freshUrl ?? _attachment.url;

  @override
  void initState() {
    super.initState();
    // Link trong payload đã quá hạn (vd mở lại app sau nhiều ngày, cache tin
    // nhắn cũ) → xin link mới trước; ảnh đã cache theo id vẫn hiện tức thì.
    if (_attachment.id != null && _attachment.isUrlExpired) {
      _refresh();
    }
  }

  @override
  void didUpdateWidget(MessageBubbleImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachment.url == widget.attachment.url) return;
    _freshUrl = null;
    _refreshTried = false;
    _urlGeneration++;
    if (_cacheKeyOf(oldWidget.attachment) != _cacheKeyOf(widget.attachment)) {
      // Ô được giao cho ảnh khác: tải mới hoàn toàn, không còn "link chưa thử".
      _attemptedUrlGeneration = _urlGeneration;
    }
  }

  /// Cache theo id — URL presigned đổi query string mỗi lần cấp, không được
  /// dùng làm cache key (feature 016).
  static String _cacheKeyOf(Attachment attachment) =>
      attachment.id ?? attachment.url;

  Future<void> _refresh() async {
    final attachmentId = _attachment.id;
    if (_refreshTried || attachmentId == null) return;
    _refreshTried = true;
    _isRefreshing = true;
    String? freshUrl;
    try {
      final fresh = await ref
          .read(attachmentRepositoryProvider)
          .refreshUrl(attachmentId);
      freshUrl = fresh.url;
    } catch (_) {
      // Refresh thất bại (mất quyền / mạng) — giữ URL cũ, errorWidget hiển thị.
    }
    if (!mounted) return;
    setState(() {
      _isRefreshing = false;
      // Ô này có thể đã được giao cho ảnh khác trong lúc chờ.
      if (freshUrl != null && _attachment.id == attachmentId) {
        _freshUrl = freshUrl;
        _urlGeneration++;
      }
    });
  }

  /// Ảnh vừa tải hỏng (link hết hạn, rớt mạng…). Trả `true` khi còn đường cứu —
  /// đã có link mới hơn link vừa hỏng, hoặc còn xin được link mới — và lên lịch
  /// thử lại; `false` khi đã hết cách.
  bool _recoverFromLoadError() {
    if (_hasUntriedUrl) {
      _runAfterBuild(_reloadWithCurrentUrl);
      return true;
    }
    if (_isRefreshing) return true;
    if (_refreshTried || _attachment.id == null) return false;
    _runAfterBuild(_refresh);
    return true;
  }

  bool get _hasUntriedUrl => _attemptedUrlGeneration != _urlGeneration;

  void _reloadWithCurrentUrl() {
    if (!_hasUntriedUrl) return;
    setState(() => _attemptedUrlGeneration = _urlGeneration);
  }

  /// `errorWidget` chạy giữa lúc build nên không được đổi state ngay tại đó.
  void _runAfterBuild(VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) action();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tileSize = widget.tileSize;
    final imageUrl = _currentUrl;
    final child = tileSize != null
        ? _buildTileImage(context, imageUrl, tileSize)
        : _buildStandaloneImage(context, imageUrl);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap:
            widget.onTap ??
            () => openMediaViewer(
              context,
              MediaViewerOpenRequest.standalone(imageUrl),
            ),
        child: Hero(
          tag: widget.heroTag,
          child: ClipRRect(
            borderRadius: tileSize != null
                ? BorderRadius.zero
                : widget.borderRadius,
            child: child,
          ),
        ),
      ),
    );
  }

  /// Ảnh trong cụm album: chiếm trọn ô cha, phần thừa bị cắt đều hai phía.
  Widget _buildTileImage(BuildContext context, String imageUrl, Size tileSize) {
    // Chỉ ghim BỀ NGANG khi giải mã: đặt cả hai chiều là ép ảnh vào đúng khung
    // đó và ảnh bị bóp méo tỉ lệ ngay từ lúc decode, trước cả khi `cover` cắt.
    // Chiều cao cứ để trôi theo tỉ lệ gốc — nên ảnh ngang hơn ô phải giải mã
    // rộng hơn ô, để chiều cao vẫn đủ nét khi `cover` phủ kín ô.
    final aspectRatio = _attachment.aspectRatio ?? tileSize.aspectRatio;
    final coverWidth = math.max(tileSize.width, tileSize.height * aspectRatio);
    final cacheWidth = (coverWidth * MediaQuery.devicePixelRatioOf(context))
        .round();
    return SizedBox.expand(
      child: _networkImage(imageUrl, fit: BoxFit.cover, cacheWidth: cacheWidth),
    );
  }

  /// Ảnh đứng một mình: giữ tỉ lệ gốc, không vượt khung tối đa của bong bóng.
  Widget _buildStandaloneImage(BuildContext context, String imageUrl) {
    final ratio = _attachment.aspectRatio ?? 1.0;
    final box = singleMediaBoxSize(
      aspectRatio: ratio,
      naturalWidth: _attachment.width,
    );
    return ConstrainedBox(
      constraints: BoxConstraints.loose(box),
      child: AspectRatio(
        aspectRatio: ratio,
        child: _networkImage(
          imageUrl,
          fit: BoxFit.cover,
          // Giải mã theo điểm ảnh THẬT của màn hình, nếu không ảnh mờ trên màn
          // Retina.
          cacheWidth:
              (singleMediaDecodeWidth(box, maxWidth: widget.maxWidth) *
                      MediaQuery.devicePixelRatioOf(context))
                  .round(),
        ),
      ),
    );
  }

  /// [cacheHeight] cố tình bỏ trống ở mọi chỗ gọi: khi truyền cả hai chiều,
  /// ảnh được giải mã đúng khung đó bất kể tỉ lệ gốc — tức là méo hình.
  Widget _networkImage(
    String imageUrl, {
    required BoxFit fit,
    required int cacheWidth,
    int? cacheHeight,
  }) {
    return CachedNetworkImage(
      key: ValueKey(_attemptedUrlGeneration),
      imageUrl: imageUrl,
      cacheKey: _cacheKeyOf(_attachment),
      fit: fit,
      memCacheWidth: cacheWidth,
      memCacheHeight: cacheHeight,
      placeholder: (_, _) => const _ImageLoadingBox(),
      // Còn cứu được thì vẫn là "đang tải": người dùng không thấy trạng thái
      // lỗi trung gian (FR-004).
      errorWidget: (_, _, _) => _recoverFromLoadError()
          ? const _ImageLoadingBox()
          : const _ImageBrokenBox(),
    );
  }
}

class _ImageLoadingBox extends StatelessWidget {
  const _ImageLoadingBox();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.paneBg,
      child: const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _ImageBrokenBox extends StatelessWidget {
  const _ImageBrokenBox();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.paneBg,
      child: const Center(
        child: Icon(Icons.broken_image, color: AppColors.textSecondary),
      ),
    );
  }
}
