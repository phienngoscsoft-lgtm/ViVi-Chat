/// Gộp các lời gọi dồn dập của cùng một việc bất đồng bộ.
///
/// Đang chạy mà có thêm lời gọi thì tất cả dùng chung MỘT lượt chạy kế tiếp.
/// Không cho dùng ké lượt đang chạy, vì lượt đó có thể đã đọc dữ liệu trước khi
/// xảy ra thay đổi mà người gọi muốn thấy.
///
/// [_action] phải tự xử lý lỗi của nó, không được ném ra ngoài.
class CoalescedTask {
  CoalescedTask(this._action);

  final Future<void> Function() _action;
  Future<void>? _running;
  Future<void>? _queued;
  bool _cancelled = false;

  Future<void> run() {
    final queued = _queued;
    if (queued != null) return queued;
    final running = _running;
    if (running == null) return _start();
    return _queued = running.then((_) {
      _queued = null;
      return _start();
    });
  }

  /// Bỏ các lượt chưa bắt đầu; lượt đang chạy vẫn chạy nốt.
  void cancel() => _cancelled = true;

  Future<void> _start() {
    if (_cancelled) return Future.value();
    return _running = _action().whenComplete(() => _running = null);
  }
}
