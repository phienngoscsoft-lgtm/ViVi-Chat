import 'package:flutter/material.dart';

import '../../../data/models/message_text_format.dart';
import '../../../data/models/room.dart' show RoomMember;
import '../text/formatted_text_spans.dart';
import '../text/inline_markdown_parser.dart';

/// Chữ của một tin trong bong bóng (tin chữ hoặc chú thích tệp).
///
/// - Không có [format] → đường cũ: luật cặp dấu `*…*` như trước feature 040.
/// - Có [format] → kiểu chữ theo vị trí, danh sách có thụt lề treo; KHÔNG áp
///   luật cặp dấu.
class FormattedMessageText extends StatefulWidget {
  const FormattedMessageText({
    super.key,
    required this.text,
    required this.format,
    required this.base,
    this.mentionNames = const [],
    this.roomMembers = const [],
  });

  final String text;
  final MessageTextFormat? format;
  final TextStyle base;
  final List<String> mentionNames;
  final List<RoomMember> roomMembers;

  /// Bề rộng ô ký hiệu đầu dòng, tính theo cỡ chữ gốc — đủ cho "99.".
  static const double _markerWidthEm = 1.6;

  /// Mỗi cấp danh sách lùi vào bấy nhiêu em.
  static const double _indentPerLevelEm = 1.2;

  @override
  State<FormattedMessageText> createState() => _FormattedMessageTextState();
}

class _FormattedMessageTextState extends State<FormattedMessageText> {
  // Dựng span là phần tốn nhất khi cuộn danh sách tin (SC-006): nhớ lại theo
  // đúng những đầu vào quyết định kết quả.
  List<FormattedLine>? _lines;

  @override
  void didUpdateWidget(FormattedMessageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.format != widget.format ||
        oldWidget.base != widget.base ||
        !identical(oldWidget.roomMembers, widget.roomMembers) ||
        !identical(oldWidget.mentionNames, widget.mentionNames)) {
      _lines = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final format = widget.format;
    if (format == null) {
      return Text.rich(
        TextSpan(
          children: parseInlineMarkdown(
            widget.text,
            base: widget.base,
            mentionNames: widget.mentionNames,
            roomMembers: widget.roomMembers,
          ),
        ),
      );
    }
    if (!format.isSupportedVersion) {
      // Định dạng của phiên bản app mới hơn: vẽ chữ thuần, không đoán kiểu.
      return Text.rich(
        TextSpan(
          children: InlineTokenizer(mentionNames: widget.mentionNames).spans(
            widget.text,
            base: widget.base,
            roomMembers: widget.roomMembers,
          ),
        ),
      );
    }

    final lines = _lines ??= buildFormattedLines(
      widget.text,
      format,
      base: widget.base,
      mentionNames: widget.mentionNames,
      roomMembers: widget.roomMembers,
    );
    if (lines.every((line) => !line.isListItem)) {
      return Text.rich(TextSpan(children: _joinLines(lines)));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _buildBlocks(lines),
    );
  }

  /// Gộp các dòng thường liên tiếp vào MỘT `Text.rich` — ít widget hơn, và bôi
  /// đen qua nhiều dòng mượt như tin thường.
  List<Widget> _buildBlocks(List<FormattedLine> lines) {
    final blocks = <Widget>[];
    final pendingParagraph = <FormattedLine>[];
    void flushParagraph() {
      if (pendingParagraph.isEmpty) return;
      blocks.add(Text.rich(TextSpan(children: _joinLines(pendingParagraph))));
      pendingParagraph.clear();
    }

    for (final line in lines) {
      if (!line.isListItem) {
        pendingParagraph.add(line);
        continue;
      }
      flushParagraph();
      blocks.add(_buildListItem(line));
    }
    flushParagraph();
    return blocks;
  }

  List<InlineSpan> _joinLines(List<FormattedLine> lines) => [
    for (var index = 0; index < lines.length; index++) ...[
      if (index > 0) TextSpan(text: '\n', style: widget.base),
      ...lines[index].spans,
    ],
  ];

  Widget _buildListItem(FormattedLine line) {
    final em = widget.base.fontSize ?? 14;
    final level = line.listLine!.level;
    return Padding(
      padding: EdgeInsets.only(
        left: (level - 1) * FormattedMessageText._indentPerLevelEm * em,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Ký hiệu là đồ hoạ của bố cục: bôi đen sao chép chỉ lấy nội dung.
          SelectionContainer.disabled(
            child: SizedBox(
              width: FormattedMessageText._markerWidthEm * em,
              child: Text(line.marker ?? '', style: widget.base),
            ),
          ),
          Flexible(child: Text.rich(TextSpan(children: line.spans))),
        ],
      ),
    );
  }
}
