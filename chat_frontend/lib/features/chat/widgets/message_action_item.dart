import 'package:flutter/material.dart';

/// Hành động người dùng có thể chọn khi tương tác với một tin nhắn — dùng
/// chung cho popup phải-chuột (web/desktop) và lớp phủ lưới (mobile).
enum MessageMenuAction {
  reply,
  share,
  saveToMyDocuments,
  download,
  revealDownload,
  copy,
  copyImage,
  saveAsSticker,
  pin,
  bookmark,
  selectMultiple,
  showDetails,
  recall,
  deleteForMe,
}

/// Một ô hành động trong lớp phủ mobile: icon có màu riêng + nhãn ngắn.
///
/// Màu icon là một phần ngôn ngữ thị giác của lưới hành động (Zalo dùng màu
/// để người dùng nhận ra hành động mà không cần đọc chữ), nên gắn liền với
/// từng action thay vì lấy từ theme.
@immutable
class MessageActionItem {
  const MessageActionItem({
    required this.action,
    required this.icon,
    required this.label,
    required this.color,
  });

  final MessageMenuAction action;

  /// Widget icon (thường là [Icon]) — cỡ và màu do lưới áp qua `IconTheme`.
  final Widget icon;

  final String label;
  final Color color;
}

/// Bảng màu icon của lưới hành động — tách riêng để mọi ô dùng cùng một
/// nguồn, tránh rải mã màu khắp nơi.
abstract final class MessageActionColors {
  // Kiểu Viber: biểu tượng hành động một màu tối trung tính, chỉ hành động
  // phá huỷ mới tô đỏ — không tô mỗi ô một màu như trước.
  static const Color _neutral = Color(0xFF3B3D45);
  static const Color reply = _neutral;
  static const Color forward = _neutral;
  static const Color bookmark = _neutral;
  static const Color saveToStore = _neutral;
  static const Color download = _neutral;
  static const Color copy = _neutral;
  static const Color pin = _neutral;
  static const Color select = _neutral;
  static const Color details = _neutral;
  static const Color destructive = Color(0xFFE5394F);
}
