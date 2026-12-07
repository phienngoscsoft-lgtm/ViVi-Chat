import '../../../../core/theme/app_colors.dart';
import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../data/models/shared_item.dart';
import '../../../../services/auth_storage.dart';
import '../../state/sender_profiles_state.dart';
import '../../widgets/avatar_with_presence.dart';

class StorageVoiceListTile extends ConsumerStatefulWidget {
  const StorageVoiceListTile({
    super.key,
    required this.item,
    required this.conversationId,
    required this.peerId,
    this.isSelectMode = false,
    this.isSelected = false,
    this.onSelectToggle,
    this.onLongPress,
  });

  final VoiceItem item;
  final String conversationId;
  final String peerId;
  final bool isSelectMode;
  final bool isSelected;
  final VoidCallback? onSelectToggle;
  final VoidCallback? onLongPress;

  @override
  ConsumerState<StorageVoiceListTile> createState() =>
      _StorageVoiceListTileState();
}

class _StorageVoiceListTileState extends ConsumerState<StorageVoiceListTile> {
  late final AudioPlayer _player;
  PlayerState _playerState = PlayerState.stopped;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  StreamSubscription? _stateSub;
  StreamSubscription? _durSub;
  StreamSubscription? _posSub;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    if (widget.item.durationMs != null) {
      _duration = Duration(milliseconds: widget.item.durationMs!);
    }
    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (mounted) setState(() => _playerState = state);
    });
    _durSub = _player.onDurationChanged.listen((dur) {
      if (mounted) setState(() => _duration = dur);
    });
    _posSub = _player.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _durSub?.cancel();
    _posSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _playPause() async {
    try {
      if (_playerState == PlayerState.playing) {
        await _player.pause();
      } else {
        await _player.play(UrlSource(widget.item.url));
      }
    } catch (e) {
      debugPrint('Playback error: $e');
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
    final myId = ref.watch(myUserIdProvider).valueOrNull;

    final tile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFF1F2F4), width: 0.5),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.isSelectMode) ...[
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: widget.onSelectToggle,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.isSelected
                          ? const Color(0xFF007AFF)
                          : Colors.transparent,
                      border: Border.all(
                        color: widget.isSelected
                            ? const Color(0xFF007AFF)
                            : const Color(0xFFB0B0B0),
                        width: 1.5,
                      ),
                    ),
                    child: widget.isSelected
                        ? const Icon(Icons.check, color: Colors.white, size: 14)
                        : null,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          // Nút phát/tạm dừng
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: widget.isSelectMode ? widget.onSelectToggle : _playPause,
              child: Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: Color(0xFFE5F2FF),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: AppColors.brandBlue,
                  size: 24,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Nội dung tin nhắn thoại & người gửi
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Sender Info (Avatar + Name + Time)
                _buildSenderInfo(myId),
                const SizedBox(height: 8),
                // Audio Progress Bar
                Row(
                  children: [
                    Text(
                      _formatDuration(_position),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF757575),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Stack(
                        children: [
                          Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          FractionallySizedBox(
                            widthFactor: progress.clamp(0.0, 1.0),
                            child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: AppColors.brandBlue,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatDuration(_duration),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF757575),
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

    return MouseRegion(
      cursor: widget.isSelectMode
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      child: GestureDetector(
        onTap: widget.isSelectMode ? widget.onSelectToggle : null,
        onLongPress: widget.isSelectMode ? null : widget.onLongPress,
        child: tile,
      ),
    );
  }

  /// Một hàng "ai gửi · lúc mấy giờ". Tên + avatar tra từ [senderProfilesProvider]
  /// nên nhóm và tin nhắn riêng dùng chung một đường; người đã rời hội thoại rơi
  /// về userId + chữ cái đầu.
  Widget _buildSenderInfo(String? myId) {
    final l10n = AppLocalizations.of(context)!;
    final profile = ref
        .watch(senderProfilesProvider(widget.conversationId))
        .profileOf(widget.item.senderId);
    final isMe = widget.item.senderId == myId;
    final label = isMe
        ? l10n.senderFilterMe
        : (profile?.displayName ?? widget.item.senderId);

    return Row(
      children: [
        AvatarWithPresence(
          displayName: profile?.displayName ?? label,
          seed: widget.item.senderId,
          avatar: profile?.avatar,
          size: 22,
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1C1F23),
          ),
        ),
        const Spacer(),
        Text(
          _formatTime(widget.item.createdAt),
          style: const TextStyle(fontSize: 11, color: Color(0xFF757575)),
        ),
      ],
    );
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
