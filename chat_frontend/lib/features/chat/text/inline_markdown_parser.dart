import 'package:flutter/material.dart';

import '../../../core/text/inline_format_delimiters.dart';
import '../../../core/theme/app_colors.dart';
import '../emoji/chomp_emoticon.dart';
import 'mention_matcher.dart';
import 'mention_text.dart' show unknownMentionName;
import '../../../data/models/room.dart' show RoomMember;

const _nfcToNfdMap = {
  'á': 'a\u0301',
  'à': 'a\u0300',
  'ả': 'a\u0309',
  'ã': 'a\u0303',
  'ạ': 'a\u0323',
  'ă': 'a\u0306',
  'ắ': 'a\u0306\u0301',
  'ằ': 'a\u0306\u0300',
  'ẳ': 'a\u0306\u0309',
  'ẵ': 'a\u0306\u0303',
  'ặ': 'a\u0306\u0323',
  'â': 'a\u0302',
  'ấ': 'a\u0302\u0301',
  'ầ': 'a\u0302\u0300',
  'ẩ': 'a\u0302\u0309',
  'ẫ': 'a\u0302\u0303',
  'ậ': 'a\u0302\u0323',
  'é': 'e\u0301',
  'è': 'e\u0300',
  'ẻ': 'e\u0309',
  'ẽ': 'e\u0303',
  'ẹ': 'e\u0323',
  'ê': 'e\u0302',
  'ế': 'e\u0302\u0301',
  'ề': 'e\u0302\u0300',
  'ể': 'e\u0302\u0309',
  'ễ': 'e\u0302\u0303',
  'ệ': 'e\u0302\u0323',
  'í': 'i\u0301',
  'ì': 'i\u0300',
  'ỉ': 'i\u0309',
  'ĩ': 'i\u0303',
  'ị': 'i\u0323',
  'ó': 'o\u0301',
  'ò': 'o\u0300',
  'ỏ': 'o\u0309',
  'õ': 'o\u0303',
  'ọ': 'o\u0323',
  'ô': 'o\u0302',
  'ố': 'o\u0302\u0301',
  'ồ': 'o\u0302\u0300',
  'ổ': 'o\u0302\u0309',
  'ỗ': 'o\u0302\u0303',
  'ộ': 'o\u0302\u0323',
  'ơ': 'o\u031B',
  'ớ': 'o\u031B\u0301',
  'ờ': 'o\u031B\u0300',
  'ở': 'o\u031B\u0309',
  'ỡ': 'o\u031B\u0303',
  'ợ': 'o\u031B\u0323',
  'ú': 'u\u0301',
  'ù': 'u\u0300',
  'ủ': 'u\u0309',
  'ũ': 'u\u0303',
  'ụ': 'u\u0323',
  'ư': 'u\u031B',
  'ứ': 'u\u031B\u0301',
  'ừ': 'u\u031B\u0300',
  'ử': 'u\u031B\u0309',
  'ữ': 'u\u031B\u0303',
  'ự': 'u\u031B\u0323',
  'ý': 'y\u0301',
  'ỳ': 'y\u0300',
  'ỷ': 'y\u0309',
  'ỹ': 'y\u0303',
  'ỵ': 'y\u0323',

  'Á': 'A\u0301',
  'À': 'A\u0300',
  'Ả': 'A\u0309',
  'Ã': 'A\u0303',
  'Ạ': 'A\u0323',
  'Ă': 'A\u0306',
  'Ắ': 'A\u0306\u0301',
  'Ằ': 'A\u0306\u0300',
  'Ẳ': 'A\u0306\u0309',
  'Ẵ': 'A\u0306\u0303',
  'Ặ': 'A\u0306\u0323',
  'Â': 'A\u0302',
  'Ấ': 'A\u0302\u0301',
  'Ầ': 'A\u0302\u0300',
  'Ẩ': 'A\u0302\u0309',
  'Ẫ': 'A\u0302\u0303',
  'Ậ': 'A\u0302\u0323',
  'É': 'E\u0301',
  'È': 'E\u0300',
  'Ẻ': 'E\u0309',
  'Ẽ': 'E\u0303',
  'Ẹ': 'E\u0323',
  'Ê': 'E\u0302',
  'Ế': 'E\u0302\u0301',
  'Ề': 'E\u0302\u0300',
  'Ể': 'E\u0302\u0309',
  'Ễ': 'E\u0302\u0303',
  'Ệ': 'E\u0302\u0323',
  'Í': 'I\u0301',
  'Ì': 'I\u0300',
  'Ỉ': 'I\u0309',
  'Ĩ': 'I\u0303',
  'Ị': 'I\u0323',
  'Ó': 'O\u0301',
  'Ò': 'O\u0300',
  'Ỏ': 'O\u0309',
  'Õ': 'O\u0303',
  'Ọ': 'O\u0323',
  'Ô': 'O\u0302',
  'Ố': 'O\u0302\u0301',
  'Ồ': 'O\u0302\u0300',
  'Ổ': 'O\u0302\u0309',
  'Ỗ': 'O\u0302\u0303',
  'Ộ': 'O\u0302\u0323',
  'Ơ': 'O\u031B',
  'Ớ': 'O\u031B\u0301',
  'Ờ': 'O\u031B\u0300',
  'Ở': 'O\u031B\u0309',
  'Ỡ': 'O\u031B\u0303',
  'Ợ': 'O\u031B\u0323',
  'Ú': 'U\u0301',
  'Ù': 'U\u0300',
  'Ủ': 'U\u0309',
  'Ũ': 'U\u0303',
  'Ụ': 'U\u0323',
  'Ư': 'U\u031B',
  'Ứ': 'U\u031B\u0301',
  'Ừ': 'U\u031B\u0300',
  'Ử': 'U\u031B\u0309',
  'Ữ': 'U\u031B\u0303',
  'Ự': 'U\u031B\u0323',
  'Ý': 'Y\u0301',
  'Ỳ': 'Y\u0300',
  'Ỷ': 'Y\u0309',
  'Ỹ': 'Y\u0303',
  'Ỵ': 'Y\u0323',
};

String toNfd(String nfc) {
  var res = nfc;
  _nfcToNfdMap.forEach((k, v) {
    res = res.replaceAll(k, v);
  });
  return res;
}

List<InlineSpan> parseInlineMarkdown(
  String raw, {
  required TextStyle base,
  List<String> mentionNames = const [],
  List<RoomMember> roomMembers = const [],
}) {
  if (raw.isEmpty) return const [];

  return _parseWithPattern(
    raw,
    base: base,
    pattern: _buildInlinePattern(mentionNames),
    roomMembers: roomMembers,
  );
}

/// Bộ nhận diện token KHÔNG phải định dạng — link, `<@userId>`, `@Tên`,
/// emoticon `:v` — cho tin mang định dạng kiểu mới (feature 040).
///
/// Tin kiểu mới không áp luật cặp dấu: dấu `*`, `_` trong chữ là dấu người gửi
/// cố ý giữ. Dựng regex một lần cho cả tin vì một tin có thể có nhiều đoạn kiểu.
class InlineTokenizer {
  InlineTokenizer({List<String> mentionNames = const []})
    : _pattern = _buildInlinePattern(mentionNames, withDelimiters: false);

  final RegExp _pattern;

  /// Vị trí các token trong [raw] — để ranh giới đoạn kiểu không cắt ngang token.
  Iterable<Match> matches(String raw) => _pattern.allMatches(raw);

  /// Span của [raw]: chữ thường mang [base], token vẽ như trong tin kiểu cũ.
  List<InlineSpan> spans(
    String raw, {
    required TextStyle base,
    List<RoomMember> roomMembers = const [],
  }) {
    if (raw.isEmpty) return const [];
    return _parseWithPattern(
      raw,
      base: base,
      pattern: _pattern,
      roomMembers: roomMembers,
    );
  }
}

/// 4 nhóm bắt không bao giờ khớp, thế chỗ 4 cặp dấu định dạng để số thứ tự
/// nhóm của link/mention/emoticon giữ nguyên — [_parseWithPattern] đọc theo số.
const _neverMatchingDelimiterGroups = '((?!))|((?!))|((?!))|((?!))';

RegExp _buildInlinePattern(
  List<String> mentionNames, {
  bool withDelimiters = true,
}) {
  final cleanNames = mentionNames
      .where((name) => name.trim().isNotEmpty)
      .toSet();

  final expandedNames = <String>{};
  for (final name in cleanNames) {
    expandedNames.add(name);
    expandedNames.add(toNfd(name));
  }

  final escapedNames = expandedNames.map(escapeMentionName).toList()
    ..sort((a, b) => b.length.compareTo(a.length));

  final alternatives = ['All', 'GIF', 'STICKER', ...escapedNames];
  final mentionPattern =
      '(?<![$mentionNameChars])(@(?:${alternatives.join('|')}))(?![$mentionNameChars])';

  final delimiterAlternatives = withDelimiters
      ? inlineFormatDelimiterAlternatives
      : _neverMatchingDelimiterGroups;

  return RegExp(
    '$delimiterAlternatives'
    r'|(https?://[^\s]+)'
    r'|<@([a-zA-Z0-9_-]+)>'
    '|$mentionPattern'
    '|($standaloneChompEmoticonSource)',
    caseSensitive: false,
    unicode: true,
  );
}

/// Quét một lượt [raw] theo [pattern] và dựng span cho từng đoạn khớp.
///
/// Với `*`, `_`, `~` — hàm gọi lại chính nó trên phần nội dung bên trong cặp
/// dấu, lấy style đã merge làm [base], nhờ đó `*_đậm nghiêng_*` ra đúng cả hai
/// định dạng thay vì hiển thị lẫn dấu phân cách. Đệ quy luôn dừng vì nội dung
/// bên trong ngắn hơn đoạn khớp ít nhất 2 ký tự (hai dấu phân cách bị bóc ra).
/// Riêng `` ` `` không đệ quy: nội dung code phải giữ nguyên văn.
List<InlineSpan> _parseWithPattern(
  String raw, {
  required TextStyle base,
  required RegExp pattern,
  required List<RoomMember> roomMembers,
}) {
  final spans = <InlineSpan>[];
  var lastEnd = 0;

  void addNested(String inner, TextStyle decoration) {
    spans.addAll(
      _parseWithPattern(
        inner,
        base: base.merge(decoration),
        pattern: pattern,
        roomMembers: roomMembers,
      ),
    );
  }

  for (final m in pattern.allMatches(raw)) {
    if (m.start > lastEnd) {
      spans.add(TextSpan(text: raw.substring(lastEnd, m.start), style: base));
    }
    final code = m.group(1);
    final bold = m.group(2);
    final italic = m.group(3);
    final strike = m.group(4);
    final link = m.group(5);
    final idMention = m.group(6);
    final mention = m.group(7);
    final chompEmoticon = m.group(8);
    if (code != null) {
      spans.add(
        TextSpan(
          text: code,
          style: base.merge(
            const TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
              backgroundColor: Color(0x14000000),
            ),
          ),
        ),
      );
    } else if (bold != null) {
      addNested(bold, const TextStyle(fontWeight: FontWeight.bold));
    } else if (italic != null) {
      addNested(italic, const TextStyle(fontStyle: FontStyle.italic));
    } else if (strike != null) {
      addNested(
        strike,
        const TextStyle(decoration: TextDecoration.lineThrough),
      );
    } else if (link != null) {
      spans.add(
        TextSpan(
          text: link,
          style: base.merge(
            TextStyle(
              color: _accentOn(base),
              decoration: TextDecoration.underline,
              decorationColor: _accentOn(base),
            ),
          ),
        ),
      );
    } else if (idMention != null) {
      final member = roomMembers
          .where((m) => m.userId == idMention)
          .firstOrNull;
      final displayName = member?.displayName ?? unknownMentionName;
      spans.add(
        TextSpan(
          text: '@$displayName',
          style: base.merge(
            TextStyle(color: _accentOn(base), fontWeight: FontWeight.w600),
          ),
        ),
      );
    } else if (mention != null) {
      spans.add(
        TextSpan(
          text: mention,
          style: base.merge(
            TextStyle(color: _accentOn(base), fontWeight: FontWeight.w600),
          ),
        ),
      );
    } else if (chompEmoticon != null) {
      spans.add(chompEmoticonSpan(base));
    }
    lastEnd = m.end;
  }
  if (lastEnd < raw.length) {
    spans.add(TextSpan(text: raw.substring(lastEnd), style: base));
  }
  return spans;
}

/// Màu link / tên được nhắc. Trên bong bóng đặc màu thương hiệu chữ đã là
/// trắng — tô link xanh sẽ chìm vào nền, nên giữ trắng và dựa vào gạch chân /
/// chữ đậm để phân biệt.
Color _accentOn(TextStyle base) => base.color == AppColors.onBubbleMeSolid
    ? AppColors.onBubbleMeSolid
    : AppColors.brandBlue;
