/// Đổi emoticon gõ bằng bàn phím (`:)`, `:((`, `<3`…) thành emoji ngay trong ô
/// soạn — thói quen quen thuộc từ Zalo/Viber.
///
/// Tách khỏi widget vì cùng một bộ luật được dùng ở hai thời điểm khác nhau:
///   - Lúc gõ: [EmoticonInputFormatter] gắn vào `TextField` của composer.
///   - Lúc gửi: [replaceStandaloneEmoticons] chốt nốt emoticon cuối câu mà
///     người dùng chưa gõ khoảng trắng phía sau (`hí hí :)` rồi bấm Gửi).
library;

import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../emoji/chomp_emoticon.dart';

/// Emoticon → emoji. Khoá viết thường; tra cứu không phân biệt hoa/thường nên
/// `:D` và `:d` cho cùng một emoji.
///
/// Bảng cố tình giữ hẹp ở những tổ hợp đã thành quy ước chat: mỗi khoá thêm vào
/// là một chuỗi ký tự người dùng **mất khả năng gõ như văn bản thường**. Vì vậy
/// không có `8)` hay `b)` (đụng cách đánh số danh sách "7) …, 8) …").
const Map<String, String> emoticonEmojis = {
  // Vui
  ':)': '🙂', ':-)': '🙂', '=)': '🙂',
  ':))': '😆', '=))': '🤣',
  ':d': '😄', ':-d': '😄', '=d': '😄',
  'xd': '😆',
  '^^': '😊', '^_^': '😊',
  ':3': '😺',

  // Trêu, nháy mắt
  ';)': '😉', ';-)': '😉',
  ':p': '😛', ':-p': '😛', '=p': '😛',
  ';p': '😜',
  // Không có emoji Unicode cho `:v` (mặt há miệng kiểu Zalo) → ô soạn giữ một
  // ký tự giữ chỗ được vẽ thành biểu tượng riêng, gửi đi vẫn là chữ `:v`.
  chompEmoticonText: chompEmoticonPlaceholder,

  // Buồn
  ':(': '🙁', ':-(': '🙁', '=(': '🙁',
  ':((': '😭', '=((': '😭',
  ":'(": '😢',
  't_t': '😭',

  // Ngạc nhiên, trung tính
  ':o': '😮', ':-o': '😮',
  ':|': '😐', ':-|': '😐',
  '-_-': '😑',
  ':/': '😕', ':-/': '😕', r':\': '😕',

  // Giận
  '>:(': '😠',
  ':@': '😡',

  // Yêu
  ':*': '😘', ':-*': '😘',
  '<3': '❤️', '</3': '💔',

  // Khác
  '8-)': '😎', 'b-)': '😎',
  '(y)': '👍', '(n)': '👎',
};

/// [candidate] có phải phần đầu của một emoticon nào đó không (kể cả khi đã là
/// emoticon hoàn chỉnh)? Dùng để biết một ký tự vừa gõ có thể kéo dài emoticon
/// vừa đổi thành bản dài hơn hay không (`:)` + `)` → `:))`).
bool _canGrowIntoEmoticon(String candidate) =>
    emoticonEmojis.keys.any((emoticon) => emoticon.startsWith(candidate));

/// Có emoticon nào dài hơn mà bắt đầu bằng [emoticon] không (`:)` → `:))`).
bool _hasLongerEmoticonStartingWith(String emoticon) => emoticonEmojis.keys.any(
  (other) => other.length > emoticon.length && other.startsWith(emoticon),
);

final int _longestEmoticonLength = emoticonEmojis.keys
    .map((emoticon) => emoticon.length)
    .reduce(math.max);

final int _shortestEmoticonLength = emoticonEmojis.keys
    .map((emoticon) => emoticon.length)
    .reduce(math.min);

/// Ký tự ngay trước emoticon phải là khoảng trắng (hoặc emoticon nằm ở đầu
/// chuỗi). Không có luật này thì `http://` thành `http😕` và `a:)` thành `a🙂`.
bool _isBoundary(String char) => char.trim().isEmpty;

typedef _EmoticonMatch = ({int start, int end, String emoticon, String emoji});

/// Emoticon kết thúc đúng tại [end] trong [text], hoặc `null` nếu không có.
/// Duyệt từ dài tới ngắn để `>:(` thắng `:(` và `:))` thắng `:)`.
_EmoticonMatch? _emoticonEndingAt(String text, int end) {
  final maxLength = math.min(_longestEmoticonLength, end);
  for (var length = maxLength; length >= _shortestEmoticonLength; length--) {
    final start = end - length;
    if (start > 0 && !_isBoundary(text[start - 1])) continue;

    final emoticon = text.substring(start, end).toLowerCase();
    final emoji = emoticonEmojis[emoticon];
    if (emoji == null) continue;
    return (start: start, end: end, emoticon: emoticon, emoji: emoji);
  }
  return null;
}

/// Kết quả đổi emoticon: giá trị mới của ô soạn + emoticon gốc và vị trí kết
/// thúc của emoji trong text mới — [EmoticonInputFormatter] cần hai thông tin
/// sau để hoàn nguyên khi người dùng gõ tiếp cho emoticon dài ra.
typedef EmoticonConversion = ({
  TextEditingValue value,
  String emoticon,
  String emoji,
  int emojiEnd,
});

/// Đổi emoticon người dùng vừa gõ xong (ngay trước con trỏ) thành emoji;
/// `null` = không có gì để đổi.
///
/// Hai vị trí được xét:
///   1. Emoticon kết thúc ngay tại con trỏ → đổi liền, thấy emoji ngay khi gõ.
///   2. Con trỏ vừa đi qua dấu cách / xuống dòng → chốt emoticon đứng trước nó.
///      Nhánh này lo phần bàn phím có vùng composing (xem [EmoticonInputFormatter])
///      và text dán vào.
EmoticonConversion? convertEmoticonBeforeCaret(TextEditingValue value) {
  final selection = value.selection;
  if (!selection.isValid || !selection.isCollapsed) return null;

  final caret = selection.baseOffset;
  if (caret <= 0 || caret > value.text.length) return null;
  final beforeCaret = value.text.substring(0, caret);

  final atCaret = _emoticonEndingAt(beforeCaret, caret);
  if (atCaret != null) return _replace(value, atCaret);

  if (!_isBoundary(beforeCaret[caret - 1])) return null;
  final beforeSeparator = _emoticonEndingAt(beforeCaret, caret - 1);
  return beforeSeparator == null ? null : _replace(value, beforeSeparator);
}

EmoticonConversion _replace(TextEditingValue value, _EmoticonMatch match) {
  final emojiEnd = match.start + match.emoji.length;
  final caret =
      value.selection.baseOffset -
      (match.end - match.start) +
      match.emoji.length;
  return (
    value: TextEditingValue(
      text: value.text.replaceRange(match.start, match.end, match.emoji),
      selection: TextSelection.collapsed(offset: caret),
    ),
    emoticon: match.emoticon,
    emoji: match.emoji,
    emojiEnd: emojiEnd,
  );
}

/// Mọi emoticon đứng riêng thành một "từ" (hai đầu là khoảng trắng hoặc biên
/// chuỗi), dài trước ngắn sau để `:))` không bị khớp thành `:)`.
final RegExp _standaloneEmoticonPattern = RegExp(
  '(?<![^\\s])(?:${(emoticonEmojis.keys.toList()..sort((a, b) => b.length.compareTo(a.length))).map(RegExp.escape).join('|')})(?![^\\s])',
  caseSensitive: false,
);

/// Đổi mọi emoticon đứng riêng trong [text] thành emoji.
///
/// Dùng ở bước gửi: emoticon cuối câu chưa có khoảng trắng phía sau nên chưa
/// được [EmoticonInputFormatter] chốt, nhưng người dùng vẫn mong nó thành emoji
/// trong tin đã gửi.
String replaceStandaloneEmoticons(String text) {
  if (text.isEmpty) return text;
  return text.replaceAllMapped(
    _standaloneEmoticonPattern,
    (match) => emoticonEmojis[match[0]!.toLowerCase()]!,
  );
}

/// Nội dung tin gửi đi từ text ô soạn: chốt nốt emoticon chưa đổi
/// ([replaceStandaloneEmoticons]) rồi trả ký tự giữ chỗ của `:v` về chữ `:v`
/// — ký tự đó chỉ có nghĩa trong ô soạn của app.
String messageTextFromComposer(String composerText) =>
    expandChompPlaceholders(replaceStandaloneEmoticons(composerText));

/// Đổi emoticon thành emoji ngay khi gõ. Gắn vào `inputFormatters` của ô soạn.
///
/// **Có trạng thái** — phải giữ cùng một instance qua các lần build (field của
/// `State`, không phải `const` dựng lại trong `build`), nếu không sẽ mất khả
/// năng hoàn nguyên emoticon vừa đổi.
///
/// Vì sao cần hoàn nguyên: `:)` được đổi ngay thành 🙂 để người gõ thấy kết quả
/// tức thì, nhưng như vậy `:))` sẽ không bao giờ gõ tới được. Nên khi ký tự vừa
/// gõ có thể kéo dài emoticon vừa đổi (`:)` + `)`), emoji được trả về thành text
/// gốc rồi cho chạy lại luật đổi — người dùng thấy 🙂 nhảy sang 😆.
class EmoticonInputFormatter extends TextInputFormatter {
  EmoticonInputFormatter();

  /// Lần đổi gần nhất, hoặc `null` khi lần sửa vừa rồi không đổi gì.
  EmoticonConversion? _lastConversion;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Chỉ đổi khi text dài thêm. Xoá lùi vào giữa một emoticon không được biến
    // nó thành emoji — lúc đó người dùng đang sửa, không phải đang gõ.
    if (newValue.text.length <= oldValue.text.length) {
      _lastConversion = null;
      return newValue;
    }

    // Bàn phím đang gõ dở một từ (IME tiếng Việt, gợi ý từ của Gboard): sửa
    // text lúc này làm hỏng vùng composing. Đợi bàn phím chốt từ — thường xảy
    // ra ngay khi gõ dấu cách, và nhánh ranh giới sẽ đổi ở bước đó. Ngoại lệ
    // duy nhất: vùng gõ dở chỉ là phần đuôi của emoticon vừa gõ xong.
    if (!newValue.composing.isCollapsed) {
      final conversion = _convertEmoticonBeingComposed(newValue);
      _lastConversion = conversion;
      return conversion?.value ?? newValue;
    }

    final typing = _restoreEmojiBeingExtended(oldValue, newValue) ?? newValue;
    final conversion = convertEmoticonBeforeCaret(typing);
    _lastConversion = conversion;
    return conversion?.value ?? typing;
  }

  /// Đổi emoticon đang nằm trong vùng gõ dở của bàn phím; `null` = để nguyên.
  ///
  /// Bàn phím Android (Gboard, VBoard…) giữ chữ cái vừa gõ ở trạng thái gõ dở
  /// tới khi có dấu cách: gõ `:v` thì `v` còn gạch chân, nên nếu đợi thì người
  /// dùng chỉ thấy chữ `:v` thô. Chỉ đổi khi cả ba điều kiện đúng — khi đó việc
  /// sửa chỉ đụng vào chính emoticon, không đụng chữ đang ghép dấu:
  ///   - vùng gõ dở kết thúc ngay tại con trỏ và nằm gọn trong emoticon;
  ///   - emoticon kết thúc tại con trỏ (cùng luật ranh giới như lúc gõ thường);
  ///   - emoticon không phải phần đầu của emoticon dài hơn — gõ dở `:-` thì
  ///     chưa biết người dùng định gõ gì.
  /// Giá trị trả về đã bỏ vùng gõ dở, nên bàn phím bắt đầu từ mới sau emoji.
  EmoticonConversion? _convertEmoticonBeingComposed(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) return null;
    final caret = selection.baseOffset;
    if (caret <= 0 || caret > value.text.length) return null;
    if (value.composing.end != caret) return null;

    final match = _emoticonEndingAt(value.text.substring(0, caret), caret);
    if (match == null || value.composing.start < match.start) return null;
    if (_hasLongerEmoticonStartingWith(match.emoticon)) return null;
    return _replace(value, match);
  }

  /// Trả emoji của lần đổi trước về emoticon gốc khi ký tự vừa gõ nối vào nó
  /// tạo thành phần đầu của một emoticon dài hơn; `null` = không có gì để hoàn
  /// nguyên (giữ nguyên emoji đã đổi).
  TextEditingValue? _restoreEmojiBeingExtended(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final last = _lastConversion;
    if (last == null) return null;

    // Ký tự phải được gõ nối ngay sau emoji vừa đổi — gõ ở chỗ khác thì emoji
    // đó đã là kết quả người dùng chấp nhận.
    final emojiStart = last.emojiEnd - last.emoji.length;
    if (emojiStart < 0 ||
        oldValue.text.length < last.emojiEnd ||
        oldValue.text.substring(emojiStart, last.emojiEnd) != last.emoji) {
      return null;
    }
    final caret = newValue.selection.baseOffset;
    if (!newValue.selection.isCollapsed ||
        caret <= last.emojiEnd ||
        caret > newValue.text.length) {
      return null;
    }

    final typed = newValue.text.substring(last.emojiEnd, caret);
    if (!_canGrowIntoEmoticon('${last.emoticon}$typed'.toLowerCase())) {
      return null;
    }

    final shift = last.emoticon.length - last.emoji.length;
    return TextEditingValue(
      text: newValue.text.replaceRange(
        emojiStart,
        last.emojiEnd,
        last.emoticon,
      ),
      selection: TextSelection.collapsed(offset: caret + shift),
    );
  }
}
