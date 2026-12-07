import Flutter
import UIKit
import receive_sharing_intent

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var didRegisterPlugins = false

  private lazy var voipPushHandler = VoipPushHandler(
    startFlutterEngineIfNeeded: { [weak self] in self?.startFlutterEngineWithoutScene() })

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    voipPushHandler.start()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    registerPluginsOnce(with: engineBridge.pluginRegistry)
  }

  /// Dựng engine Flutter khi app được mở ở nền mà chưa có màn hình nào.
  ///
  /// Bình thường engine chỉ ra đời khi `UIScene` nối và storyboard dựng
  /// `FlutterViewController`. Push VoIP đánh thức app đã tắt thì không có scene
  /// nào cả: không engine, không plugin CallKit, và cũng không có phía Dart để
  /// vào cuộc gọi khi người dùng bấm nghe ngay trên màn khoá.
  ///
  /// Đăng ký plugin qua chính `FlutterAppDelegate` khiến Flutter tự dựng một
  /// engine chạy ngầm; khi người dùng mở app, `FlutterViewController` của
  /// storyboard nhận lại đúng engine đó nên cuộc gọi đang diễn ra không bị mất.
  private func startFlutterEngineWithoutScene() {
    registerPluginsOnce(with: self)
  }

  /// Engine chạy ngầm ở trên về sau vẫn được báo qua
  /// `didInitializeImplicitFlutterEngine`; đăng ký plugin lần hai trên cùng một
  /// engine sẽ nhân đôi mọi kênh nền tảng.
  private func registerPluginsOnce(with pluginRegistry: FlutterPluginRegistry) {
    guard !didRegisterPlugins else { return }
    didRegisterPlugins = true
    GeneratedPluginRegistrant.register(with: pluginRegistry)
    if let registrar = pluginRegistry.registrar(forPlugin: "ShareIntentSceneBridge") {
      ShareIntentSceneBridge.register(with: registrar)
    }
    replayLaunchForFirebaseMessaging(pluginRegistry)
    voipPushHandler.pluginsDidRegister()
  }

  /// Chạy bù phần khởi động mà plugin `firebase_messaging` bị lỡ.
  ///
  /// Bản 15.x dựng toàn bộ đường nhận push (xin APNs token, gắn delegate thông
  /// báo) trong handler của `UIApplication.didFinishLaunchingNotification`. Với
  /// vòng đời `UIScene`, plugin chỉ được đăng ký ở `didInitializeImplicitFlutterEngine`
  /// — SAU khi thông báo đó đã phát — nên handler không bao giờ chạy: app không
  /// xin APNs token, `getToken()` phía Dart luôn lỗi `apns-token-not-set` và
  /// backend không có token nào để đẩy push tới iPhone. Flutter có phát lại sự
  /// kiện khởi động cho plugin đăng ký muộn, nhưng chỉ cho plugin đã
  /// `addApplicationDelegate`, mà plugin này lại gọi nó ở bên trong chính
  /// handler bị lỡ.
  ///
  /// Bỏ được hàm này khi nâng `firebase_messaging` lên >= 16.7.0 (bản đó tự xử
  /// lý trường hợp plugin lỡ sự kiện khởi động dưới `UIScene`).
  private func replayLaunchForFirebaseMessaging(_ pluginRegistry: FlutterPluginRegistry) {
    let launchHandler = NSSelectorFromString("application_onDidFinishLaunchingNotification:")
    guard
      let messagingPlugin = pluginRegistry.valuePublished(byPlugin: "FLTFirebaseMessagingPlugin"),
      messagingPlugin.responds(to: launchHandler)
    else { return }
    let launchNotification = NSNotification(
      name: UIApplication.didFinishLaunchingNotification, object: nil)
    _ = messagingPlugin.perform(launchHandler, with: launchNotification)
  }
}

/// Chuyển tiếp URL do Share Extension mở từ vòng đời `UIScene` sang plugin
/// `receive_sharing_intent`.
///
/// Runner khai báo `UIApplicationSceneManifest` nên iOS gọi
/// `scene(_:openURLContexts:)` chứ không còn gọi `application(_:open:options:)`.
/// Plugin 1.8.1 chỉ tự đăng ký qua `addApplicationDelegate`, nên thiếu cầu nối
/// này thì nội dung chia sẻ vào app trên iOS sẽ không bao giờ tới được Dart.
final class ShareIntentSceneBridge: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {

  /// Bộ đăng ký giữ delegate ở dạng weak nên cần một tham chiếu sống cùng tiến trình.
  private static let shared = ShareIntentSceneBridge()

  static func register(with registrar: FlutterPluginRegistrar) {
    registrar.addSceneDelegate(shared)
  }

  /// App đang sống (foreground hoặc nền): dữ liệu đã nằm sẵn trong App Group,
  /// URL chỉ là tín hiệu để plugin đọc ra và bắn lên stream.
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    guard let url = shareUrl(in: URLContexts) else { return false }
    return SwiftReceiveSharingIntentPlugin.instance.application(
      UIApplication.shared, open: url, options: [:])
  }

  /// Khởi động lạnh từ share sheet: phải đi đường `didFinishLaunchingWithOptions`
  /// của plugin để dữ liệu vào `initialMedia` — Dart khởi động sau và chỉ hỏi
  /// `getInitialMedia()`, lúc URL tới thì chưa có ai nghe stream.
  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    guard let contexts = connectionOptions?.urlContexts,
      let url = shareUrl(in: contexts)
    else { return false }
    return SwiftReceiveSharingIntentPlugin.instance.application(
      UIApplication.shared,
      didFinishLaunchingWithOptions: [UIApplication.LaunchOptionsKey.url: url])
  }

  private func shareUrl(in contexts: Set<UIOpenURLContext>) -> URL? {
    contexts.map(\.url).first {
      SwiftReceiveSharingIntentPlugin.instance.hasMatchingSchemePrefix(url: $0)
    }
  }
}
