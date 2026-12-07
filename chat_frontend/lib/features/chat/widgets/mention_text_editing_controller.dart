import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/room.dart';
import '../emoji/chomp_emoticon.dart';
import '../text/composer_mentions.dart';
import '../text/mention_matcher.dart';

/// TextEditingController của ô soạn: tô màu các `@mention`, vẽ emoticon `:v`
/// thành biểu tượng, và giữ danh sách mention đã chọn từ gợi ý
/// ([pickedMentions]) khớp vị trí qua mọi lần sửa chữ.
///
/// Trong nhóm ([getRoomMembers] khác rỗng) chỉ tô những gì sẽ thực sự nhắc
/// được người — mention đã chọn, hoặc `@Tên` gõ tay thuộc đúng một người — cộng
/// `@All`/`@GIF`/`@STICKER`. Tên trùng gõ tay không được tô vì gửi đi sẽ không
/// nhắc ai. Với DM (danh sách rỗng) thì tô mọi token dạng `@tên`.
class MentionTextEditingController extends TextEditingController {
  MentionTextEditingController({required this.getRoomMembers});

  final List<RoomMember> Function() getRoomMembers;

  List<MentionSpan> _pickedMentions = const [];

  /// Mention đã chọn từ gợi ý, vị trí đúng với [text] hiện tại.
  List<MentionSpan> get pickedMentions => _pickedMentions;

  // Mọi thay đổi text (gõ, dán, `clear()`, gán `text`) đều đi qua setter này,
  // nên đây là chỗ duy nhất cần dời vị trí mention.
  @override
  set value(TextEditingValue newValue) {
    _pickedMentions = shiftPickedMentions(
      value.text,
      newValue.text,
      _pickedMentions,
    );
    super.value = newValue;
  }

  /// Ghi nhận một mention vừa chèn vào [text] — gọi SAU khi đã gán text chứa nó.
  void addPickedMention(MentionSpan mention) {
    _pickedMentions = [..._pickedMentions, mention];
    notifyListeners();
  }

  /// Trả lại mention của một nháp — gọi sau khi đã gán đúng text của nháp đó.
  void restorePickedMentions(List<MentionSpan> mentions) {
    _pickedMentions = List.of(mentions);
    notifyListeners();
  }

  /// Mention người dùng đang có trong ô soạn (đã chọn + gõ tay hợp lệ).
  List<MentionSpan> currentMentionSpans() => findMentionSpans(
    text,
    picked: _pickedMentions,
    members: getRoomMembers(),
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final text = this.text;
    if (text.isEmpty) {
      return TextSpan(text: '', style: style);
    }

    final baseStyle = style ?? const TextStyle();
    final highlights = mentionHighlightRanges();
    final spans = <InlineSpan>[];
    var lastEnd = 0;

    for (final range in highlights) {
      if (range.start > lastEnd) {
        spans.addAll(
          _plainSegment(text.substring(lastEnd, range.start), baseStyle),
        );
      }
      spans.add(
        TextSpan(
          text: range.textInside(text),
          style: baseStyle.merge(
            const TextStyle(
              color: AppColors.brandBlue,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
      lastEnd = range.end;
    }

    if (lastEnd < text.length) {
      spans.addAll(_plainSegment(text.substring(lastEnd), baseStyle));
    }

    return TextSpan(children: spans, style: baseStyle);
  }

  /// Khoảng chữ được tô màu mention, tăng dần — lớp con vẽ thêm định dạng
  /// (feature 040) dùng lại để không lệch luật tô với ô soạn thường.
  @protected
  List<TextRange> mentionHighlightRanges() => getRoomMembers().isEmpty
      ? _dmMentionRanges(text)
      : _groupMentionRanges(text);

  /// Kiểu chữ của mention trong ô soạn.
  @protected
  TextStyle mentionStyle(TextStyle base) => base.merge(
    const TextStyle(color: AppColors.brandBlue, fontWeight: FontWeight.w600),
  );

  /// Đoạn chữ không phải mention, `:v` giữ chỗ vẽ thành biểu tượng.
  @protected
  List<InlineSpan> plainSegmentSpans(String segment, TextStyle style) =>
      _plainSegment(segment, style);

  List<TextRange> _groupMentionRanges(String text) {
    final ranges = [
      for (final mention in currentMentionSpans())
        TextRange(start: mention.start, end: mention.end),
    ];
    for (final match in _presetCommandPattern.allMatches(text)) {
      final overlapsMention = ranges.any(
        (r) => r.start < match.end && match.start < r.end,
      );
      if (!overlapsMention) {
        ranges.add(TextRange(start: match.start, end: match.end));
      }
    }
    ranges.sort((a, b) => a.start.compareTo(b.start));
    return ranges;
  }

  static List<TextRange> _dmMentionRanges(String text) => [
    for (final match in _anyMentionPattern.allMatches(text))
      TextRange(start: match.start, end: match.end),
  ];

  /// Đoạn chữ không phải mention — ký tự giữ chỗ của `:v` trong đó được vẽ
  /// thành biểu tượng (xem [chompEmoticonPlaceholder]).
  List<InlineSpan> _plainSegment(String segment, TextStyle style) =>
      splitChompEmoticons(
        segment,
        style: style,
        token: chompEmoticonPlaceholder,
      );
}

final _presetCommandPattern = RegExp(
  '(?<![$mentionNameChars])@(?:All|GIF|STICKER)(?![$mentionNameChars])',
  caseSensitive: false,
);

final _anyMentionPattern = RegExp(
  '(?<![$mentionNameChars])@[$mentionNameChars]+(?![$mentionNameChars])',
);
