import 'package:flutter/material.dart';

import '../../data/models/my_documents_storage.dart' show formatBytes;
import '../../services/active_downloads.dart';
import '../../services/file_download_progress.dart';

/// Theo dõi lượt tải của một tệp và dựng lại phần giao diện của nó mỗi khi
/// tiến trình đổi.
///
/// [builder] nhận `null` khi tệp không nằm trong lượt tải nào — lúc đó vẽ
/// nguyên trạng thái bình thường.
class DownloadTaskBuilder extends StatefulWidget {
  const DownloadTaskBuilder({
    super.key,
    required this.downloadKey,
    required this.builder,
  });

  final String downloadKey;
  final Widget Function(
    BuildContext context,
    DownloadTask? task,
    FileDownloadProgress? progress,
  )
  builder;

  @override
  State<DownloadTaskBuilder> createState() => _DownloadTaskBuilderState();
}

class _DownloadTaskBuilderState extends State<DownloadTaskBuilder> {
  DownloadTask? _task;

  @override
  void initState() {
    super.initState();
    _task = ActiveDownloads.instance.of(widget.downloadKey);
    ActiveDownloads.instance.addListener(_syncTask);
  }

  @override
  void didUpdateWidget(DownloadTaskBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.downloadKey != widget.downloadKey) _syncTask();
  }

  @override
  void dispose() {
    ActiveDownloads.instance.removeListener(_syncTask);
    super.dispose();
  }

  void _syncTask() {
    final task = ActiveDownloads.instance.of(widget.downloadKey);
    if (identical(task, _task)) return;
    setState(() => _task = task);
  }

  @override
  Widget build(BuildContext context) {
    final task = _task;
    if (task == null) return widget.builder(context, null, null);
    return ValueListenableBuilder<FileDownloadProgress>(
      valueListenable: task.progress,
      builder: (context, progress, _) =>
          widget.builder(context, task, progress),
    );
  }
}

/// Vòng tiến trình bao quanh biểu tượng tệp, kiểu Zalo: biểu tượng mờ đi, vòng
/// chạy quanh nó, chạm vào giữa để huỷ tải.
class DownloadProgressRing extends StatelessWidget {
  const DownloadProgressRing({
    super.key,
    required this.progress,
    required this.onCancel,
    required this.child,
    this.size = 40,
  });

  final FileDownloadProgress progress;
  final VoidCallback onCancel;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Opacity(opacity: 0.3, child: child),
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: progress.fraction,
              strokeWidth: 2.5,
              backgroundColor: Colors.black12,
            ),
          ),
          // Vùng chạm phủ trọn vòng tròn: nút huỷ nhỏ nên phải dễ bấm.
          Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              onTap: onCancel,
              child: SizedBox(
                width: size,
                height: size,
                child: Icon(Icons.close_rounded, size: size * 0.45),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nhãn tiến trình có **bề rộng không đổi** trong suốt lượt tải.
///
/// Con số chạy liên tục, mà chữ số lại không cùng bề rộng, nên một [Text]
/// thường làm bong bóng tệp phình ra co vào từng khung hình. Ở đây bề rộng
/// được giữ bằng một bản sao vô hình của nhãn lúc 100% — chuỗi dài nhất có
/// thể — còn các chữ số dùng dạng đẳng chiều (`tabularFigures`) để không nhảy
/// qua lại bên trong nhãn.
class DownloadProgressLabel extends StatelessWidget {
  const DownloadProgressLabel({
    super.key,
    required this.progress,
    required this.style,
  });

  final FileDownloadProgress progress;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final fixedWidthDigits = style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final total = progress.totalBytes;
    // Không biết tổng dung lượng thì không dựng được nhãn dài nhất — lúc đó
    // nhãn chỉ có số byte đã nhận nên cũng ít thay đổi bề rộng.
    final widestLabel = total == null || total <= 0
        ? null
        : downloadProgressLabel(
            FileDownloadProgress(receivedBytes: total, totalBytes: total),
          );

    final label = Text(
      downloadProgressLabel(progress),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: fixedWidthDigits,
    );
    if (widestLabel == null) return label;

    return Stack(
      children: [
        Opacity(
          opacity: 0,
          child: Text(widestLabel, maxLines: 1, style: fixedWidthDigits),
        ),
        Positioned.fill(
          child: Align(alignment: Alignment.centerLeft, child: label),
        ),
      ],
    );
  }
}

/// "64,0 MB / 132,8 MB · 48%", hoặc chỉ số byte đã nhận khi máy chủ không cho
/// biết tổng dung lượng.
String downloadProgressLabel(FileDownloadProgress progress) {
  final received = formatBytes(progress.receivedBytes);
  final total = progress.totalBytes;
  if (total == null || total <= 0) return received;
  final percent = ((progress.fraction ?? 0) * 100).round();
  return '$received / ${formatBytes(total)} · $percent%';
}
