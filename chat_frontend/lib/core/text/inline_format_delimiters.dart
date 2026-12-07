/// Luật về 4 cặp dấu định dạng inline (`*đậm*`, `_nghiêng_`, `~gạch~`,
/// `` `code` ``) — nguồn chân lý DUY NHẤT phía client.
///
/// Nằm ở `core/` vì cả hai phía đều cần: tầng `data` bóc dấu cho các chuỗi xem
/// trước, tầng `features` dựng span rich text từ cùng bộ luật. Đặt ở một trong
/// hai tầng kia sẽ tạo phụ thuộc ngược.
library;

/// Ký tự thuộc về một từ: chữ (kèm dấu tổ hợp của dạng NFD), chữ số, gạch dưới.
const _wordChars = r'\p{L}\p{M}\p{N}_';

/// `*`, `_`, `~` chỉ là dấu định dạng khi đứng ở ranh giới từ — phía ngoài cặp
/// dấu không được dính ký tự từ. Thiếu luật này thì tên biến, tên file kiểu
/// `NGO_VAN_PHIEN`, `APNS_KEY_ID` hay phép tính `2*3*4` bị nuốt mất dấu.
const _notAfterWord = '(?<![$_wordChars])';
const _notBeforeWord = '(?![$_wordChars])';

/// 4 cặp dấu, mỗi cặp một nhóm bắt giữ nội dung bên trong. Thứ tự nhóm 1..4 là
/// code / đậm / nghiêng / gạch ngang — bên dùng phải giữ đúng thứ tự này.
///
/// Dùng `\p{…}` nên RegExp chứa chuỗi này BẮT BUỘC bật `unicode: true`; không
/// bật thì `\p{L}` bị hiểu thành chữ `p{L}` thường và luật ranh giới từ mất tác
/// dụng mà không báo lỗi.
const inlineFormatDelimiterAlternatives =
    r'`([^`\n]+)`'
    '|$_notAfterWord'
    r'\*(?!\s)([^*\n]*[^\s*]|[^\s*])\*'
    '$_notBeforeWord'
    '|$_notAfterWord'
    r'_(?!\s)([^_\n]*[^\s_]|[^\s_])_'
    '$_notBeforeWord'
    '|$_notAfterWord'
    r'~(?!\s)([^~\n]*[^\s~]|[^\s~])~'
    '$_notBeforeWord';

final _formatDelimiterPattern = RegExp(
  inlineFormatDelimiterAlternatives,
  unicode: true,
);

/// Bóc dấu định dạng khỏi [raw], giữ nguyên nội dung: `*_xin chào_*` → `xin chào`.
///
/// Dùng cho những chỗ hiển thị văn bản thuần, không dựng được rich text — dòng
/// xem trước hội thoại, nội dung thông báo, panel trích dẫn tin trả lời. Ở đó
/// dấu `*`, `_` lộ ra như rác chữ.
///
/// Lặp tới khi chuỗi không đổi để bóc được cả nhiều tầng lồng nhau; mỗi lượt
/// chuỗi ngắn đi nên vòng lặp luôn dừng.
String stripInlineMarkdown(String raw) {
  if (raw.isEmpty) return raw;

  var result = raw;
  while (true) {
    final stripped = result.replaceAllMapped(
      _formatDelimiterPattern,
      (m) => m.group(1) ?? m.group(2) ?? m.group(3) ?? m.group(4)!,
    );
    if (stripped == result) return result;
    result = stripped;
  }
}

final _anyFormatDelimiterPattern = RegExp(
  inlineFormatDelimiterAlternatives,
  unicode: true,
);

/// Chữ có ít nhất một cặp dấu định dạng hay không. Tin định dạng kiểu mới
/// (feature 040) có chữ như vậy phải kèm `format` rỗng để người nhận không hiểu
/// nhầm dấu người gửi cố ý giữ thành chữ đậm.
bool containsInlineMarkdown(String raw) =>
    _anyFormatDelimiterPattern.hasMatch(raw);
