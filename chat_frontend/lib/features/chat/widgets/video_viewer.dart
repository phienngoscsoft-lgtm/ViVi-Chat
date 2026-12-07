import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_colors.dart';
import '../../../services/file_downloader.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Trình phát video fullscreen. Mở khi tap tin video trong bubble hoặc thumbnail
/// video trong Kho lưu trữ. Dùng [video_player] + [chewie] cho bộ điều khiển
/// play/pause/seek/fullscreen chuẩn trên web/iOS/Android/macOS.
class VideoViewer extends StatefulWidget {
  const VideoViewer._({required this.url, this.title});

  final String url;
  final String? title;

  static Future<void> open(BuildContext context, String url, {String? title}) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => VideoViewer._(url: url, title: title),
      ),
    );
  }

  @override
  State<VideoViewer> createState() => _VideoViewerState();
}

class _VideoViewerState extends State<VideoViewer> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  Object? _initError;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    final video = VideoPlayerController.networkUrl(Uri.parse(widget.url));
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
          autoPlay: true,
          looping: false,
          allowFullScreen: true,
          allowMuting: true,
          aspectRatio: video.value.aspectRatio,
          materialProgressColors: ChewieProgressColors(
            playedColor: AppColors.brandBlue,
            handleColor: AppColors.brandBlue,
          ),
          errorBuilder: (_, message) => _ErrorView(message: message),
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
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(child: Center(child: _buildPlayer())),
            _buildTopBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayer() {
    final l10n = AppLocalizations.of(context)!;
    if (_initError != null) {
      return _ErrorView(message: l10n.videoCannotPlay);
    }
    final chewie = _chewieController;
    if (chewie == null) {
      return const CircularProgressIndicator(color: Colors.white);
    }
    return Chewie(controller: chewie);
  }

  Widget _buildTopBar() {
    final l10n = AppLocalizations.of(context)!;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black54, Colors.transparent],
          ),
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: l10n.close,
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: (widget.title != null && widget.title!.isNotEmpty)
                  ? Text(
                      widget.title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            IconButton(
              tooltip: l10n.downloadToDevice,
              icon: const Icon(Icons.download_outlined, color: Colors.white),
              onPressed: () => downloadFile(
                widget.url,
                filename: widget.title,
                context: context,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.error_outline, color: Colors.white54, size: 56),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 14),
        ),
      ],
    );
  }
}
