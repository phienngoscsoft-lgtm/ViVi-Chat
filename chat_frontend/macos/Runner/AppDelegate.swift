import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // Bấm X chỉ ẩn cửa sổ để app chạy tiếp dưới Dock / thanh menu (xem
  // onWindowClose ở app.dart). AppKit coi việc ẩn cửa sổ cuối cùng là "đã đóng
  // cửa sổ cuối": trả true ở đây thì bấm X thoát hẳn app, người dùng mất luôn
  // thông báo và số tin chưa đọc trên Dock. Thoát thật vẫn đi qua Cmd+Q hoặc
  // mục "Thoát" ở khay.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  // Bấm icon trên Dock lúc cửa sổ đang ẩn: AppKit không tự hiện lại cửa sổ đã
  // bị ẩn (chỉ tự bung cửa sổ đang thu nhỏ), nên phải hiện ở đây.
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      mainFlutterWindow?.makeKeyAndOrderFront(nil)
    }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
