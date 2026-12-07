import 'package:flutter/material.dart';

import '../../../core/theme/formatted_text_palette.dart';
import '../../../data/models/message_text_format.dart';
import '../../../data/models/room.dart' show RoomMember;
import 'inline_markdown_parser.dart';
import 'list_prefix.dart';

/// Một dòng của tin có định dạng, sẵn sàng để vẽ.
class FormattedLine {
  const FormattedLine({required this.spans, this.listLine, this.marker});

  /// Nội dung dòng (đã bóc tiền tố nếu là mục danh sách).
  final List<InlineSpan> spans;

  /// Khác null khi dòng là mục danh sách hợp lệ.
  final ListLineFormat? listLine;

  /// Ký hiệu đầu dòng như người gửi thấy (`•`, `2.`…).
  final String? marker;

  bool get isListItem => listLine != null;
}

/// Kiểu chữ của một [InlineStyle] chồng lên [base].
///
/// Code vẽ font đều và bỏ qua cỡ/màu — giống quy ước của cặp dấu `` ` `` cũ.
TextStyle textStyleFor(InlineStyle style, TextStyle base) {
  if (style.code) {
    return base.merge(
      const TextStyle(
        fontFamily: 'monospace',
        fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
        backgroundColor: Color(0x14000000),
      ),
    );
  }
  final decorations = [
    if (style.underline) TextDecoration.underline,
    if (style.strike) TextDecoration.lineThrough,
  ];
  final baseFontSize = base.fontSize ?? 14;
  return base.merge(
    TextStyle(
      fontWeight: style.bold ? FontWeight.bold : null,
      fontStyle: style.italic ? FontStyle.italic : null,
      decoration: decorations.isEmpty
          ? null
          : TextDecoration.combine(decorations),
      fontSize: style.size == null
          ? null
          : baseFontSize * FormattedTextPalette.sizeFactorOf(style.size),
      color: style.color == null
          ? null
          : FormattedTextPalette.colorOf(style.color!),
    ),
  );
}

/// Dựng các dòng của tin mang [format] (feature 040).
///
/// Phòng thủ với dữ liệu lệch: vị trí bị kẹp, đoạn chồng bị bỏ, ranh giới đoạn
/// rơi giữa link/mention/emoticon được nới ra trọn token — một đoạn hỏng không
/// bao giờ làm vỡ mention hay link (research QĐ-05).
List<FormattedLine> buildFormattedLines(
  String text,
  MessageTextFormat format, {
  required TextStyle base,
  List<String> mentionNames = const [],
  List<RoomMember> roomMembers = const [],
}) {
  final lines = text.split('\n');
  final tokenizer = InlineTokenizer(mentionNames: mentionNames);
  final spans = _snapSpansOutsideTokens(
    format.normalized(textLength: text.length, lineCount: lines.length).spans,
    tokenizer.matches(text).toList(),
  );
  final listByLine = {for (final entry in format.lists) entry.line: entry};

  final result = <FormattedLine>[];
  var lineStart = 0;
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    final listLine = listByLine[index];
    final prefix = listLine == null ? null : parseListPrefix(line);
    final contentStart = lineStart + (prefix?.length ?? 0);
    final contentEnd = lineStart + line.length;
    result.add(
      FormattedLine(
        spans: _styledRuns(
          text,
          contentStart,
          contentEnd,
          spans,
          tokenizer: tokenizer,
          base: base,
          roomMembers: roomMembers,
        ),
        listLine: prefix == null ? null : listLine,
        marker: prefix?.marker,
      ),
    );
    lineStart = contentEnd + 1;
  }
  return result;
}

/// Nới ranh giới đoạn ra ngoài token rồi chuẩn hoá lại (bỏ đoạn chồng).
List<TextSpanFormat> _snapSpansOutsideTokens(
  List<TextSpanFormat> spans,
  List<Match> tokens,
) {
  if (tokens.isEmpty) return spans;
  int snapStart(int boundary) {
    for (final token in tokens) {
      if (token.start < boundary && boundary < token.end) return token.start;
    }
    return boundary;
  }

  int snapEnd(int boundary) {
    for (final token in tokens) {
      if (token.start < boundary && boundary < token.end) return token.end;
    }
    return boundary;
  }

  final snapped = <TextSpanFormat>[];
  for (final span in spans) {
    final adjusted = span.copyWith(
      start: snapStart(span.start),
      end: snapEnd(span.end),
    );
    final previous = snapped.lastOrNull;
    if (previous != null && adjusted.start < previous.end) continue;
    snapped.add(adjusted);
  }
  return snapped;
}

/// Span của đoạn `[start, end)`: cắt theo ranh giới đoạn kiểu, mỗi mẩu đi qua
/// [InlineTokenizer] với kiểu của mẩu đó làm nền.
List<InlineSpan> _styledRuns(
  String text,
  int start,
  int end,
  List<TextSpanFormat> spans, {
  required InlineTokenizer tokenizer,
  required TextStyle base,
  required List<RoomMember> roomMembers,
}) {
  final result = <InlineSpan>[];
  var cursor = start;
  void addRun(int runEnd, InlineStyle style) {
    if (runEnd <= cursor) return;
    result.addAll(
      tokenizer.spans(
        text.substring(cursor, runEnd),
        base: style.isEmpty ? base : textStyleFor(style, base),
        roomMembers: roomMembers,
      ),
    );
    cursor = runEnd;
  }

  for (final span in spans) {
    if (span.end <= start) continue;
    if (span.start >= end) break;
    addRun(span.start.clamp(start, end), InlineStyle.none);
    addRun(span.end.clamp(start, end), span.style);
  }
  addRun(end, InlineStyle.none);
  return result;
}
