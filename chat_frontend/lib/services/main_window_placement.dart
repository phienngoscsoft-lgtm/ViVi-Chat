import 'dart:math' as math;
import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

const _widthKey = 'window_width';
const _heightKey = 'window_height';
const _xKey = 'window_x';
const _yKey = 'window_y';

const Size _defaultWindowSize = Size(1000, 750);

/// Cỡ và vị trí mở cửa sổ chính; [position] null → đặt giữa màn hình.
typedef MainWindowPlacement = ({Size size, Offset? position});

/// Ghi cỡ và vị trí CÙNG lúc: ghi riêng từng thứ theo từng sự kiện thì có lúc
/// cỡ mới đi với vị trí cũ, lần mở sau cửa sổ tràn ra ngoài màn hình.
Future<void> saveMainWindowBounds(SharedPreferences prefs, Rect bounds) async {
  await prefs.setDouble(_widthKey, bounds.width);
  await prefs.setDouble(_heightKey, bounds.height);
  await prefs.setDouble(_xKey, bounds.left);
  await prefs.setDouble(_yKey, bounds.top);
}

/// Khung cửa sổ chính đã lưu lần trước, nắn cho nằm trọn trong màn hình.
///
/// [visibleAreas]: vùng làm việc (trừ taskbar/dock/thanh menu) của các màn
/// hình đang cắm. Rỗng (không đọc được) → dùng nguyên khung đã lưu.
MainWindowPlacement restoreMainWindowPlacement(
  SharedPreferences prefs, {
  required List<Rect> visibleAreas,
}) {
  final size = Size(
    prefs.getDouble(_widthKey) ?? _defaultWindowSize.width,
    prefs.getDouble(_heightKey) ?? _defaultWindowSize.height,
  );
  final x = prefs.getDouble(_xKey);
  final y = prefs.getDouble(_yKey);
  if (x == null || y == null) return (size: size, position: null);

  final savedBounds = Offset(x, y) & size;
  if (visibleAreas.isEmpty) return (size: size, position: savedBounds.topLeft);

  final fitted = _fitInside(
    savedBounds,
    _mostCoveredArea(savedBounds, visibleAreas),
  );
  return (size: fitted.size, position: fitted.topLeft);
}

/// Màn hình chứa phần lớn cửa sổ; không chạm màn hình nào (đã rút màn hình
/// phụ) → màn hình đầu tiên.
Rect _mostCoveredArea(Rect window, List<Rect> areas) {
  double coveredSurface(Rect area) {
    final overlap = area.intersect(window);
    return overlap.isEmpty ? 0 : overlap.width * overlap.height;
  }

  return areas.reduce(
    (best, area) => coveredSurface(area) > coveredSurface(best) ? area : best,
  );
}

Rect _fitInside(Rect window, Rect area) {
  final width = math.min(window.width, area.width);
  final height = math.min(window.height, area.height);
  return Rect.fromLTWH(
    window.left.clamp(area.left, area.right - width),
    window.top.clamp(area.top, area.bottom - height),
    width,
    height,
  );
}
