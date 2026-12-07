/// Logic khớp @mention dùng chung cho toàn feature chat.
///
/// Tách riêng vì cùng một quy tắc "một chuỗi `@tên` có phải mention hợp lệ hay
/// không" được dùng ở 2 nơi khác nhau:
///   - Hiển thị: [parseInlineMarkdown] highlight `@tên` trong bong bóng.
///   - Thông báo: bộ lắng nghe tin đến quyết định người dùng có bị nhắc không.
///
/// Quy tắc cốt lõi: mention phải đứng ở **ranh giới từ** — `@` không được nằm
/// giữa một từ/email (vd `a@b`) và tên không được chỉ là tiền tố của một tên dài
/// hơn (`@An` KHÔNG khớp trong `@Ana`). Đây là lý do phải dùng ranh giới thay vì
/// so khớp chuỗi con `contains`.
library;

/// Tập ký tự được coi là thuộc "tên" trong một mention — chữ Latin, chữ số,
/// gạch dưới và toàn bộ ký tự có dấu tiếng Việt. Dùng để dựng lookbehind /
/// lookahead ranh giới. `\w` của Dart chỉ gồm `[A-Za-z0-9_]` nên phải liệt kê
/// tường minh các ký tự tiếng Việt.
const String mentionNameChars =
    r'a-zA-Z0-9_'
    'ÀÁÂÃÈÉÊÌÍÒÓÔÕÙÚĂĐĨŨƠ'
    'àáâãèéêìíòóôõùúăđĩũơ'
    'ƯĂÂÊÔƠưăâêôơ'
    'ÝỲỶỸỴýỳỷỹỵ'
    'ẠẢẤẦẨẪẬẮẰẲẴẶẸẺẼẾỀỂỄỆ'
    'ạảấầẩẫậắằẳẵặẹẻẽếềểễệ'
    'ỈỊỌỎỐỒỔỖỘỚỜỞỠỢỤỦỨỪỬỮỰ'
    'ỉịọỏốồổỗộớờởỡợụủứừửữự';

/// Escape [name] để nhúng an toàn vào regex, đồng thời cho phép khoảng trắng
/// trong tên khớp linh hoạt (một hoặc nhiều space) — tên hiển thị có thể chứa
/// dấu cách như "Nguyễn Văn A".
String escapeMentionName(String name) {
  final escaped = RegExp.escape(name.trim());
  return escaped.replaceAll(RegExp(r'\s+'), r'\s+');
}

/// [text] có nhắc đến [name] như một mention hợp lệ (đúng ranh giới từ) không?
///
/// So khớp không phân biệt hoa/thường. Trả về `false` nếu [name] rỗng.
///
/// Ví dụ với name = "An":
///   "chào @An nhé"  → true
///   "@Ana ơi"        → false  (An chỉ là tiền tố)
///   "email a@an.com" → false  (@ nằm giữa từ)
bool textMentionsName(String text, String name) {
  final trimmed = name.trim();
  if (text.isEmpty || trimmed.isEmpty) return false;

  final pattern = RegExp(
    '(?<![$mentionNameChars])@${escapeMentionName(trimmed)}(?![$mentionNameChars])',
    caseSensitive: false,
    unicode: true,
  );
  return pattern.hasMatch(text);
}
