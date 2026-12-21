import 'package:flutter/material.dart';

/// Render emoji bằng image **Microsoft Fluent UI Emoji 3D** (CDN jsdelivr).
/// Đẹp hơn fallback font của OS và deterministic — không phụ thuộc font emoji
/// hệ thống (Flutter Web CanvasKit hay render outline Material trước khi
/// font Apple/Segoe load xong).
///
/// Repo Fluent dùng tên emoji (không phải codepoint) làm filename, nên cần
/// hard-code map cho từng emoji muốn dùng. Hiện chỉ phục vụ 6 emoji preset
/// của Quick Like / Reaction picker — thêm emoji khác thì bổ sung [_fluentPath].
///
/// Mạng lỗi hoặc emoji không nằm trong map → fallback [Text] để vẫn đọc được.
class EmojiImage extends StatelessWidget {
  const EmojiImage({super.key, required this.emoji, required this.size});

  final String emoji;
  final double size;

  static const _cdnBase =
      'https://cdn.jsdelivr.net/gh/microsoft/fluentui-emoji@main/assets';

  /// Map emoji → path tương đối trong repo `microsoft/fluentui-emoji`.
  static const Map<String, String> _fluentPath = {
    // 👍 có biến thể tông màu da nên cây thư mục khác 5 emoji còn lại:
    // .../Default/3D/..._default.png (không phải .../3D/....png → tránh 404).
    '👍': 'Thumbs up/Default/3D/thumbs_up_3d_default.png',
    '❤️': 'Red heart/3D/red_heart_3d.png',
    '😆': 'Grinning squinting face/3D/grinning_squinting_face_3d.png',
    '😮': 'Face with open mouth/3D/face_with_open_mouth_3d.png',
    '😢': 'Crying face/3D/crying_face_3d.png',
    '😠': 'Angry face/3D/angry_face_3d.png',
    '😂': 'Face with tears of joy/3D/face_with_tears_of_joy_3d.png',
    '😡': 'Pouting face/3D/pouting_face_3d.png',
  };

  String? get _url {
    final path = _fluentPath[emoji];
    if (path == null) return null;
    return '$_cdnBase/${Uri.encodeFull(path)}';
  }

  /// Fallback khi không có ảnh: Text kèm fontFamilyFallback emoji màu. Trên
  /// Flutter Web CanvasKit (đặc biệt Windows) font emoji hệ thống không sẵn có,
  /// nên phải khai báo tường minh — nếu không emoji sẽ render rỗng (vô hình).
  ///
  /// Khung fallback phải chiếm đúng [size] × [size] như nhánh ảnh: nếu để [Text]
  /// tự đo, hộp chữ cao hơn `size` (line height + descent) và glyph vẽ theo
  /// baseline → emoji tụt xuống so với các icon Material cùng hàng.
  Widget _textFallback() => SizedBox(
    width: size,
    height: size,
    child: Center(
      child: Text(
        emoji,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: size * 0.95,
          height: 1.0,
          fontFamilyFallback: const [
            'Apple Color Emoji',
            'Segoe UI Emoji',
            'Noto Color Emoji',
            'Twemoji Mozilla',
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final url = _url;
    if (url == null) {
      return _textFallback();
    }
    return Image.network(
      url,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => _textFallback(),
    );
  }
}
