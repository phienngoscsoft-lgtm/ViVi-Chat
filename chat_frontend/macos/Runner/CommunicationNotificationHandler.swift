import Cocoa
import FlutterMacOS
import Intents
import UserNotifications

/// Feature 032 — hiển thị avatar người gửi ở đúng vị trí icon app trong
/// Notification Center macOS (kiểu Zalo/Viber: avatar to, icon app thu nhỏ
/// làm badge góc dưới-phải), qua Communication Notifications
/// (`INSendMessageIntent` + `UNNotificationContent.updating(from:)`).
///
/// `UNNotificationAttachment` thông thường trên macOS chỉ vẽ ảnh thành
/// thumbnail nhỏ bên phải nội dung, KHÔNG thay được icon app — đây là API
/// DUY NHẤT Apple cho phép làm điều đó (WWDC21 "Meet Communication
/// Notifications").
///
/// Chỉ khả dụng từ macOS 12+ và cần capability "Communication Notifications"
/// (entitlement `com.apple.developer.usernotifications.communication`) ký
/// đúng — KHÔNG đảm bảo chạy được với mọi loại tài khoản ký (vd Personal
/// Team miễn phí). Mọi lỗi/không khả dụng ở đây PHẢI trả `false` để phía
/// Dart tự vẽ thông báo qua `flutter_local_notifications` như trước
/// (FR-006 — tính năng trang trí không được phép làm mất/trễ thông báo).
enum CommunicationNotificationHandler {

    private static let channelName = "app/macos_communication_notification"

    static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: channelName, binaryMessenger: registrar.messenger)
        channel.setMethodCallHandler { call, result in
            guard call.method == "show", let args = call.arguments as? [String: Any] else {
                result(FlutterMethodNotImplemented)
                return
            }
            handleShow(args: args, result: result)
        }
    }

    private static func handleShow(args: [String: Any], result: @escaping FlutterResult) {
        guard #available(macOS 12.0, *) else {
            result(false)
            return
        }
        guard
            let id = args["id"] as? Int,
            let title = args["title"] as? String,
            let body = args["body"] as? String,
            let chatId = args["chatId"] as? String
        else {
            result(false)
            return
        }
        let avatarPath = args["avatarPath"] as? String
        let silent = (args["silent"] as? Bool) ?? false

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if !silent {
            content.sound = .default
        }
        // userInfo phải khớp ĐÚNG hình dạng mà delegate của
        // flutter_local_notifications trông đợi:
        //  - Thiếu payload/presentAlert/presentSound/presentBadge →
        //    isAFlutterLocalNotification trả false, delegate bỏ qua, cú tap
        //    không bao giờ về tới Dart (app đứng nguyên màn hình đang mở).
        //  - Thiếu presentBanner/presentList → willPresent ép kiểu `as! Bool`
        //    trên nil và GIẾT tiến trình khi thông báo tới lúc app đang chạy
        //    foreground. Bốn khoá đầu mở cổng vào nhánh đó nên hai khoá này là
        //    bắt buộc đi kèm, không phải tuỳ chọn.
        // `payload` = chatId, khớp với đường vẽ bằng plugin.
        content.userInfo = [
            "payload": chatId,
            "presentAlert": true,
            "presentSound": !silent,
            "presentBadge": true,
            "presentBanner": true,
            "presentList": true,
        ]
        // Gắn sẵn attachment thường làm NỀN — nếu updating(from:) bên dưới
        // không áp dụng được kiểu Communication Notification (vd thiếu
        // entitlement), thông báo vẫn có avatar dạng thumbnail như đường cũ,
        // KHÔNG bao giờ tệ hơn (rơi về "không avatar") so với trước khi có
        // native path này.
        if let avatarPath = avatarPath {
            content.attachments =
                (try? [
                    UNNotificationAttachment(
                        identifier: "avatar", url: URL(fileURLWithPath: avatarPath), options: nil)
                ]) ?? []
        }

        let avatarImage = avatarPath.flatMap { INImage(url: URL(fileURLWithPath: $0)) }
        let sender = INPerson(
            personHandle: INPersonHandle(value: chatId, type: .unknown),
            nameComponents: nil,
            displayName: title,
            image: avatarImage,
            contactIdentifier: nil,
            customIdentifier: chatId)

        let intent = INSendMessageIntent(
            recipients: nil,
            outgoingMessageType: .outgoingMessageText,
            content: body,
            speakableGroupName: nil,
            conversationIdentifier: chatId,
            serviceName: nil,
            sender: sender,
            attachments: nil)

        let interaction = INInteraction(intent: intent, response: nil)
        interaction.direction = .incoming

        // donate() chỉ giúp hệ thống liên kết đúng cuộc trò chuyện qua các
        // lần thông báo — không donate được (vd chưa cấp quyền) KHÔNG được
        // chặn việc hiển thị, vẫn tiếp tục dùng nội dung đã cập nhật.
        interaction.donate { _ in
            schedule(content: content, intent: intent, id: id, result: result)
        }
    }

    @available(macOS 12.0, *)
    private static func schedule(
        content: UNMutableNotificationContent, intent: INSendMessageIntent,
        id: Int, result: @escaping FlutterResult
    ) {
        let finalContent: UNNotificationContent
        if let updated = try? content.updating(from: intent) {
            finalContent = updated
        } else {
            finalContent = content
        }
        // Cùng công thức id với flutter_local_notifications (String hoá số
        // nguyên) để NotificationService.cancelNotification(chatId) phía Dart
        // vẫn gỡ được thông báo này — xem getIdentifier() trong plugin.
        let request = UNNotificationRequest(
            identifier: String(id), content: finalContent, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            DispatchQueue.main.async {
                result(error == nil)
            }
        }
    }
}
