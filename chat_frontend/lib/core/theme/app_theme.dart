import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Font giao diện toàn app — Inter, nhúng trong assets (khai báo ở
/// pubspec.yaml), giống nhau trên mọi nền tảng.
///
/// Đừng đổi bản native sang font hệ thống cho "giống Zalo": đã thử ở các bản
/// 1.0.2+4..+9 và khách phản hồi chữ xấu hơn, đề nghị quay về. Segoe UI trên
/// Windows không có nét Medium trong khi app đặt w500 ở rất nhiều chỗ; Inter có
/// file riêng cho cả 4 nét đang dùng nên chữ ra như nhau trên mọi máy.
const String _appFontFamily = 'Inter';

/// Font emoji màu của từng nền tảng. Flutter chỉ dùng fallback khi font chính
/// THIẾU glyph, nên bản Inter trong assets đã được gỡ 19 codepoint emoji khỏi
/// cmap (❤ ♥ ☀ ⚠ …) — xem assets/fonts/README.md. Thiếu danh sách này thì emoji
/// rơi về Material outline, đặc biệt trên Flutter Web CanvasKit.
const List<String> _emojiFontFallback = [
  'Apple Color Emoji',
  'Segoe UI Emoji',
  'Noto Color Emoji',
  'Twemoji Mozilla',
];

/// Bản iOS native KHÔNG được khai báo fallback ở theme.
///
/// Typography của Material đặt chữ thường trên iOS là họ `CupertinoSystemText`,
/// một cái tên engine cố ý không đăng ký (chỉ đăng ký `CupertinoSystemDisplay`)
/// mà trông vào cơ chế "không khớp họ font nào → lùi về font hệ thống". Chỉ cần
/// danh sách fallback có một font tồn tại trên máy là cơ chế đó bị bỏ qua: Apple
/// Color Emoji thành font đầu tiên, và vì nó có glyph cho dấu cách và chữ số 0-9
/// (phục vụ emoji keycap) nên mọi dấu cách, chữ số trong app bị vẽ bằng font
/// emoji — dãn rộng bất thường, chữ cái thì rơi sang font khác.
///
/// Emoji trên iOS không cần danh sách này: thiếu glyph thì hệ thống tự lùi về
/// Apple Color Emoji.
///
/// Lỗi lộ ra ở các bản để font hệ thống. Nay chữ giao diện là Inter — khớp được
/// theo tên — nên chữ thường không còn dính, nhưng vẫn giữ chốt chặn: style nào
/// tự đặt một họ font engine không đăng ký sẽ rơi lại đúng lỗi này.
List<String>? get _appFontFallback =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
    ? null
    : _emojiFontFallback;

/// Nét chữ cho nội dung đọc (tin nhắn, nhãn, danh sách). Dùng Medium thay
/// Regular vì Inter mảnh hơn SF Pro ở cỡ nhỏ — để 400 thì chữ trông nhạt, nhất
/// là trên Flutter Web (CanvasKit tự vẽ chữ, không có font-smoothing của
/// trình duyệt). Weight 500 có file riêng trong assets nên không bị giả lập đậm.
const FontWeight _bodyWeight = FontWeight.w500;

/// Con trỏ "bàn tay chỉ trỏ" cho mọi thành phần bấm được.
///
/// Từ Flutter 3.41, các widget Material mặc định dùng
/// `WidgetStateMouseCursor.adaptiveClickable` — thứ chỉ trả bàn tay trên **web**,
/// còn mọi nền tảng khác luôn trả `SystemMouseCursors.basic` (mũi tên) theo quy
/// ước desktop của hệ điều hành. Hậu quả trên bản macOS/Windows của app: hover
/// vào nút, icon, hàng hội thoại… con trỏ không đổi, dù widget vẫn sáng lên và
/// tooltip vẫn hiện.
///
/// App này bám quy ước của ứng dụng chat (Zalo, Messenger, Telegram) chứ không
/// bám quy ước desktop, nên khôi phục hành vi cũ: bàn tay khi bấm được, mũi tên
/// khi bị vô hiệu hoá — đó chính là `WidgetStateMouseCursor.clickable`.
///
/// Đặt ở theme để phủ toàn bộ widget Material đọc theme; `InkWell` /
/// `InkResponse` không đọc theme nên phải truyền `mouseCursor` tại chỗ.
const WidgetStateMouseCursor appClickableCursor =
    WidgetStateMouseCursor.clickable;

/// `ButtonStyle` tối thiểu chỉ để đặt lại con trỏ, dùng chung cho mọi
/// `*ButtonTheme`. Không đụng tới màu sắc / hình dáng nút.
const ButtonStyle _clickableButtonStyle = ButtonStyle(
  mouseCursor: WidgetStatePropertyAll(appClickableCursor),
);

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.brandBlue,
    primary: AppColors.brandBlue,
    surface: AppColors.paneBg,
    onSurface: AppColors.textPrimary,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: _appFontFamily,
    fontFamilyFallback: _appFontFallback,
    // Chỉ đổi body* — ThemeData merge lên typography mặc định nên fontSize và
    // các style khác (title, label…) giữ nguyên. bodySmall để Regular vì đó là
    // timestamp / chú thích, đậm lên sẽ tranh chấp với nội dung chính.
    textTheme: const TextTheme(
      bodyLarge: TextStyle(fontWeight: _bodyWeight),
      bodyMedium: TextStyle(fontWeight: _bodyWeight),
    ),
    scaffoldBackgroundColor: AppColors.paneBg,
    dividerTheme: const DividerThemeData(
      color: AppColors.divider,
      thickness: 1,
      space: 1,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.paneBg,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.paneAltBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: const BorderSide(color: AppColors.brandBlue, width: 1.5),
      ),
      hintStyle: const TextStyle(color: AppColors.textSecondary),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: AppColors.brandBlue,
      unselectedLabelColor: AppColors.textSecondary,
      indicatorColor: AppColors.brandBlue,
      indicatorSize: TabBarIndicatorSize.label,
      labelStyle: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      unselectedLabelStyle: TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
      mouseCursor: appClickableCursor,
    ),
    // Con trỏ bàn tay cho các thành phần bấm được — xem [appClickableCursor].
    elevatedButtonTheme: const ElevatedButtonThemeData(
      style: _clickableButtonStyle,
    ),
    filledButtonTheme: const FilledButtonThemeData(
      style: _clickableButtonStyle,
    ),
    outlinedButtonTheme: const OutlinedButtonThemeData(
      style: _clickableButtonStyle,
    ),
    textButtonTheme: const TextButtonThemeData(style: _clickableButtonStyle),
    iconButtonTheme: const IconButtonThemeData(style: _clickableButtonStyle),
    segmentedButtonTheme: const SegmentedButtonThemeData(
      style: _clickableButtonStyle,
    ),
    menuButtonTheme: const MenuButtonThemeData(style: _clickableButtonStyle),
    listTileTheme: const ListTileThemeData(mouseCursor: appClickableCursor),
    checkboxTheme: const CheckboxThemeData(mouseCursor: appClickableCursor),
    radioTheme: const RadioThemeData(mouseCursor: appClickableCursor),
    switchTheme: const SwitchThemeData(mouseCursor: appClickableCursor),
    popupMenuTheme: const PopupMenuThemeData(mouseCursor: appClickableCursor),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      mouseCursor: appClickableCursor,
    ),
  );
}
