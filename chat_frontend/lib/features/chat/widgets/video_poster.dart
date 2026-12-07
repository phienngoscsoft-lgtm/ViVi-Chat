import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Hiển thị khung hình đầu của một video làm ảnh đại diện (poster).
///
/// Backend không sinh thumbnail cho video nên poster được lấy trực tiếp từ
/// frame đầu qua [video_player] (chạy web/iOS/Android/macOS). Controller chỉ
/// dùng để render 1 frame — đã tắt tiếng, không phát — và được giải phóng khi
/// widget rời cây. Vì mỗi poster giữ một controller, chỉ dùng cho các danh
/// sách render lazy (lưới thumbnail, bubble) chứ không dựng hàng loạt.
///
/// Trong lúc chờ decode (hoặc khi decode thất bại) hiện nền tối
/// [placeholderColor] — caller vẫn phủ icon play lên trên nên UI không vỡ.
///
/// URL media là presigned GET ngắn hạn: nếu init thất bại, [onExpired] (nếu
/// có) được gọi đúng một lần để xin URL mới rồi thử lại.
class VideoPoster extends StatefulWidget {
  const VideoPoster({
    super.key,
    required this.url,
    this.onExpired,
    this.placeholderColor = Colors.black87,
  });

  final String url;

  /// Trả URL mới khi link cũ hỏng/hết hạn, `null` nếu không xin được.
  final Future<String?> Function()? onExpired;

  final Color placeholderColor;

  @override
  State<VideoPoster> createState() => _VideoPosterState();
}

class _VideoPosterState extends State<VideoPoster> {
  VideoPlayerController? _controller;
  bool _refreshTried = false;
  String? _freshUrl;

  String get _url => _freshUrl ?? widget.url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(VideoPoster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _disposeController();
      _refreshTried = false;
      _freshUrl = null;
      _load();
    }
  }

  Future<void> _load() async {
    final controller = VideoPlayerController.networkUrl(Uri.parse(_url));
    try {
      await controller.initialize();
      await controller.setVolume(0);
      // Seek nhẹ để buộc render một frame thật thay vì màn đen đầu video.
      await controller.seekTo(const Duration(milliseconds: 100));
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      await controller.dispose();
      await _retryWithFreshUrl();
    }
  }

  Future<void> _retryWithFreshUrl() async {
    final onExpired = widget.onExpired;
    if (!mounted || _refreshTried || onExpired == null) return;
    _refreshTried = true;
    try {
      final fresh = await onExpired();
      if (!mounted || fresh == null) return;
      _freshUrl = fresh;
      await _load();
    } catch (_) {
      // Bỏ qua — giữ placeholder tối; tap vẫn mở được trình phát.
    }
  }

  void _disposeController() {
    _controller?.dispose();
    _controller = null;
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return Container(color: widget.placeholderColor);
    final size = controller.value.size;
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: VideoPlayer(controller),
      ),
    );
  }
}
