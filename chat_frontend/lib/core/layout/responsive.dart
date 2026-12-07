import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Ngưỡng độ rộng cửa sổ. Hai nhóm luật khác nhau:
///  - Android/iOS giữ luật cũ: dưới [touchWide] là giao diện điện thoại.
///  - Máy tính (macOS/Windows/Linux, kể cả web trên các hệ đó) không bao giờ
///    thành giao diện điện thoại — độ rộng chỉ quyết định số cột (kiểu Zalo PC).
class Breakpoints {
  Breakpoints._();

  static const double touchWide = 900;
  static const double touchSidePanel = 1024;

  /// NavRail 64 + danh sách 340 + khung chat tối thiểu ~396. Hẹp hơn thì chỉ
  /// hiện một trong hai: danh sách hoặc nội dung cuộc trò chuyện.
  static const double desktopSinglePaneBelow = 800;

  /// Đủ thêm panel 330 cạnh khung chat mà khung chat còn ~424.
  static const double desktopSidePanelFrom = 1160;

  /// Hộp thoại nhiều cột (Cài đặt) cần chừng này mới đủ chỗ cho 2 cột.
  static const double dialogTwoColumnFrom = 900;
}

/// Số cột của khu chat.
enum PaneLayout {
  /// Android/iOS hẹp: một khung, không NavRail, điều hướng bằng push.
  mobile,

  /// Máy tính hẹp: NavRail + một khung (danh sách HOẶC chat).
  singlePane,

  listAndChat,
  listChatAndSidePanel,
}

/// Cách hiện panel thông tin / tìm kiếm hội thoại.
enum SidePanelPresentation {
  sideBySide,

  /// Phủ lên khung chat từ bên phải (chỉ máy tính).
  drawer,

  /// Route toàn màn riêng (chỉ Android/iOS, luật cũ).
  fullscreenRoute,
}

/// Nền tảng dùng chuột + bàn phím. Dùng `defaultTargetPlatform` thay vì
/// `dart:io` vì web suy ra nó từ user agent (web trên điện thoại vẫn là
/// android/iOS) và widget test lật được qua `debugDefaultTargetPlatformOverride`.
bool get usesDesktopInteraction => switch (defaultTargetPlatform) {
  TargetPlatform.macOS ||
  TargetPlatform.windows ||
  TargetPlatform.linux => true,
  _ => false,
};

/// Giao diện + thao tác kiểu điện thoại: header xanh, bottom sheet, push route,
/// không hover/bôi đen chữ. Trên máy tính luôn `false`, dù cửa sổ hẹp đến đâu.
bool usesMobileUi(BuildContext context) =>
    !usesDesktopInteraction &&
    MediaQuery.sizeOf(context).width < Breakpoints.touchWide;

PaneLayout paneLayoutOf(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (usesDesktopInteraction) {
    if (width < Breakpoints.desktopSinglePaneBelow) {
      return PaneLayout.singlePane;
    }
    return width < Breakpoints.desktopSidePanelFrom
        ? PaneLayout.listAndChat
        : PaneLayout.listChatAndSidePanel;
  }
  if (width < Breakpoints.touchWide) return PaneLayout.mobile;
  return width < Breakpoints.touchSidePanel
      ? PaneLayout.listAndChat
      : PaneLayout.listChatAndSidePanel;
}

SidePanelPresentation sidePanelPresentationOf(BuildContext context) {
  if (paneLayoutOf(context) == PaneLayout.listChatAndSidePanel) {
    return SidePanelPresentation.sideBySide;
  }
  return usesDesktopInteraction
      ? SidePanelPresentation.drawer
      : SidePanelPresentation.fullscreenRoute;
}

/// Panel thông tin/tìm kiếm do provider lái bên trong shell (nằm cạnh hoặc
/// ngăn kéo), thay vì mở route toàn màn.
bool sidePanelLivesInShell(BuildContext context) =>
    sidePanelPresentationOf(context) != SidePanelPresentation.fullscreenRoute;
