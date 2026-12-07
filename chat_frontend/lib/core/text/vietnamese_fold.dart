/// Chuẩn hoá chuỗi để so khớp không phân biệt hoa thường và dấu tiếng Việt:
/// "Hợp Đồng" → "hop dong".
///
/// Dùng cho tìm kiếm phía client (vd lọc tên tệp trên máy). Tìm kiếm phía
/// server có hàm chuẩn hoá riêng trong Postgres.
String foldVietnamese(String input) {
  final lower = input.toLowerCase();
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_foldedChars[char] ?? char);
  }
  return buffer.toString();
}

const _accentGroups = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};

final Map<String, String> _foldedChars = {
  for (final group in _accentGroups.entries)
    for (final accented in group.value.split('')) accented: group.key,
};
