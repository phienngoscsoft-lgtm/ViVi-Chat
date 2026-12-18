import 'package:flutter/material.dart';

/// Bảng màu lấy cảm hứng từ Zalo PC để tạo cảm giác quen thuộc cho người dùng VN.
/// Tách thành class để khi cần dark mode chỉ cần thêm một biến thể song song.
class AppColors {
  AppColors._();

  // Brand — xanh thương hiệu ViVi Chat (#0077C3)
  static const Color brandBlue = Color(0xFF0077C3);
  static const Color brandBlueDark = Color(0xFF0045AD);
  static const Color brandBlueSoft = Color(0xFFE5F0FF);

  // Rail trái — xanh thương hiệu (#0077C3)
  static const Color railBg = Color(0xFF0077C3);
  static const Color railIcon = Color(0xFFFFFFFF);
  static const Color railIconMuted = Color(0xCCFFFFFF);
  static const Color railActiveBg = Color(0x33FFFFFF);

  // Pane content
  static const Color paneBg = Color(0xFFFFFFFF);
  static const Color paneAltBg = Color(0xFFF7F8FA);
  static const Color hover = Color(0xFFF1F2F4);
  static const Color selected = Color(0xFFE5F0FF);
  static const Color divider = Color(0xFFEBECF0);

  /// Icon hàng nút của composer — đậm hơn [textSecondary] để không chìm vào
  /// nền trắng, nhạt hơn [textPrimary] để không tranh chỗ với nội dung tin.
  static const Color composerIcon = Color(0xFF44536E);

  // Text
  static const Color textPrimary = Color(0xFF081C36);
  static const Color textSecondary = Color(0xFF7589A3);
  static const Color textInverse = Color(0xFFFFFFFF);

  // Signal
  static const Color unreadRed = Color(0xFFFF424E);

  /// Dải nền tạm khi nhảy tới một tin (tìm kiếm, thanh ghim) — phủ **cả hàng**
  /// của tin đó, kể cả cột avatar, nên phải nhạt hơn nền bubble để bubble vẫn
  /// nổi lên trên dải.
  static const Color jumpHighlightBand = Color(0xFFFFF6D6);

  /// Hành động phá huỷ (thu hồi, xoá) trong menu/dialog. Đỏ trầm hơn
  /// [unreadRed] — badge cần bắt mắt, còn nhãn hành động cần đọc được.
  static const Color danger = Color(0xFFD93025);
  static const Color onlineGreen = Color(0xFF22C55E);
  static const Color verifiedBlue = Color(0xFF1877F2);

  // Bubble — theo dải xanh nhạt của Zalo (ZaUI blue-15/blue-20): bubble của
  // mình nền xanh rất nhạt + viền mảnh đậm hơn một nấc; bubble người khác nền
  // trắng + viền xám nhạt. Zalo dùng viền thay cho shadow.
  static const Color bubbleMe = Color(0xFFE5F1FF);
  static const Color bubbleMeBorder = Color(0xFFCFE5FF);
  static const Color bubblePeer = paneBg;
  static const Color bubblePeerBorder = divider;

  /// Viền bubble của người khác trong nhóm. Đậm hơn [bubblePeerBorder] một nấc:
  /// nhóm có nhiều người gửi xen kẽ nên cần đường ranh rõ để tách từng tin.
  static const Color bubbleRoomPeerBorder = Color(0xFFD5D8E0);

  // Feature 028 — bảng màu cho thẻ phân loại. Người dùng tự đặt tên thẻ nên
  // màu không còn tra được theo tên: thẻ lưu mã màu, đây chỉ là các lựa chọn
  // hiển thị ở hộp chọn màu.
  static const List<Color> tagPalette = [
    Color(0xFFFF424E),
    Color(0xFFF43F5E),
    Color(0xFFFF9800),
    Color(0xFFFFD600),
    Color(0xFF10B981),
    Color(0xFF0068FF),
    Color(0xFF8B5CF6),
    Color(0xFF14B8A6),
    Color(0xFFEC4899),
    Color(0xFF64748B),
  ];
}
