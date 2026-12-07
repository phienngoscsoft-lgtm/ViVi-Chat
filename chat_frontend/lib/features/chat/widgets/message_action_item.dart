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
  static const Color reply = Color(0xFF7C5CFF);
  static const Color forward = Color(0xFF2E90FA);
  static const Color bookmark = Color(0xFF12B5CB);

  /// Feature 030 — Lưu vào kho cá nhân. Xanh lá tách khỏi dải xanh dương của
  /// chuyển tiếp / đánh dấu: đây là hành động "cất giữ", không phải "gửi đi".
  static const Color saveToStore = Color(0xFF12B76A);

  /// Tải tệp đính kèm về máy. Cùng họ xanh lá với "lưu kho" vì cũng là hành
  /// động cất giữ, nhưng đậm hơn để phân biệt được hai ô nằm cạnh nhau.
  static const Color download = Color(0xFF039855);
  static const Color copy = Color(0xFF4A90D9);
  static const Color pin = Color(0xFFF79009);
  static const Color select = Color(0xFF1570EF);
  static const Color details = Color(0xFF667085);
  static const Color destructive = Color(0xFFE5484D);
}
