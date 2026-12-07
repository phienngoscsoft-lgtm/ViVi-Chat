import 'chomp_emoticon.dart';

final RegExp _letterOrDigit = RegExp(r'\p{L}|\p{N}', unicode: true);

/// Cờ quốc gia (🇻🇳) ghép từ hai ký tự Regional Indicator — không thuộc nhóm
/// Extended_Pictographic nên phải nhận diện riêng.
final RegExp _emoji = RegExp(
  // Lint chưa biết thuộc tính Extended_Pictographic nên báo sai cú pháp; cả
  // Dart VM lẫn trình duyệt đều chạy được (có test đi kèm).
  // ignore: valid_regexps
  r'\p{Extended_Pictographic}|\p{Regional_Indicator}',
  unicode: true,
);

/// Tin nhắn chỉ gồm emoji (được vẽ cỡ lớn trong bong bóng chat).
///
/// Phải CÓ ít nhất một emoji, không chỉ là "không có chữ và số": tin toàn dấu
/// câu như "." hay ". ," cũng không có chữ, nếu coi là emoji thì dấu chấm bị
/// phóng to gấp đôi cỡ chữ thường.
///
/// Emoticon `:v` đứng riêng được vẽ thành biểu tượng ([ChompEmoticon]) nên tính
/// như một emoji, dù bản thân nó có chữ `v`.
bool isEmojiOnlyText(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return false;
  final withoutChomp = trimmed.replaceAll(standaloneChompEmoticonPattern, '');
  if (_letterOrDigit.hasMatch(withoutChomp)) return false;
  final hasChomp = withoutChomp.length < trimmed.length;
  return hasChomp || _emoji.hasMatch(withoutChomp);
}
