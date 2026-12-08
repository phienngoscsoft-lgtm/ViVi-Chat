import CallKit
import Flutter
import PushKit
import flutter_callkit_incoming

/// Nhận push VoIP (PushKit) và báo cuộc gọi đến cho CallKit.
///
/// Đây là đường DUY NHẤT iOS chịu đánh thức một app đã tắt để đổ chuông: push
/// thường (FCM) không gọi dậy app đã tắt, còn push VoIP thì hệ điều hành tự mở
/// app ở nền rồi giao payload vào đây.
///
/// Ràng buộc cứng của iOS: MỌI push VoIP đều phải dẫn tới một cuộc gọi được báo
/// cho CallKit trước khi hàm nhận push trả về. Bỏ sót một lần thì app bị chấm
/// dứt, lặp lại thì iOS thôi giao push VoIP cho app. Vì vậy mọi nhánh bên dưới —
/// kể cả payload hỏng hay lời mời đã quá hạn — đều báo một cuộc gọi; cuộc nào
/// không nghe được thì báo xong kết thúc ngay.
final class VoipPushHandler: NSObject, PKPushRegistryDelegate {

  /// Phải khớp `app.call.ring-timeout-seconds` của backend và
  /// `CallPushService.ringTimeout` phía Dart: quá ngần này máy chủ đã chốt cuộc
  /// gọi là nhỡ, đổ chuông tiếp chỉ là chuông ma.
  private static let ringTimeout: TimeInterval = 60

  private static let appName = "ViVi Chat"

  private let pushRegistry = PKPushRegistry(queue: .main)

  /// Dựng engine Flutter cùng các plugin nếu chưa có. Cần vì push VoIP có thể mở
  /// app ở nền khi chưa có màn hình nào được nối, mà plugin CallKit chỉ tồn tại
  /// sau khi engine đăng ký nó.
  private let startFlutterEngineIfNeeded: () -> Void

  /// Token PushKit tới trước khi plugin CallKit được đăng ký — giữ lại để giao
  /// sau, nếu không phía Dart không bao giờ đọc được token của lần mở app này.
  private var tokenAwaitingPlugin: String?

  /// Chỉ dùng khi không có plugin CallKit để báo hộ (xem
  /// `reportUnanswerableCallWithoutPlugin`).
  private lazy var standaloneProvider = CXProvider(configuration: CXProviderConfiguration())

  init(startFlutterEngineIfNeeded: @escaping () -> Void) {
    self.startFlutterEngineIfNeeded = startFlutterEngineIfNeeded
  }

  /// Phải gọi ngay trong lúc app khởi động: push VoIP vừa đánh thức app được
  /// giao ngay sau khi khởi động xong, lúc đó chưa có delegate thì mất push.
  func start() {
    pushRegistry.delegate = self
    pushRegistry.desiredPushTypes = [.voIP]
  }

  /// Gọi sau khi plugin đã được đăng ký với engine Flutter.
  func pluginsDidRegister() {
    guard let token = tokenAwaitingPlugin else { return }
    tokenAwaitingPlugin = nil
    publishVoipToken(token)
  }

  // MARK: - PKPushRegistryDelegate

  func pushRegistry(
    _ registry: PKPushRegistry,
    didUpdate pushCredentials: PKPushCredentials,
    for type: PKPushType
  ) {
    guard type == .voIP else { return }
    publishVoipToken(pushCredentials.token.map { String(format: "%02x", $0) }.joined())
  }

  func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
    guard type == .voIP else { return }
    publishVoipToken("")
  }

  func pushRegistry(
    _ registry: PKPushRegistry,
    didReceiveIncomingPushWith payload: PKPushPayload,
    for type: PKPushType,
    completion: @escaping () -> Void
  ) {
    // Loại push khác VoIP không thể tới đây (chỉ đăng ký `.voIP`), nhưng nếu có
    // thì payload rỗng bên dưới vẫn dẫn tới một cuộc gọi được báo cho CallKit.
    reportIncomingCall(
      payload: type == .voIP ? payload.dictionaryPayload : [:], completion: completion)
  }

  // MARK: - Nội bộ

  private func reportIncomingCall(payload: [AnyHashable: Any], completion: @escaping () -> Void) {
    startFlutterEngineIfNeeded()

    guard let callkit = SwiftFlutterCallkitIncomingPlugin.sharedInstance else {
      reportUnanswerableCallWithoutPlugin(completion: completion)
      return
    }
    guard let invite = IncomingCallInvite(payload: payload, now: Date()) else {
      reportUnanswerableCall(using: callkit, completion: completion)
      return
    }
    callkit.showCallkitIncoming(
      invite.callkitData(appName: Self.appName), fromPushKit: true, completion: completion)
  }

  /// Plugin lưu token và báo cho phía Dart; Dart gửi lên backend để backend biết
  /// đẩy push VoIP tới máy này.
  private func publishVoipToken(_ token: String) {
    guard let callkit = SwiftFlutterCallkitIncomingPlugin.sharedInstance else {
      tokenAwaitingPlugin = token
      return
    }
    callkit.setDevicePushTokenVoIP(token)
  }

  /// Push không phải lời mời gọi còn hạn (payload hỏng, lời mời tới quá muộn):
  /// vẫn phải báo CallKit, nên báo một cuộc gọi rồi kết thúc ngay — người dùng
  /// chỉ thấy màn hình cuộc gọi nháy lên rồi tắt.
  private func reportUnanswerableCall(
    using callkit: SwiftFlutterCallkitIncomingPlugin,
    completion: @escaping () -> Void
  ) {
    let callUuid = UUID().uuidString
    let placeholder = flutter_callkit_incoming.Data(
      id: callUuid, nameCaller: Self.appName, handle: Self.appName, type: 0)
    placeholder.appName = Self.appName
    placeholder.isShowMissedCallNotification = false
    placeholder.includesCallsInRecents = false
    callkit.showCallkitIncoming(placeholder, fromPushKit: true) {
      callkit.saveEndCall(callUuid, Self.endReasonFailed)
      completion()
    }
  }

  /// Chốt chặn cuối khi plugin CallKit không có mặt: tự báo thẳng cho CallKit.
  /// Không dùng đường này khi plugin tồn tại — một app chỉ nên có một
  /// `CXProvider`, và provider của plugin mới là cái nối với phía Dart.
  private func reportUnanswerableCallWithoutPlugin(completion: @escaping () -> Void) {
    let callUuid = UUID()
    let update = CXCallUpdate()
    update.localizedCallerName = Self.appName
    standaloneProvider.reportNewIncomingCall(with: callUuid, update: update) { [standaloneProvider] _ in
      standaloneProvider.reportCall(with: callUuid, endedAt: Date(), reason: .failed)
      completion()
    }
  }

  /// Mã lý do "cuộc gọi hỏng" của `SwiftFlutterCallkitIncomingPlugin.saveEndCall`.
  private static let endReasonFailed = 1

  /// Lời mời gọi đọc từ payload push VoIP do backend gửi (`CallPushHandler`).
  /// `nil` khi payload không phải một lời mời còn đổ chuông được.
  private struct IncomingCallInvite {
    private static let inviteType = "call_invite"
    private static let videoMediaType = "video"

    let callUuid: String
    let displayName: String
    let isVideo: Bool
    /// Thời gian còn lại trước khi máy chủ chốt cuộc gọi là nhỡ.
    let remainingRing: TimeInterval

    init?(payload: [AnyHashable: Any], now: Date) {
      guard payload["type"] as? String == Self.inviteType,
        // CallKit chỉ nhận UUID; backend đổi sẵn từ id cuộc gọi (`CallKitUuid`).
        let callUuid = payload["callUuid"] as? String,
        UUID(uuidString: callUuid) != nil
      else { return nil }

      var remainingRing = VoipPushHandler.ringTimeout
      if let invitedAtMs = Double(payload["at"] as? String ?? "") {
        remainingRing -= now.timeIntervalSince1970 - invitedAtMs / 1000
      }
      guard remainingRing > 0 else { return nil }

      self.callUuid = callUuid
      self.remainingRing = remainingRing
      self.isVideo = payload["mediaType"] as? String == Self.videoMediaType
      self.displayName = Self.displayName(
        callerName: payload["callerName"] as? String,
        roomName: payload["conversationName"] as? String)
    }

    /// Màn hình CallKit chỉ có MỘT dòng tên, nên cuộc gọi nhóm ghép tên nhóm vào
    /// sau tên người gọi — nếu không người nhận không biết mình được gọi vào
    /// nhóm nào.
    private static func displayName(callerName: String?, roomName: String?) -> String {
      let caller = callerName?.trimmingCharacters(in: .whitespaces) ?? ""
      let room = roomName?.trimmingCharacters(in: .whitespaces) ?? ""
      let name = caller.isEmpty ? VoipPushHandler.appName : caller
      return room.isEmpty ? name : "\(name) · \(room)"
    }

    func callkitData(appName: String) -> flutter_callkit_incoming.Data {
      let data = flutter_callkit_incoming.Data(
        id: callUuid, nameCaller: displayName, handle: displayName, type: isVideo ? 1 : 0)
      data.appName = appName
      data.duration = Int(remainingRing * 1000)
      // Phía Dart dựa vào nhãn này để phân biệt chuông còn hạn với entry sót lại
      // (`CallPushService._handleInvite`).
      data.extra = ["shownAt": Int(Date().timeIntervalSince1970 * 1000)]
      data.handleType = "generic"
      data.audioSessionMode = isVideo ? "videoChat" : "voiceChat"
      // Một máy chỉ nghe một cuộc tại một thời điểm, không giữ máy, không gộp.
      data.maximumCallGroups = 1
      data.supportsHolding = false
      data.supportsGrouping = false
      data.supportsUngrouping = false
      data.supportsDTMF = false
      // Cuộc gọi nhỡ đã có tin nhắn hệ thống trong hội thoại; mục "Gần đây" của
      // máy thì không gọi lại được vào app.
      data.isShowMissedCallNotification = false
      data.includesCallsInRecents = false
      return data
    }
  }
}
