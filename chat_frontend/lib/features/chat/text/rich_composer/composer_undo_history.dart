import 'package:flutter/services.dart';

import 'composer_format_state.dart';

/// Ảnh chụp ô soạn: chữ + vùng chọn + định dạng.
class ComposerSnapshot {
  const ComposerSnapshot(this.value, this.format);

  final TextEditingValue value;
  final ComposerFormatState format;
}

/// Lịch sử hoàn tác/làm lại riêng của ô soạn (FR-013, research QĐ-09).
///
/// Không dùng lịch sử có sẵn của `TextField`: nó chỉ nhớ chữ, hoàn tác lấy lại
/// chữ nhưng mất định dạng.
class ComposerUndoHistory {
  ComposerUndoHistory({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// Gõ liên tiếp trong khoảng này gộp thành một bước.
  static const Duration typingMergeWindow = Duration(seconds: 1);

  /// Số bước tối đa — FR-013 yêu cầu ít nhất 50.
  static const int maxSteps = 100;

  final DateTime Function() _clock;
  final List<ComposerSnapshot> _undoStack = [];
  final List<ComposerSnapshot> _redoStack = [];
  DateTime? _lastTypingAt;

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  /// Ghi trạng thái [before] một thay đổi. [isTyping]: gõ/xoá từng ký tự —
  /// gộp với lần gõ ngay trước nếu còn trong [typingMergeWindow].
  void record(ComposerSnapshot before, {required bool isTyping}) {
    final now = _clock();
    final mergesWithPrevious =
        isTyping &&
        _lastTypingAt != null &&
        now.difference(_lastTypingAt!) < typingMergeWindow;
    _lastTypingAt = isTyping ? now : null;
    _redoStack.clear();
    if (mergesWithPrevious) return;
    _undoStack.add(before);
    if (_undoStack.length > maxSteps) _undoStack.removeAt(0);
  }

  ComposerSnapshot? undo(ComposerSnapshot current) {
    if (_undoStack.isEmpty) return null;
    _lastTypingAt = null;
    _redoStack.add(current);
    return _undoStack.removeLast();
  }

  ComposerSnapshot? redo(ComposerSnapshot current) {
    if (_redoStack.isEmpty) return null;
    _lastTypingAt = null;
    _undoStack.add(current);
    return _redoStack.removeLast();
  }

  void clear() {
    _undoStack.clear();
    _redoStack.clear();
    _lastTypingAt = null;
  }
}
