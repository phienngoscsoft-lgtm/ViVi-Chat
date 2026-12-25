import 'package:flutter/material.dart';

/// Bảng màu của app. Cách phối theo Viber desktop (xem
/// docs-app-chat/giao-dien-viber.md): mảng lớn trắng hoặc xám, màu thương hiệu
/// chỉ dùng cho điểm nhấn (mục đang chọn, dấu chưa đọc, nút chính, bong bóng
/// của mình). Màu chính là tím kiểu Viber; logo ViVi vẫn giữ màu riêng.
///
/// Tên `brandBlue*` giữ lại từ thời màu chính là xanh #0077C3 để khỏi phải
/// đổi hàng trăm chỗ dùng — đọc là "màu chính".
/// Tách thành class để khi cần dark mode chỉ cần thêm một biến thể song song.
class AppColors {
  AppColors._();

  // Màu chính — tím kiểu Viber (#7360F2). Muốn quay lại xanh ViVi thì đổi ba
  // giá trị này về 0xFF0077C3 / 0xFF0045AD / 0xFFE5F0FF.
  static const Color brandBlue = Color(0xFF7360F2);
  static const Color brandBlueDark = Color(0xFF5A48D0);
  static const Color brandBlueSoft = Color(0xFFF1EFFC);

  // Rail trái — nền trắng như cột trái của Viber; mục đang chọn tô nhạt màu chính.
  static const Color railBg = paneBg;
  static const Color railIcon = brandBlue;
  static const Color railIconMuted = chromeIcon;
  static const Color railActiveBg = brandBlueSoft;

  // Pane content
  static const Color paneBg = Color(0xFFFFFFFF);
  static const Color paneAltBg = Color(0xFFF6F6F6);
  static const Color hover = Color(0xFFF6F6F6);
  static const Color selected = Color(0xFFECF5FF);
  static const Color divider = Color(0xFFE4E9F2);

  /// Nền mặc định của khung chat — xám ấm, để bong bóng trắng nổi lên mà
  /// không cần viền.
  static const Color chatBg = Color(0xFFF1F0EE);

  /// Nét hình vẽ mờ trên nền khung chat mặc định (đo từ nền mặc định Viber).
  static const Color chatDoodle = Color(0xFFE6E3DD);

  /// Chip lọc đang chọn ở đầu danh sách: nền xanh rất nhạt + viền màu
  /// thương hiệu. Chip chưa chọn dùng [paneAltBg], không viền.
  static const Color chipSelectedBg = brandBlueSoft;

  /// Vòng số tin chưa đọc trong danh sách. Cuộc trò chuyện đã tắt thông báo
  /// dùng [unreadBadgeMuted] để không giành sự chú ý.
  static const Color unreadBadge = brandBlue;
  static const Color unreadBadgeMuted = Color(0xFFAFAFAF);

  /// Biểu tượng nét mảnh xám trên các thanh công cụ (thanh trái, đầu khung
  /// chat) — như Viber: biểu tượng phụ xám, chỉ trạng thái đang bật mới tô
  /// màu thương hiệu.
  static const Color chromeIcon = Color(0xFF7E7E7E);

  /// Icon hàng nút của composer — đậm hơn [textSecondary] để không chìm vào
  /// nền trắng, nhạt hơn [textPrimary] để không tranh chỗ với nội dung tin.
  static const Color composerIcon = chromeIcon;

  // Text — thang xám trung tính của Viber (chính / phụ / mờ).
  static const Color textPrimary = Color(0xFF323232);
  static const Color textSecondary = Color(0xFF7E7E7E);

  /// Chữ mờ: giờ trong danh sách, gợi ý trong ô gõ, nhãn dòng bảng Info.
  static const Color textWeak = Color(0xFFAFAFAF);
  static const Color textInverse = Color(0xFFFFFFFF);

  // Signal
  static const Color unreadRed = Color(0xFFE32D42);

  /// Dải nền tạm khi nhảy tới một tin (tìm kiếm, thanh ghim) — phủ **cả hàng**
  /// của tin đó, kể cả cột avatar, nên phải nhạt hơn nền bubble để bubble vẫn
  /// nổi lên trên dải.
  static const Color jumpHighlightBand = Color(0xFFFFF6D6);

  /// Hành động phá huỷ (thu hồi, xoá) trong menu/dialog. Đỏ trầm hơn
  /// [unreadRed] — badge cần bắt mắt, còn nhãn hành động cần đọc được.
  static const Color danger = Color(0xFFD93025);
  static const Color onlineGreen = Color(0xFF2AC75A);
  static const Color verifiedBlue = Color(0xFF1877F2);

  /// Bong bóng tin chữ của mình: nền màu thương hiệu đặc, chữ trắng (kiểu
  /// Viber). Tin tệp / bình chọn / thu hồi của mình vẫn dùng [bubbleMe] nhạt
  /// vì nội dung bên trong các thẻ đó được vẽ cho nền sáng.
  static const Color bubbleMeSolid = brandBlue;
  static const Color onBubbleMeSolid = textInverse;

  /// Chữ phụ (giờ, nhãn chuyển tiếp, đoạn trích) trên [bubbleMeSolid].
  static const Color onBubbleMeSolidMuted = Color(0xC7FFFFFF);

  /// Khối trích dẫn trong bong bóng đặc: đậm hơn nền bong bóng một bậc
  /// (Viber dùng #6151CB trên nền tím).
  /// Bảng Info kiểu Viber: dải xám ngăn các nhóm dòng.
  static const Color infoSectionGap = Color(0xFFF5F6FA);

  /// Dấu ✓✓ "đã xem" cạnh giờ trên bong bóng đặc (Viber: xanh trời nhạt).
  static const Color seenTicksOnSolid = Color(0xFFA9CCFA);

  static const Color bubbleMeSolidQuoteBg = Color(0x1F000000);

  // Bubble nhạt (tin tệp, bình chọn, thu hồi của mình) — trước theo dải xanh nhạt của Zalo (ZaUI blue-15/blue-20): bubble của
  // mình nền xanh rất nhạt + viền mảnh đậm hơn một nấc; bubble người khác nền
  // trắng + viền xám nhạt. Zalo dùng viền thay cho shadow.
  static const Color bubbleMe = Color(0xFFF1EFFC);
  static const Color bubbleMeBorder = Color(0xFFDCD6FB);
  static const Color bubblePeer = paneBg;
  static const Color bubblePeerBorder = divider;

  /// Viền bubble của người khác trong nhóm. Đậm hơn [bubblePeerBorder] một nấc:
  /// nhóm có nhiều người gửi xen kẽ nên cần đường ranh rõ để tách từng tin.
  static const Color bubbleRoomPeerBorder = Color(0xFFD5D8E0);

  /// Khoảng trống hai bên ảnh hẹp nằm trong bong bóng rộng. Phải đậm hơn nền
  /// khung chat ([divider]): trùng màu thì bong bóng trông như bị khoét.
  static const Color bubbleMediaBackdrop = Color(0xFFD5D8E0);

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
