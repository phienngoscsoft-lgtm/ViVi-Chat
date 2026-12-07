import 'dart:async';

import 'package:flutter/material.dart';

import 'package:chat_frontend/l10n/app_localizations.dart';
import '../../services/file_download_progress.dart';
import 'download_progress_ring.dart' show DownloadProgressLabel;
import '../l10n/current_l10n.dart';

/// Thẻ tiến trình tải tệp — dải đen mờ nổi ở đáy màn hình, kiểu Zalo.
///
/// Khác [AppToast] ở chỗ nó **sống tới khi lượt tải kết thúc** chứ không tự
/// tắt sau vài giây: tệp lớn tải cả phút, người dùng cần thấy nó đang chạy tới
/// đâu và huỷ được.
///
/// Nhiều lượt tải cùng lúc xếp chồng lên nhau trong một [OverlayEntry] duy
/// nhất, để lượt đóng giữa chừng không để lại khoảng trống.
class DownloadProgressOverlay {
  DownloadProgressOverlay._();

  /// Tệp nhỏ tải xong trong chớp mắt; hiện thẻ ngay sẽ chỉ thấy một vệt nháy.
  static const Duration _showDelay = Duration(milliseconds: 250);

  static final ValueNotifier<List<DownloadProgressHandle>> _running =
      ValueNotifier<List<DownloadProgressHandle>>(const []);
  static OverlayEntry? _entry;

  /// Bắt đầu theo dõi một lượt tải. Trả `null` khi không có overlay để gắn
  /// vào (context rời cây widget, hoặc lượt tải chạy không có UI).
  static DownloadProgressHandle? show(
    BuildContext context, {
    required String fileName,
    VoidCallback? onCancel,
  }) {
    if (!context.mounted) return null;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return null;

    final handle = DownloadProgressHandle._(
      fileName: fileName,
      onCancel: onCancel,
    );
    handle._showTimer = Timer(_showDelay, () => _attach(overlay, handle));
    return handle;
  }

  static void _attach(OverlayState overlay, DownloadProgressHandle handle) {
    if (handle._closed) return;
    _running.value = [..._running.value, handle];
    if (_entry != null) return;
    if (!overlay.mounted) return;
    _entry = OverlayEntry(builder: (_) => const _DownloadProgressStack());
    overlay.insert(_entry!);
  }

  static void _detach(DownloadProgressHandle handle) {
    final remaining = _running.value.where((h) => h != handle).toList();
    if (remaining.length == _running.value.length) return;
    _running.value = remaining;
    if (remaining.isEmpty) {
      _entry?.remove();
      _entry = null;
    }
  }
}

/// Điều khiển một thẻ tiến trình: cập nhật số byte rồi đóng khi xong.
class DownloadProgressHandle {
  DownloadProgressHandle._({required this.fileName, this.onCancel});

  final String fileName;
  final VoidCallback? onCancel;

  final ValueNotifier<FileDownloadProgress> progress =
      ValueNotifier<FileDownloadProgress>(
        const FileDownloadProgress(receivedBytes: 0),
      );

  Timer? _showTimer;
  bool _closed = false;

  void update(FileDownloadProgress value) {
    if (_closed) return;
    progress.value = value;
  }

  /// Gỡ thẻ khỏi màn hình. Gọi nhiều lần vô hại — phía gọi luôn đặt trong
  /// `finally` nên nó chạy cả khi lượt tải hỏng.
  void close() {
    if (_closed) return;
    _closed = true;
    _showTimer?.cancel();
    DownloadProgressOverlay._detach(this);
    progress.dispose();
  }
}

class _DownloadProgressStack extends StatelessWidget {
  const _DownloadProgressStack();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: ValueListenableBuilder<List<DownloadProgressHandle>>(
            valueListenable: DownloadProgressOverlay._running,
            builder: (context, handles, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final handle in handles)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _DownloadProgressCard(handle: handle),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DownloadProgressCard extends StatelessWidget {
  const _DownloadProgressCard({required this.handle});

  final DownloadProgressHandle handle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final onCancel = handle.onCancel;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ValueListenableBuilder<FileDownloadProgress>(
              valueListenable: handle.progress,
              builder: (context, progress, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.download_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          (l10n ?? currentL10n()).downloadingFileNamed(
                            handle.fileName,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            height: 1.3,
                          ),
                        ),
                      ),
                      if (onCancel != null)
                        IconButton(
                          onPressed: onCancel,
                          icon: const Icon(Icons.close_rounded),
                          iconSize: 18,
                          color: Colors.white70,
                          visualDensity: VisualDensity.compact,
                          tooltip: (l10n ?? currentL10n()).cancel,
                        )
                      else
                        const SizedBox(width: 8),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: progress.fraction,
                        minHeight: 4,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFF4EA1FF),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  DownloadProgressLabel(
                    progress: progress,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      height: 1.2,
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
