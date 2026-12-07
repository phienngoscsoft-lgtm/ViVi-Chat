/// Tiến trình một lượt tải tệp và cơ chế huỷ giữa chừng — dùng chung cho cả
/// bản native (`file_downloader_io.dart`) lẫn web (`file_downloader_web.dart`)
/// nên file này KHÔNG được import `dart:io` hay `dart:html`.
library;

/// Số byte đã nhận trên tổng số byte của tệp.
///
/// [totalBytes] là `null` khi máy chủ không gửi `Content-Length` — lúc đó chỉ
/// hiện được số byte đã nhận, không có phần trăm.
class FileDownloadProgress {
  const FileDownloadProgress({required this.receivedBytes, this.totalBytes});

  final int receivedBytes;
  final int? totalBytes;

  /// Tỉ lệ hoàn thành trong khoảng [0, 1]; `null` khi chưa biết tổng dung lượng.
  double? get fraction {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (receivedBytes / total).clamp(0.0, 1.0);
  }
}

/// Người dùng bấm "Huỷ" khi tệp đang tải.
///
/// Tách khỏi lỗi mạng để phía gọi không báo "tải tệp thất bại" cho một hành
/// động mà chính người dùng vừa chủ động làm.
class DownloadCancelledException implements Exception {
  const DownloadCancelledException();

  @override
  String toString() => 'DownloadCancelledException';
}

/// Cầu nối giữa nút "Huỷ" trên giao diện và lượt tải đang chạy.
class DownloadCancelToken {
  final List<void Function()> _listeners = [];
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  /// Đăng ký việc cần làm khi bị huỷ (đóng `http.Client`, `abort()` XHR…).
  ///
  /// Token đã huỷ rồi thì chạy ngay: đăng ký muộn vẫn phải dừng được lượt
  /// tải, nếu không nó chạy tiếp trong im lặng.
  void onCancel(void Function() listener) {
    if (_isCancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    for (final listener in List.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }
}
