import '../../../../core/text/inline_format_delimiters.dart';
import '../../../../data/models/message_text_format.dart';
import '../../../../data/models/room.dart';
import '../composer_mentions.dart';
import '../mention_matcher.dart';
import 'composer_format_state.dart';

/// Tin đã sẵn sàng gửi: chữ như máy chủ lưu + định dạng theo đúng chữ đó.
class OutgoingFormattedMessage {
  const OutgoingFormattedMessage({
    required this.text,
    required this.mentionedUserIds,
    required this.mentionsAll,
    required this.format,
  });

  final String text;
  final List<String> mentionedUserIds;
  final bool mentionsAll;

  /// `null` khi tin không có gì phải mô tả — gửi y như trước feature 040.
  final MessageTextFormat? format;
}

const _mentionAllName = 'All';

final _bareListMarkerLine = RegExp(r'(^|\n)(?: {4}){0,2}(?:•|◦|–|\d{1,3}\.)$');

/// Chuẩn bị chữ ô soạn để gửi (research QĐ-05).
///
/// Chữ ô soạn khác chữ gửi đi ở ba chỗ: `@Tên` → `<@userId>`, emoticon đổi qua
/// [transformPlainText], và khoảng trắng thừa hai đầu bị cắt. Đổi chữ theo TỪNG
/// MẨU CÙNG KIỂU nên vị trí định dạng bên chữ gửi đi được tính thẳng, không cần
/// dò lại; emoticon nằm vắt qua ranh giới hai kiểu thì giữ nguyên chữ.
OutgoingFormattedMessage buildOutgoingMessage(
  String composerText,
  ComposerFormatState format, {
  required List<MentionSpan> picked,
  required List<RoomMember> members,
  String Function(String plainText) transformPlainText = _unchanged,
}) {
  final writer = _StyledWriter(format, transformPlainText);
  final mentionedUserIds = <String>[];
  MentionSpan? previous;
  var cursor = 0;
  for (final mention in findMentionSpans(
    composerText,
    picked: picked,
    members: members,
  )) {
    final gap = composerText.substring(cursor, mention.start);
    final repeatsPrevious =
        previous?.userId == mention.userId &&
        cursor == previous!.end &&
        gap.trim().isEmpty &&
        !gap.contains('\n');
    if (!repeatsPrevious) {
      writer.writePlain(composerText, cursor, mention.start);
      writer.writeToken('<@${mention.userId}>', mention.start);
      if (!mentionedUserIds.contains(mention.userId)) {
        mentionedUserIds.add(mention.userId);
      }
      previous = mention;
    }
    cursor = mention.end;
  }
  writer.writePlain(composerText, cursor, composerText.length);

  final trimmed = _trimmed(writer.text, writer.spans, format.lists);
  return OutgoingFormattedMessage(
    text: trimmed.text,
    mentionedUserIds: mentionedUserIds,
    mentionsAll:
        members.isNotEmpty && textMentionsName(composerText, _mentionAllName),
    format: trimmed.format.isEmpty && !containsInlineMarkdown(trimmed.text)
        ? null
        : trimmed.format,
  );
}

String _unchanged(String text) => text;

/// Ghi chữ gửi đi kèm đoạn kiểu theo vị trí của chính nó.
class _StyledWriter {
  _StyledWriter(this._format, this._transform);

  final ComposerFormatState _format;
  final String Function(String) _transform;
  final StringBuffer _buffer = StringBuffer();
  final List<TextSpanFormat> spans = [];

  String get text => _buffer.toString();

  void writePlain(String source, int start, int end) {
    var pieceStart = start;
    for (final boundary in _styleBoundariesWithin(start, end)) {
      _writePiece(source, pieceStart, boundary);
      pieceStart = boundary;
    }
    _writePiece(source, pieceStart, end);
  }

  void writeToken(String token, int sourceOffset) =>
      _append(token, _format.styleAt(sourceOffset));

  void _writePiece(String source, int start, int end) {
    if (start >= end) return;
    _append(_transform(source.substring(start, end)), _format.styleAt(start));
  }

  void _append(String output, InlineStyle style) {
    final outStart = _buffer.length;
    _buffer.write(output);
    if (!style.isEmpty && output.isNotEmpty) {
      spans.add(TextSpanFormat(outStart, _buffer.length, style));
    }
  }

  Iterable<int> _styleBoundariesWithin(int start, int end) => {
    for (final span in _format.spans) ...[span.start, span.end],
  }.where((boundary) => boundary > start && boundary < end).toList()..sort();
}

/// Cắt dòng trống đầu tin và khoảng trắng cuối tin, kể cả mục danh sách trống
/// cuối tin. Dấu cách đầu dòng đầu tiên chỉ bị cắt khi dòng đó không phải mục
/// danh sách — đó có thể là thụt lề của mục cấp 2–3.
({String text, MessageTextFormat format}) _trimmed(
  String text,
  List<TextSpanFormat> spans,
  Map<int, ListLineFormat> lists,
) {
  var end = text.length;
  while (true) {
    end = text.substring(0, end).trimRight().length;
    final bareMarker = _bareListMarkerLine.firstMatch(text.substring(0, end));
    if (bareMarker == null) break;
    final markerLineStart = bareMarker.start + bareMarker.group(1)!.length;
    final markerLine = '\n'
        .allMatches(text.substring(0, markerLineStart))
        .length;
    // Chỉ bỏ khi dòng đó thật là mục danh sách — "1." người dùng gõ là chữ.
    if (!lists.containsKey(markerLine)) break;
    end = bareMarker.start;
  }
  final leadingBlankLines = RegExp(r'^(?:[ \t]*\n)*').firstMatch(text)!.end;
  final removedLines = '\n'
      .allMatches(text.substring(0, leadingBlankLines))
      .length;
  final firstLineIsList = lists.containsKey(removedLines);
  var start = leadingBlankLines;
  if (!firstLineIsList) {
    while (start < end && text[start] == ' ') {
      start++;
    }
  }
  if (start >= end) {
    return (text: '', format: const MessageTextFormat());
  }

  final result = text.substring(start, end);
  final format = MessageTextFormat(
    spans: [
      for (final span in spans)
        span.copyWith(start: span.start - start, end: span.end - start),
    ],
    lists: [
      for (final entry in lists.values)
        entry.copyWith(line: entry.line - removedLines),
    ],
  );
  return (
    text: result,
    format: format.normalized(
      textLength: result.length,
      lineCount: '\n'.allMatches(result).length + 1,
    ),
  );
}
