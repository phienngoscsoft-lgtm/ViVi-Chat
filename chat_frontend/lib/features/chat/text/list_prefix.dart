import '../../../core/text/text_format_tokens.dart';

/// Tiền tố chữ thật của mục danh sách (feature 040, research QĐ-03).
///
/// Ký hiệu đầu dòng nằm NGAY TRONG chữ của tin, nên app bản cũ, thông báo đẩy,
/// "Sao chép" và tìm kiếm tự thấy "•"/"1." mà không cần biết gì về định dạng.
/// App bản mới bóc tiền tố này ra và tự vẽ ký hiệu với thụt lề treo.
///
/// Dạng: `"    " × (cấp − 1)` + ký hiệu + một dấu cách.

/// Một bậc thụt lề — dấu cách thường để dán sang app khác không ra ký tự lạ.
const String kListIndentUnit = '    ';

/// Ký hiệu gạch đầu dòng theo cấp 1..3. Tránh `▪` (U+25AA): có biến thể emoji,
/// mà theme có font emoji trong chuỗi fallback nên dễ bị vẽ thành emoji.
const List<String> _bulletMarkers = ['•', '◦', '–'];

String bulletMarkerFor(int level) =>
    _bulletMarkers[(level - kMinListLevel).clamp(0, _bulletMarkers.length - 1)];

String orderedMarkerFor(int number) => '$number.';

/// Tiền tố đầy đủ của một mục danh sách.
String listPrefixFor(ListType type, int level, {int number = 1}) {
  final marker = type == ListType.bullet
      ? bulletMarkerFor(level)
      : orderedMarkerFor(number);
  return '${kListIndentUnit * (level - kMinListLevel)}$marker ';
}

/// Tiền tố đọc được ở đầu một dòng.
class ParsedListPrefix {
  const ParsedListPrefix({
    required this.level,
    required this.marker,
    required this.length,
  });

  /// Cấp suy từ độ thụt.
  final int level;

  /// Ký hiệu như người gửi thấy (`•`, `2.`…).
  final String marker;

  /// Số code unit của cả tiền tố, kể cả dấu cách cuối.
  final int length;
}

final _listPrefixPattern = RegExp(r'^((?: {4}){0,2})(•|◦|–|\d{1,3}\.) ');

/// Đọc tiền tố ở đầu [line]; `null` khi dòng không bắt đầu bằng tiền tố hợp lệ
/// (dữ liệu lệch — dòng được vẽ như chữ thường, data-model §1.2).
ParsedListPrefix? parseListPrefix(String line) {
  final match = _listPrefixPattern.firstMatch(line);
  if (match == null) return null;
  return ParsedListPrefix(
    level: match.group(1)!.length ~/ kListIndentUnit.length + kMinListLevel,
    marker: match.group(2)!,
    length: match.end,
  );
}

/// Số thứ tự đúng của từng dòng đánh số, theo luật: dòng không phải danh sách
/// làm đứt mọi cấp; mục cấp cha làm cấp con đếm lại từ 1; mục gạch đầu dòng
/// làm đứt dãy số cùng cấp.
///
/// [listTypeAndLevelOfLine] trả `null` cho dòng thường.
Map<int, int> orderedNumbersByLine(
  int lineCount,
  ({ListType type, int level})? Function(int line) listTypeAndLevelOfLine,
) {
  final countersByLevel = List<int>.filled(kMaxListLevel + 1, 0);
  final numbers = <int, int>{};
  for (var line = 0; line < lineCount; line++) {
    final entry = listTypeAndLevelOfLine(line);
    if (entry == null) {
      countersByLevel.fillRange(0, countersByLevel.length, 0);
      continue;
    }
    for (var deeper = entry.level + 1; deeper <= kMaxListLevel; deeper++) {
      countersByLevel[deeper] = 0;
    }
    if (entry.type == ListType.ordered) {
      numbers[line] = ++countersByLevel[entry.level];
    } else {
      countersByLevel[entry.level] = 0;
    }
  }
  return numbers;
}
