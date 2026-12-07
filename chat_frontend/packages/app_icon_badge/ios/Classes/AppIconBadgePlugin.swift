import Flutter
import UIKit
import UserNotifications

/// Đặt số trên icon app theo yêu cầu của Dart. Xem `lib/app_icon_badge.dart`.
///
/// iOS tự đặt số này từ `aps.badge` của push, nhưng CHỈ khi app không ở tiền
/// cảnh. Lúc người dùng đang mở app và đọc hết tin thì không còn push nào tới
/// để hạ số xuống — app phải tự đặt, nếu không số cũ nằm lại trên icon.
public class AppIconBadgePlugin: NSObject, FlutterPlugin {
  private static let channelName = "app.chat/app_icon_badge"
  private static let setCountMethod = "setCount"
  private static let countArgument = "count"

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName, binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(AppIconBadgePlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == AppIconBadgePlugin.setCountMethod else {
      result(FlutterMethodNotImplemented)
      return
    }
    let arguments = call.arguments as? [String: Any]
    let count = max(0, arguments?[AppIconBadgePlugin.countArgument] as? Int ?? 0)

    if #available(iOS 16.0, *) {
      UNUserNotificationCenter.current().setBadgeCount(count) { _ in
        DispatchQueue.main.async { result(nil) }
      }
    } else {
      UIApplication.shared.applicationIconBadgeNumber = count
      result(nil)
    }
  }
}
