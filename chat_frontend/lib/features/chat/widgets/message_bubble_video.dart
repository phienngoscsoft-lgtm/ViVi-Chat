import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/attachment_repository.dart';
import '../../../data/models/attachment.dart';
import '../media_window/media_viewer_launcher.dart';
import '../media_window/media_viewer_open_request.dart';
import '../media_window/media_viewer_window_host.dart';
import 'single_media_box.dart';
import 'video_poster.dart';
import 'video_viewer.dart';

/// Render tin video inline trong bubble: [VideoPoster] hiện khung hình đầu làm
/// ảnh đại diện + nút play. Tap → mở [VideoViewer] fullscreen.
///
/// Feature 016 — URL là presigned GET ngắn hạn: nếu poster init thất bại vì
/// link hết hạn thì xin link mới đúng một lần; URL mới cũng được dùng lại cho
/// trình phát fullscreen.
class MessageBubbleVideo extends ConsumerStatefulWidget {
  const MessageBubbleVideo({
    super.key,
    required this.attachment,
    this.onOpen,
    this.borderRadius = kDefaultBorderRadius,
  });

  final Attachment attachment;
  final VoidCallback? onOpen;

  /// Xem [MessageBubbleImage.borderRadius].
  final BorderRadius borderRadius;

  static const kDefaultBorderRadius = BorderRadius.all(Radius.circular(10));
  static const _defaultRatio = 16 / 9;

  @override
  ConsumerState<MessageBubbleVideo> createState() => _MessageBubbleVideoState();
}

class _MessageBubbleVideoState extends ConsumerState<MessageBubbleVideo> {
  String? _freshUrl;

  Attachment get _attachment => widget.attachment;

  String get _url => _freshUrl ?? _attachment.url;

  Future<String?> _requestFreshUrl() async {
    final id = _attachment.id;
    if (id == null) return null;
    final fresh = await ref.read(attachmentRepositoryProvider).refreshUrl(id);
    // Không setState: [VideoPoster] tự thử lại với URL trả về, rebuild ở đây
    // chỉ khiến poster khởi tạo hai lần. URL mới chỉ cần cho thao tác tap sau.
    _freshUrl = fresh.url;
    return fresh.url;
  }

  /// Desktop mở trong cửa sổ xem ảnh riêng (Feature 038); web/mobile giữ
  /// trình phát toàn màn hình như cũ.
  void _openVideo(BuildContext context) {
    if (!supportsMediaViewerWindow) {
      VideoViewer.open(context, _url, title: _attachment.name);
      return;
    }
    openMediaViewer(
      context,
      MediaViewerOpenRequest.standalone(
        _url,
        mime: _attachment.mime,
        title: _attachment.name,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ratio = _attachment.aspectRatio ?? MessageBubbleVideo._defaultRatio;
    final box = singleMediaBoxSize(
      aspectRatio: ratio,
      naturalWidth: _attachment.width,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onOpen ?? () => _openVideo(context),
        child: ClipRRect(
          borderRadius: widget.borderRadius,
          child: ConstrainedBox(
            constraints: BoxConstraints.loose(box),
            child: AspectRatio(
              aspectRatio: ratio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  VideoPoster(url: _url, onExpired: _requestFreshUrl),
                  // Lớp phủ tối nhẹ để nút play luôn nổi bật trên mọi frame.
                  Container(color: Colors.black.withValues(alpha: 0.15)),
                  const Center(
                    child: Icon(
                      Icons.play_circle_filled,
                      color: Colors.white,
                      size: 56,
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
}
