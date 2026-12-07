import 'dart:io' as io;

import 'package:flutter/foundation.dart';

import 'diag_log.dart';

/// Chốt an toàn cho những bước khởi tạo có thể làm **chết cả tiến trình**.
///
/// Vì sao cần: các bước như dựng icon khay, đăng ký thông báo Windows đều gọi
/// xuống mã native. Native mà đổ vỡ thì `try/catch` của Dart không đỡ được —
/// app tắt ngay, không kịp ghi log, và **lần mở sau lặp lại y hệt**. Người dùng
/// mắc kẹt vĩnh viễn ở màn hình trắng dù mọi thứ khác của app vẫn lành lặn.
///
/// Cách chặn: trước khi chạy bước rủi ro, ghi tên nó xuống đĩa. Chạy xong thì
/// xoá. Nếu lần khởi động sau vẫn thấy tên đó nằm lại, nghĩa là **lần trước app
/// đã chết ngay giữa bước này** — bỏ qua nó và đi tiếp. App mất một tính năng
/// phụ, nhưng mở lên dùng được.
///
/// Chỉ dùng cho bước **không thiết yếu**. Bọc thứ mà thiếu nó app vô dụng
/// (cửa sổ, kho dữ liệu) thì chẳng khác gì tắt app theo cách khác.
class StartupGuard {
  StartupGuard._();

  static const _fileName = 'startup_state.txt';

  /// Dòng đầu tiên của file: bước đang chạy dở. Rỗng = lần trước thoát sạch.
  static const _noStepRunning = '';

  static io.File? _file;
  static bool _loaded = false;

  /// Các bước đã từng làm app chết — bỏ qua vĩnh viễn cho tới khi người dùng
  /// xoá file trạng thái.
  static final Set<String> _knownBad = <String>{};

  static io.File? _resolveFile() {
    if (_file != null) return _file;
    if (kIsWeb) return null;
    final dir = DiagLog.directory;
    if (dir == null) return null;
    return _file = io.File('$dir${io.Platform.pathSeparator}$_fileName');
  }

  /// Đọc trạng thái lần khởi động trước. Gọi MỘT lần, sớm nhất có thể trong
  /// `main()`, trước mọi bước được [run] bảo vệ.
  static void loadPreviousRun() {
    if (_loaded) return;
    _loaded = true;
    final file = _resolveFile();
    if (file == null) return;

    try {
      if (!file.existsSync()) return;
      final lines = file.readAsLinesSync();
      if (lines.isEmpty) return;

      _knownBad.addAll(lines.skip(1).where((line) => line.isNotEmpty));

      final interrupted = lines.first;
      if (interrupted.isNotEmpty && _knownBad.add(interrupted)) {
        DiagLog.log(
          '[STEP] lần khởi động trước CHẾT giữa bước "$interrupted" '
          '→ từ nay bỏ qua bước này. Muốn thử lại: xoá ${file.path}',
        );
        _persist(_noStepRunning);
      }
    } catch (e) {
      DiagLog.log('[STEP] không đọc được trạng thái khởi động: $e');
    }
  }

  /// Chạy [action] dưới sự bảo vệ của chốt. Trả `false` nếu bước bị bỏ qua vì
  /// đã làm app chết trước đó.
  ///
  /// Ngoại lệ Dart trong [action] được nuốt và ghi log — bước phụ hỏng không
  /// được phép chặn phần còn lại của quá trình khởi động.
  static Future<bool> run(String step, Future<void> Function() action) async {
    loadPreviousRun();

    if (_knownBad.contains(step)) {
      DiagLog.log('[STEP] BỎ QUA "$step" (đã làm app chết ở lần mở trước)');
      return false;
    }

    DiagLog.log('[STEP] bắt đầu "$step"');
    _persist(step);
    try {
      await action();
      DiagLog.log('[STEP] xong "$step"');
      return true;
    } catch (e, stack) {
      DiagLog.log('[STEP] "$step" lỗi (đã bỏ qua): $e\n$stack');
      return false;
    } finally {
      // Ghi lại "không có bước nào đang chạy" NGAY khi bước kết thúc — nếu app
      // chết sau đó vì lý do khác, bước này không bị đổ oan.
      _persist(_noStepRunning);
    }
  }

  static void _persist(String inProgressStep) {
    final file = _resolveFile();
    if (file == null) return;
    try {
      file.writeAsStringSync(
        [inProgressStep, ..._knownBad].join('\n'),
        flush: true, // phải chạm đĩa TRƯỚC khi bước rủi ro chạy
      );
    } catch (_) {
      // Không ghi được thì chốt mất tác dụng, nhưng không vì thế mà chặn khởi động.
    }
  }

  @visibleForTesting
  static void resetForTesting() {
    _file = null;
    _loaded = false;
    _knownBad.clear();
  }

  @visibleForTesting
  static Set<String> get knownBadSteps => Set.unmodifiable(_knownBad);
}
