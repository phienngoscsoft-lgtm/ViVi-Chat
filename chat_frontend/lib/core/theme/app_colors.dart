import 'package:flutter/material.dart';

/// Bảng màu của app. Cách phối theo Viber desktop (xem
/// docs-app-chat/giao-dien-viber.md): mảng lớn trắng hoặc xám, màu thương hiệu
/// chỉ dùng cho điểm nhấn (mục đang chọn, dấu chưa đọc, nút chính). Màu thương
/// hiệu vẫn là xanh ViVi, không dùng tím của Viber.
/// Tách thành class để khi cần dark mode chỉ cần thêm một biến thể song song.
class AppColors {
  AppColors._();

  // Brand — xanh thương hiệu ViVi Chat (#0077C3)
  static const Color brandBlue = Color(0xFF0077C3);
  static const Color brandBlueDark = Color(0xFF0045AD);
  static const Color brandBlueSoft = Color(0xFFE5F0FF);

  // Rail trái — nền trắng như cột trái của Viber; mục đang chọn tô xanh nhạt.
  static const Color railBg = paneBg;
  static const Color railIcon = brandBlue;
  static const Color railIconMuted = chromeIcon;
  static const Color railActiveBg = brandBlueSoft;

  // Pane content
  static const Color paneBg = Color(0xFFFFFFFF);
  static const Color paneAltBg = Color(0xFFF6F6F6);
  static const Color hover = Color(0xFFF1F2F4);
  static const Color selected = Color(0xFFECF4FF);
  static const Color divider = Color(0xFFEBECF0);

  /// Nền mặc định của khung chat — xám ấm, để bong bóng trắng nổi lên mà
  /// không cần viền.
  static const Color chatBg = Color(0xFFF3F2F0);

  /// Chip lọc đang chọn ở đầu danh sách: nền xanh rất nhạt + viền màu
  /// thương hiệu. Chip chưa chọn dùng [paneAltBg], không viền.
  static const Color chipSelectedBg = brandBlueSoft;

  /// Vòng số tin chưa đọc trong danh sách. Cuộc trò chuyện đã tắt thông báo
  /// dùng [unreadBadgeMuted] để không giành sự chú ý.
  static const Color unreadBadge = brandBlue;
  static const Color unreadBadgeMuted = Color(0xFFC5C5C5);

  /// Biểu tượng nét mảnh xám trên các thanh công cụ (thanh trái, đầu khung
  /// chat) — như Viber: biểu tượng phụ xám, chỉ trạng thái đang bật mới tô
  /// màu thương hiệu.
  static const Color chromeIcon = Color(0xFF6B7A90);

  /// Icon hàng nút của composer — đậm hơn [textSecondary] để không chìm vào
  /// nền trắng, nhạt hơn [textPrimary] để không tranh chỗ với nội dung tin.
  static const Color composerIcon = chromeIcon;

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

  /// Bong bóng tin chữ của mình: nền màu thương hiệu đặc, chữ trắng (kiểu
  /// Viber). Tin tệp / bình chọn / thu hồi của mình vẫn dùng [bubbleMe] nhạt
  /// vì nội dung bên trong các thẻ đó được vẽ cho nền sáng.
  static const Color bubbleMeSolid = brandBlue;
  static const Color onBubbleMeSolid = textInverse;

  /// Chữ phụ (giờ, nhãn chuyển tiếp, đoạn trích) trên [bubbleMeSolid].
  static const Color onBubbleMeSolidMuted = Color(0xC7FFFFFF);

  /// Khối trích dẫn trong bong bóng đặc: đậm hơn nền bong bóng một bậc.
  static const Color bubbleMeSolidQuoteBg = Color(0x29000000);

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
