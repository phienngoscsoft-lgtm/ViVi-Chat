import Cocoa
import FlutterMacOS
import desktop_multi_window
import file_picker
import file_selector_macos
import flutter_inappwebview_macos
import pasteboard
import screen_retriever_macos
import sqflite_darwin
import url_launcher_macos
import video_player_avfoundation
import window_manager

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    // Khi app đang toàn màn hình, macOS tự gộp cửa sổ mới thành tab của cửa sổ
    // đang có — cửa sổ xem ảnh phải là cửa sổ riêng.
    NSWindow.allowsAutomaticWindowTabbing = false
    MainFlutterWindow.keepViewerWindowOnCurrentSpace()

    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    CommunicationNotificationHandler.register(
      with: flutterViewController.registrar(forPlugin: "CommunicationNotificationHandler"))

    // Trả quyền quyết định con trỏ chuột lại cho Flutter.
    //
    // AppKit tự đặt lại con trỏ theo "cursor rects" của cửa sổ mỗi khi vùng
    // hiển thị đổi. Với cửa sổ do window_manager quản lý, việc đặt lại đó chạy
    // liên tục và ghi đè ngay con trỏ mà engine Flutter vừa đặt qua
    // `NSCursor.set()` — hậu quả: MouseRegion/InkWell/IconButton có khai báo
    // bàn tay chỉ trỏ nhưng người dùng chỉ thấy mũi tên (hoặc thấy nó chớp một
    // cái rồi về mũi tên).
    //
    // Kiểm chứng: app Flutter trần trên cùng máy đổi con trỏ đúng; thêm đúng
    // cấu hình window_manager của app này vào là con trỏ bắt đầu nhấp nháy.
    //
    // Cửa sổ này không dùng cursor rects của riêng mình, nên tắt hẳn cơ chế đó
    // không mất gì: con trỏ đổi kích thước ở viền cửa sổ do frame view của
    // NSWindow lo, không đi qua đây.
    self.disableCursorRects()

    FlutterMultiWindowPlugin.setOnWindowCreatedCallback { controller in
      MainFlutterWindow.registerMediaViewerWindowPlugins(registry: controller)
      // Cửa sổ ảnh cũng do window_manager quản lý → dính đúng lỗi con trỏ
      // chuột như cửa sổ chính ở trên.
      controller.view.window?.disableCursorRects()
    }

    super.awakeFromNib()
  }

  /// Cửa sổ xem ảnh luôn hiện trên Space người dùng đang nhìn, kể cả khi app
  /// đang toàn màn hình.
  ///
  /// Mặc định macOS đưa cửa sổ mới của app đang toàn màn hình vào một Space
  /// toàn màn hình riêng; đóng ra nó về cỡ lúc tạo (800x600) và lần mở sau nằm
  /// khác Space với app chat. macOS quyết định việc đó ngay trong `orderFront`
  /// mà desktop_multi_window gọi khi tạo cửa sổ — TRƯỚC onWindowCreatedCallback,
  /// nên phải khai báo ở lần đặt cỡ đầu tiên, sự kiện duy nhất tới sớm hơn.
  private static func keepViewerWindowOnCurrentSpace() {
    NotificationCenter.default.addObserver(
      forName: NSWindow.didResizeNotification, object: nil, queue: nil
    ) { notification in
      guard let window = notification.object as? NSWindow,
        !(window is MainFlutterWindow),
        window.contentViewController is FlutterViewController,
        !window.collectionBehavior.contains(.fullScreenAuxiliary)
      else { return }
      window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
    }
  }

  /// Plugin cho engine của cửa sổ xem ảnh riêng (Feature 038).
  ///
  /// CỐ Ý không gọi RegisterGeneratedPlugins: flutter_local_notifications và
  /// firebase_messaging sẽ giành UNUserNotificationCenter.delegate của cửa sổ
  /// chính (mất chuông / bấm thông báo), flutter_webrtc/livekit giữ trạng thái
  /// cuộc gọi toàn tiến trình, system_tray dựng khay thứ hai. Cửa sổ ảnh chỉ
  /// cần điều khiển cửa sổ, phát video, cache ảnh, clipboard, lưu tệp và
  /// webview (xem tài liệu Office). PDF (pdfium) là FFI — không cần đăng ký.
  /// desktop_multi_window tự đăng ký cho engine mới ngay sau callback.
  static func registerMediaViewerWindowPlugins(registry: FlutterPluginRegistry) {
    WindowManagerPlugin.register(with: registry.registrar(forPlugin: "WindowManagerPlugin"))
    ScreenRetrieverMacosPlugin.register(
      with: registry.registrar(forPlugin: "ScreenRetrieverMacosPlugin"))
    VideoPlayerPlugin.register(with: registry.registrar(forPlugin: "VideoPlayerPlugin"))
    SqflitePlugin.register(with: registry.registrar(forPlugin: "SqflitePlugin"))
    PasteboardPlugin.register(with: registry.registrar(forPlugin: "PasteboardPlugin"))
    FilePickerPlugin.register(with: registry.registrar(forPlugin: "FilePickerPlugin"))
    FileSelectorPlugin.register(with: registry.registrar(forPlugin: "FileSelectorPlugin"))
    UrlLauncherPlugin.register(with: registry.registrar(forPlugin: "UrlLauncherPlugin"))
    InAppWebViewFlutterPlugin.register(
      with: registry.registrar(forPlugin: "InAppWebViewFlutterPlugin"))
  }

  override public func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
    super.order(place, relativeTo: otherWin)
  }
}
