import 'package:flutter/foundation.dart';

import '../../../../data/models/message_text_format.dart';

/// Cờ kiểu chữ bật/tắt được bằng nút hoặc phím tắt.
enum InlineFlag { bold, italic, underline, strike, code }

extension InlineFlagAccess on InlineStyle {
  bool has(InlineFlag flag) => switch (flag) {
    InlineFlag.bold => bold,
    InlineFlag.italic => italic,
    InlineFlag.underline => underline,
    InlineFlag.strike => strike,
    InlineFlag.code => code,
  };

  InlineStyle withFlag(InlineFlag flag, bool enabled) => switch (flag) {
    InlineFlag.bold => copyWith(bold: enabled),
    InlineFlag.italic => copyWith(italic: enabled),
    InlineFlag.underline => copyWith(underline: enabled),
    InlineFlag.strike => copyWith(strike: enabled),
    InlineFlag.code => copyWith(code: enabled),
  };
}

/// Trạng thái định dạng của ô soạn, gắn theo vị trí trên chữ ĐANG HIỆN trong ô
/// (mention dạng `@Tên`, emoticon `:v` dạng ký tự giữ chỗ).
///
/// Bất biến: [spans] tăng dần, không chồng, không rỗng, không mang kiểu rỗng,
/// hai đoạn liền kề không cùng kiểu. Mọi hàm trả bản mới đã giữ bất biến đó.
@immutable
class ComposerFormatState {
  const ComposerFormatState({this.spans = const [], this.lists = const {}});

  static const ComposerFormatState empty = ComposerFormatState();

  final List<TextSpanFormat> spans;

  /// Dòng (tách theo `\n`) → mục danh sách.
  final Map<int, ListLineFormat> lists;

  bool get isEmpty => spans.isEmpty && lists.isEmpty;

  ListLineFormat? listAt(int line) => lists[line];

  /// Kiểu của ký tự ở vị trí [index].
  InlineStyle styleAt(int index) {
    for (final span in spans) {
      if (span.start > index) break;
      if (index < span.end) return span.style;
    }
    return InlineStyle.none;
  }

  /// Mọi ký tự trong `[start, end)` đều thoả [test] (ký tự không kiểu được xét
  /// với [InlineStyle.none]).
  bool everyCharMatches(
    int start,
    int end,
    bool Function(InlineStyle style) test,
  ) {
    var all = true;
    _forEachRun(start, end, (_, _, style) {
      if (!test(style)) all = false;
    });
    return all;
  }

  /// Bản mới với kiểu của từng ký tự trong `[start, end)` qua [transform].
  ComposerFormatState restyle(
    int start,
    int end,
    InlineStyle Function(InlineStyle style) transform,
  ) {
    if (start >= end) return this;
    final kept = <TextSpanFormat>[
      for (final span in spans)
        if (span.end <= start || span.start >= end)
          span
        else ...[
          if (span.start < start) span.copyWith(end: start),
          if (span.end > end) span.copyWith(start: end),
        ],
    ];
    _forEachRun(start, end, (runStart, runEnd, style) {
      kept.add(TextSpanFormat(runStart, runEnd, transform(style)));
    });
    return ComposerFormatState(spans: normalizeSpans(kept), lists: lists);
  }

  ComposerFormatState withLists(Map<int, ListLineFormat> lists) =>
      ComposerFormatState(spans: spans, lists: Map.unmodifiable(lists));

  /// Duyệt `[start, end)` theo từng mẩu cùng kiểu, kể cả khoảng không kiểu.
  void _forEachRun(
    int start,
    int end,
    void Function(int runStart, int runEnd, InlineStyle style) visit,
  ) {
    var cursor = start;
    for (final span in spans) {
      if (span.end <= start) continue;
      if (span.start >= end) break;
      final runStart = span.start < start ? start : span.start;
      final runEnd = span.end > end ? end : span.end;
      if (runStart > cursor) visit(cursor, runStart, InlineStyle.none);
      visit(runStart, runEnd, span.style);
      cursor = runEnd;
    }
    if (cursor < end) visit(cursor, end, InlineStyle.none);
  }

  @override
  bool operator ==(Object other) =>
      other is ComposerFormatState &&
      listEquals(other.spans, spans) &&
      mapEquals(other.lists, lists);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(spans), Object.hashAllUnordered(lists.values));

  @override
  String toString() => 'ComposerFormatState($spans, ${lists.values})';
}

/// Sắp tăng dần, bỏ đoạn rỗng/không kiểu, gộp đoạn liền kề cùng kiểu. Đầu vào
/// không được có đoạn chồng nhau.
List<TextSpanFormat> normalizeSpans(List<TextSpanFormat> spans) {
  final sorted = [
    for (final span in spans)
      if (span.length > 0 && !span.style.isEmpty) span,
  ]..sort((a, b) => a.start.compareTo(b.start));
  final merged = <TextSpanFormat>[];
  for (final span in sorted) {
    final previous = merged.lastOrNull;
    if (previous != null &&
        previous.end == span.start &&
        previous.style == span.style) {
      merged[merged.length - 1] = previous.copyWith(end: span.end);
    } else {
      merged.add(span);
    }
  }
  return List.unmodifiable(merged);
}
