import 'package:flutter/foundation.dart';

import 'file_download_progress.dart';

/// Sổ các lượt tải đang chạy, khoá theo id attachment (hoặc URL khi tin cũ
/// không có id).
///
/// Nhờ nó, widget đại diện cho tệp — bong bóng tin nhắn, nút tải trong trình
/// xem — tự vẽ tiến trình **ngay tại chỗ** thay vì một dải nổi che mất khung
/// chat.
class ActiveDownloads extends ChangeNotifier {
  ActiveDownloads._();

  static final ActiveDownloads instance = ActiveDownloads._();

  final Map<String, DownloadTask> _byKey = {};

  DownloadTask? of(String key) => _byKey[key];

  bool get isEmpty => _byKey.isEmpty;

  /// Ghi nhận một lượt tải vừa bắt đầu. Tải lại cùng tệp khi lượt trước chưa
  /// xong thì lượt mới thay chỗ lượt cũ — widget chỉ vẽ được một vòng tiến
  /// trình cho một tệp.
  DownloadTask start({
    required String key,
    required String fileName,
    required VoidCallback onCancel,
  }) {
    final task = DownloadTask._(key: key, fileName: fileName, cancel: onCancel);
    _byKey[key] = task;
    notifyListeners();
    return task;
  }

  /// Gỡ lượt tải đã kết thúc (xong, hỏng, hoặc bị huỷ).
  void finish(DownloadTask task) {
    // Lượt tải mới hơn đã chiếm chỗ thì để yên cho nó.
    if (!identical(_byKey[task.key], task)) return;
    _byKey.remove(task.key);
    task._progress.dispose();
    notifyListeners();
  }

  @visibleForTesting
  void clearForTest() {
    for (final task in _byKey.values) {
      task._progress.dispose();
    }
    _byKey.clear();
    notifyListeners();
  }
}

/// Một lượt tải đang chạy: tiến trình để vẽ, và cách dừng nó lại.
class DownloadTask {
  DownloadTask._({
    required this.key,
    required this.fileName,
    required VoidCallback cancel,
  }) : _cancel = cancel;

  final String key;
  final String fileName;
  final VoidCallback _cancel;

  final ValueNotifier<FileDownloadProgress> _progress =
      ValueNotifier<FileDownloadProgress>(
        const FileDownloadProgress(receivedBytes: 0),
      );

  ValueListenable<FileDownloadProgress> get progress => _progress;

  void update(FileDownloadProgress value) => _progress.value = value;

  void cancel() => _cancel();
}
