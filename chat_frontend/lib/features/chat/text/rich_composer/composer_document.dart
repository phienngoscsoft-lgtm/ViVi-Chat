import 'package:flutter/services.dart';

import '../../../../core/text/inline_format_delimiters.dart';
import '../../../../data/models/message_text_format.dart';
import '../list_prefix.dart';
import 'composer_format_state.dart';

/// Bản nháp đang sửa của ô soạn: chữ + định dạng + vùng chọn, sửa được tại chỗ.
///
/// Mọi thao tác đi qua [replace] nên đoạn kiểu, dòng danh sách và vùng chọn
/// luôn dời đúng theo chữ — thao tác danh sách hay tự đổi cặp dấu chỉ việc gọi
/// [replace] mà không phải tự tính lại vị trí.
class ComposerDocument {
  ComposerDocument(this.text, this.format, this.selection);

  String text;
  ComposerFormatState format;
  TextSelection selection;

  int get lineCount => '\n'.allMatches(text).length + 1;

  int lineOf(int offset) =>
      '\n'.allMatches(text.substring(0, offset.clamp(0, text.length))).length;

  int lineStartOf(int line) {
    var start = 0;
    for (var index = 0; index < line; index++) {
      start = text.indexOf('\n', start) + 1;
    }
    return start;
  }

  int lineEndOf(int line) {
    final end = text.indexOf('\n', lineStartOf(line));
    return end < 0 ? text.length : end;
  }

  String lineText(int line) =>
      text.substring(lineStartOf(line), lineEndOf(line));

  /// Độ dài tiền tố danh sách đang có ở đầu dòng [line]; 0 nếu không phải mục.
  int prefixLengthOf(int line) {
    if (format.listAt(line) == null) return 0;
    return parseListPrefix(lineText(line))?.length ?? 0;
  }

  /// Thay `[start, end)` bằng [inserted]; chữ chèn mang [insertStyle].
  void replace(
    int start,
    int end,
    String inserted, {
    InlineStyle insertStyle = InlineStyle.none,
  }) {
    final lists = _shiftLists(start, end, inserted);
    final spans = _shiftSpans(start, end, inserted.length);
    text = text.replaceRange(start, end, inserted);
    format = ComposerFormatState(spans: normalizeSpans(spans), lists: lists);
    // Luôn áp, kể cả kiểu rỗng: chữ chèn giữa một đoạn đậm (vd tiền tố danh
    // sách) không được tự "dính" kiểu của đoạn đó.
    if (inserted.isNotEmpty) {
      format = format.restyle(
        start,
        start + inserted.length,
        (_) => insertStyle,
      );
    }
    selection = TextSelection(
      baseOffset: _shiftPosition(selection.baseOffset, start, end, inserted),
      extentOffset: _shiftPosition(
        selection.extentOffset,
        start,
        end,
        inserted,
      ),
    );
  }

  List<TextSpanFormat> _shiftSpans(int start, int end, int insertedLength) {
    final delta = insertedLength - (end - start);
    int shiftStart(int position) {
      if (position < start) return position;
      if (position >= end) return position + delta;
      return start + insertedLength;
    }

    int shiftEnd(int position) {
      if (position <= start) return position;
      if (position >= end) return position + delta;
      return start;
    }

    return [
      for (final span in format.spans)
        span.copyWith(start: shiftStart(span.start), end: shiftEnd(span.end)),
    ];
  }

  /// Dòng trước chỗ sửa giữ nguyên; dòng bị gộp mất thì mất đánh dấu; dòng sau
  /// chỗ sửa dời theo số `\n` thêm/bớt. Dòng mới sinh ra chưa là mục danh sách —
  /// nối tiếp danh sách là việc của [continueListAfterNewline].
  Map<int, ListLineFormat> _shiftLists(int start, int end, String inserted) {
    final line = lineOf(start);
    final removedNewlines = '\n'.allMatches(text.substring(start, end)).length;
    final lineDelta = '\n'.allMatches(inserted).length - removedNewlines;
    return {
      for (final entry in format.lists.values)
        if (entry.line <= line)
          entry.line: entry
        else if (entry.line > line + removedNewlines)
          entry.line + lineDelta: entry.copyWith(line: entry.line + lineDelta),
    };
  }

  static int _shiftPosition(int position, int start, int end, String inserted) {
    if (position < start) return position;
    if (position >= end) return position + inserted.length - (end - start);
    return start + inserted.length;
  }

  void setCursor(int offset) =>
      selection = TextSelection.collapsed(offset: offset);

  // ---------------------------------------------------------------- Danh sách

  /// Các dòng mà vùng chọn chạm tới.
  Iterable<int> selectedLines() sync* {
    final first = lineOf(selection.start);
    final last = lineOf(selection.end);
    for (var line = first; line <= last; line++) {
      yield line;
    }
  }

  /// Đặt dòng [line] thành mục [type] cấp [level] (null = bỏ khỏi danh sách),
  /// viết lại tiền tố chữ thật cho khớp.
  void setListLine(int line, ListType? type, int level) {
    final lineStart = lineStartOf(line);
    final oldPrefixLength = prefixLengthOf(line);
    final lists = Map.of(format.lists);
    if (type == null) {
      lists.remove(line);
    } else {
      lists[line] = ListLineFormat(line, type, level);
    }
    format = format.withLists(lists);
    final prefix = type == null ? '' : listPrefixFor(type, level);
    replace(lineStart, lineStart + oldPrefixLength, prefix);
  }

  /// Bật/tắt danh sách [type] cho các dòng đang chọn (FR-002, US3 #1).
  void toggleList(ListType type) {
    final lines = selectedLines().toList();
    final allAlready = lines.every((line) => format.listAt(line)?.type == type);
    for (final line in lines) {
      final level = format.listAt(line)?.level ?? kMinListLevel;
      setListLine(line, allAlready ? null : type, level);
    }
    renumberOrderedLists();
  }

  /// Tăng/giảm cấp các mục danh sách đang chọn; dòng thường bỏ qua.
  void shiftListLevel(int delta) {
    for (final line in selectedLines()) {
      final entry = format.listAt(line);
      if (entry == null) continue;
      final level = (entry.level + delta).clamp(kMinListLevel, kMaxListLevel);
      if (level != entry.level) setListLine(line, entry.type, level);
    }
    renumberOrderedLists();
  }

  /// Viết lại số thứ tự của mọi mục đánh số cho đúng thứ tự hiện tại.
  void renumberOrderedLists() {
    final numbers = orderedNumbersByLine(lineCount, (line) {
      final entry = format.listAt(line);
      return entry == null ? null : (type: entry.type, level: entry.level);
    });
    for (final MapEntry(key: line, value: number) in numbers.entries) {
      final entry = format.listAt(line)!;
      final expected = listPrefixFor(entry.type, entry.level, number: number);
      final lineStart = lineStartOf(line);
      final current = text.substring(
        lineStart,
        lineStart + prefixLengthOf(line),
      );
      if (current != expected) {
        replace(lineStart, lineStart + current.length, expected);
      }
    }
  }

  /// Bỏ đánh dấu những dòng mà tiền tố chữ không còn khớp (người dùng sửa tay).
  void dropBrokenListLines() {
    final lists = {
      for (final entry in format.lists.values)
        if (parseListPrefix(lineText(entry.line))?.level == entry.level)
          entry.line: entry,
    };
    if (lists.length != format.lists.length) format = format.withLists(lists);
  }

  /// Vừa chèn `\n` tại [newlineOffset] trong một mục danh sách: mục có chữ thì
  /// dòng mới nối tiếp danh sách; mục trống thì thoát (hoặc lùi một cấp) và bỏ
  /// dấu xuống dòng vừa chèn (FR-011).
  void continueListAfterNewline(int newlineOffset) {
    final line = lineOf(newlineOffset);
    final entry = format.listAt(line);
    if (entry == null) return;
    final isEmptyItem = lineText(line).length == prefixLengthOf(line);
    if (isEmptyItem) {
      replace(newlineOffset, newlineOffset + 1, '');
      final level = entry.level - 1;
      setListLine(line, level < kMinListLevel ? null : entry.type, level);
      setCursor(lineEndOf(line));
    } else {
      final nextLine = line + 1;
      final nextStart = lineStartOf(nextLine);
      format = format.withLists({
        ...format.lists,
        nextLine: ListLineFormat(nextLine, entry.type, entry.level),
      });
      final prefix = listPrefixFor(entry.type, entry.level);
      replace(nextStart, nextStart, prefix);
      setCursor(nextStart + prefix.length);
    }
    renumberOrderedLists();
  }

  /// Dán nhiều dòng vào giữa một mục danh sách: mỗi dòng mới thành một mục
  /// cùng loại, cùng cấp (FR-015).
  void extendListOverInsertedLines(int insertStart, int insertedNewlines) {
    final firstLine = lineOf(insertStart);
    final entry = format.listAt(firstLine);
    if (entry == null) return;
    for (
      var line = firstLine + 1;
      line <= firstLine + insertedNewlines;
      line++
    ) {
      format = format.withLists({
        ...format.lists,
        line: ListLineFormat(line, entry.type, entry.level),
      });
      final lineStart = lineStartOf(line);
      replace(lineStart, lineStart, listPrefixFor(entry.type, entry.level));
    }
    renumberOrderedLists();
  }

  /// Bỏ trọn tiền tố và đánh dấu danh sách của dòng [line] — Backspace ngay sau
  /// ký hiệu đầu dòng thì mục trở về dòng thường, giống Zalo.
  void removeListPrefix(int line) {
    final lineStart = lineStartOf(line);
    setListLine(line, null, kMinListLevel);
    setCursor(lineStart);
    renumberOrderedLists();
  }

  // ------------------------------------------------------- Tự đổi cặp dấu gõ tay

  static final _delimiterPattern = RegExp(
    inlineFormatDelimiterAlternatives,
    unicode: true,
  );
  static final _wordCharPattern = RegExp(r'[\p{L}\p{M}\p{N}_]', unicode: true);

  /// Con trỏ vừa đứng sau dấu đóng của một cặp `*…*`/`_…_`/`~…~`/`` `…` `` →
  /// bỏ hai dấu, áp kiểu tương ứng (FR-007). Trả `true` nếu đã đổi.
  bool applyDelimiterAutoFormat() {
    if (!selection.isValid || !selection.isCollapsed) return false;
    final cursor = selection.baseOffset;
    if (cursor < text.length && _wordCharPattern.hasMatch(text[cursor])) {
      return false;
    }
    final lineStart = lineStartOf(lineOf(cursor));
    final match = _delimiterPattern
        .allMatches(text.substring(lineStart, cursor))
        .where((candidate) => candidate.end == cursor - lineStart)
        .lastOrNull;
    if (match == null) return false;
    final flag = _flagOfMatch(match);
    final open = lineStart + match.start;
    final close = cursor - 1;
    final styleBefore = open > 0 ? format.styleAt(open - 1) : InlineStyle.none;
    replace(close, close + 1, '');
    replace(open, open + 1, '');
    format = format.restyle(
      open,
      close - 1,
      (style) => style.withFlag(flag, true),
    );
    setCursor(close - 1);
    _styleAfterAutoFormat = styleBefore;
    return true;
  }

  /// Kiểu cho chữ gõ tiếp sau khi tự đổi — chữ sau dấu đóng không đậm theo.
  InlineStyle? get styleAfterAutoFormat => _styleAfterAutoFormat;
  InlineStyle? _styleAfterAutoFormat;

  static InlineFlag _flagOfMatch(Match match) {
    if (match.group(1) != null) return InlineFlag.code;
    if (match.group(2) != null) return InlineFlag.bold;
    if (match.group(3) != null) return InlineFlag.italic;
    return InlineFlag.strike;
  }

  // ------------------------------------------------------------- Xuất để gửi

  MessageTextFormat toMessageFormat() => MessageTextFormat(
    spans: format.spans,
    lists: [
      for (final line in format.lists.keys.toList()..sort())
        format.lists[line]!,
    ],
  );
}
