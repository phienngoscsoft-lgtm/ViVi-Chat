import 'dart:async';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/attachment.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Feature — Bong bóng phát tin nhắn thoại sử dụng audioplayers stream trực tiếp
/// từ URL của file ghi âm lưu trữ. Layout gọn đẹp ôm sát chat bubble, hỗ trợ tua (seek).
class MessageBubbleAudio extends StatefulWidget {
  const MessageBubbleAudio({
    super.key,
    required this.attachment,
    required this.isMine,
  });

  final Attachment attachment;
  final bool isMine;

  @override
  State<MessageBubbleAudio> createState() => _MessageBubbleAudioState();
}

class _MessageBubbleAudioState extends State<MessageBubbleAudio> {
  late final AudioPlayer _player;
  PlayerState _playerState = PlayerState.stopped;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  StreamSubscription? _stateSub;
  StreamSubscription? _durSub;
  StreamSubscription? _posSub;
  StreamSubscription? _errSub;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();

    if (widget.attachment.durationMs != null) {
      _duration = Duration(milliseconds: widget.attachment.durationMs!);
    }

    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _playerState = state;
        });
      }
    });

    _durSub = _player.onDurationChanged.listen((dur) {
      if (mounted) {
        setState(() {
          _duration = dur;
        });
      }
    });

    _posSub = _player.onPositionChanged.listen((pos) {
      if (mounted) {
        setState(() {
          _position = pos;
        });
      }
    });

    _errSub = _player.onLog.listen(
      (msg) => debugPrint('MessageBubbleAudio - AudioPlayer Log: $msg'),
      onError: (err) {
        debugPrint('MessageBubbleAudio - AudioPlayer Error: $err');
      },
    );
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _durSub?.cancel();
    _posSub?.cancel();
    _errSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _playPause() async {
    try {
      if (_playerState == PlayerState.playing) {
        await _player.pause();
      } else {
        debugPrint(
          'MessageBubbleAudio - Playing source URL: ${widget.attachment.url}',
        );
        await _player.play(UrlSource(widget.attachment.url));
      }
    } catch (e) {
      debugPrint('MessageBubbleAudio - Playback initialization error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(
                context,
              )!.voicePlayFailed(friendlyErrorMessage(e)),
            ),
          ),
        );
      }
    }
  }

  void _handleSeek(double localX, double maxWidth) {
    if (_duration.inMilliseconds > 0 && maxWidth > 0) {
      final percent = (localX / maxWidth).clamp(0.0, 1.0);
      final ms = (percent * _duration.inMilliseconds).toInt();
      _player.seek(Duration(milliseconds: ms));
    }
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isPlaying = _playerState == PlayerState.playing;
    final progress = _duration.inMilliseconds > 0
        ? _position.inMilliseconds / _duration.inMilliseconds
        : 0.0;

    final accentColor = widget.isMine ? AppColors.brandBlue : Colors.blueGrey;
    final btnBg = widget.isMine ? AppColors.brandBlue : AppColors.brandBlueSoft;
    final btnIconColor = widget.isMine ? Colors.white : AppColors.brandBlue;

    return Container(
      constraints: const BoxConstraints(maxWidth: 240),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: _playPause,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: btnBg, shape: BoxShape.circle),
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: btnIconColor,
                  size: 22,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    return MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragUpdate: (details) => _handleSeek(
                          details.localPosition.dx,
                          constraints.maxWidth,
                        ),
                        onTapUp: (details) => _handleSeek(
                          details.localPosition.dx,
                          constraints.maxWidth,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Stack(
                            children: [
                              Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  color: widget.isMine
                                      ? Colors.black.withOpacity(0.12)
                                      : Colors.black12,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              FractionallySizedBox(
                                widthFactor: progress.clamp(0.0, 1.0),
                                child: Container(
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: accentColor,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _formatDuration(_position),
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      _formatDuration(_duration),
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
