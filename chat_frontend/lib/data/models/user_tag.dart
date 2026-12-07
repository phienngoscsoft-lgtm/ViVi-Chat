import 'package:flutter/material.dart';

/// Feature 028 — một thẻ phân loại hội thoại, mirror `UserTagDtos.TagView`.
///
/// Thẻ thuộc về từng người dùng: tên và màu do họ tự đặt, nên UI không được
/// suy ra màu từ tên thẻ nữa mà phải đọc từ đây.
class UserTag {
  const UserTag({
    required this.id,
    required this.name,
    required this.colorHex,
    required this.orderIndex,
  });

  final String id;
  final String name;

  /// Dạng `#RRGGBB` — backend chỉ nhận đúng định dạng này.
  final String colorHex;

  /// Thứ tự người dùng tự sắp; nhỏ hơn hiện trước.
  final int orderIndex;

  /// Màu vẽ icon thẻ. Hex hỏng thì lùi về xám thay vì ném lỗi giữa lúc build.
  Color get color => parseTagColor(colorHex);

  factory UserTag.fromJson(Map<String, dynamic> json) => UserTag(
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    colorHex: (json['color'] as String?) ?? '#9E9E9E',
    orderIndex: (json['orderIndex'] as num?)?.toInt() ?? 0,
  );
}

/// `#RRGGBB` → [Color]. Trả xám khi chuỗi không hợp lệ.
Color parseTagColor(String hex) {
  final normalized = hex.replaceFirst('#', '');
  if (normalized.length != 6) return const Color(0xFF9E9E9E);
  final value = int.tryParse(normalized, radix: 16);
  if (value == null) return const Color(0xFF9E9E9E);
  return Color(0xFF000000 | value);
}

/// [Color] → `#RRGGBB` để gửi lên backend.
String tagColorToHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
