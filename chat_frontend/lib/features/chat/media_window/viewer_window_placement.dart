import 'dart:math' as math;
import 'dart:ui';

/// Kích thước nhỏ nhất của cửa sổ ảnh — đủ cho ảnh + danh sách ảnh bên phải.
const Size viewerWindowMinimumSize = Size(640, 480);

/// Cửa sổ ảnh ở cỡ thường không nhỏ hơn cửa sổ chính mặc định (FR-013), kể
/// cả khi người dùng đã thu cửa sổ chính về chế độ một khung.
const Size _viewerWindowNormalMinimum = Size(1000, 720);

/// Vùng làm việc (đã trừ taskbar/dock/thanh menu) của màn hình đang chứa tâm
/// cửa sổ chính — cửa sổ ảnh mở lần đầu phủ kín vùng này, giống Zalo PC: ảnh
/// được xem to nhất có thể, trên đúng màn hình người dùng đang nhìn. Nếu chỉ
/// lấy theo cỡ cửa sổ chính thì cửa sổ chat nhỏ kéo theo ảnh nhỏ.
///
/// Rỗng [visibleAreas] (không đọc được màn hình) → cỡ thường.
Rect viewerWindowFillBounds({
  required Rect mainWindow,
  required List<Rect> visibleAreas,
}) {
  if (visibleAreas.isEmpty) {
    return viewerWindowNormalBounds(
      mainWindow: mainWindow,
      visibleAreas: visibleAreas,
    );
  }
  return _screenOf(mainWindow, visibleAreas);
}

/// Cỡ "thường" của cửa sổ ảnh: chồng lên cửa sổ chính (cùng tâm), nới tới cỡ
/// tối thiểu, không vượt vùng nhìn thấy được — nếu không, nút X có thể nằm
/// ngoài màn hình. Là cỡ người dùng quay về khi bỏ phóng to (Windows/Linux).
Rect viewerWindowNormalBounds({
  required Rect mainWindow,
  required List<Rect> visibleAreas,
}) {
  final screen = visibleAreas.isEmpty
      ? Rect.largest
      : _screenOf(mainWindow, visibleAreas);
  final center = mainWindow.center;

  final width = math.min(
    math.max(mainWindow.width, _viewerWindowNormalMinimum.width),
    screen.width,
  );
  final height = math.min(
    math.max(mainWindow.height, _viewerWindowNormalMinimum.height),
    screen.height,
  );

  final left = (center.dx - width / 2).clamp(screen.left, screen.right - width);
  final top = (center.dy - height / 2).clamp(
    screen.top,
    screen.bottom - height,
  );
  return Rect.fromLTWH(left, top, width, height);
}

Rect _screenOf(Rect mainWindow, List<Rect> visibleAreas) =>
    visibleAreas.firstWhere(
      (area) => area.contains(mainWindow.center),
      orElse: () => visibleAreas.first,
    );
