import UserNotifications

/// Feature 032 — đính ảnh đại diện người gửi vào thông báo tin nhắn trước khi
/// hệ điều hành hiển thị. Đây là cách DUY NHẤT Apple cho phép sửa nội dung
/// thông báo (đính UNNotificationAttachment): app Dart không chạy khi app bị
/// kill/nền cho push có alert (xem PushNotificationService.apnsConfigFor —
/// comment về content-available vs mutable-content).
///
/// Backend chỉ bật `mutable-content=1` (điều kiện để hệ điều hành gọi tới
/// extension này) khi payload có `avatarUrl` — xem
/// PushNotificationService.shouldSetMutableContent. avatarUrl là ảnh public
/// (bucket MinIO public-read, xem research.md mục 1), không cần xác thực nên
/// extension tải thẳng bằng URLSession, không cần App Group chia sẻ JWT.
///
/// Extension còn đổi emoticon `:v` trong nội dung thành emoji (xem
/// `replacingChompEmoticons`) — chỉ áp được cho push có mutable-content.
class NotificationService: UNNotificationServiceExtension {

    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var bestAttemptContent: UNMutableNotificationContent?

    /// Ngưỡng chờ tải ảnh — ngắn hơn nhiều so với trần thời gian xử lý mà hệ
    /// điều hành cấp cho extension (thường ~30s), để còn dư thời gian dự
    /// phòng. Vượt ngưỡng thì bỏ qua ảnh — KHÔNG được để mất/trễ thông báo
    /// (FR-006). CỐ Ý khác `_avatarFetchTimeout` phía Dart (2s,
    /// notification_service_io.dart) — hai runtime độc lập, không chia sẻ
    /// hằng số được, và extension iOS có ngân sách xử lý dài hơn hẳn (~30s so
    /// với vài giây ở background isolate Android) nên chịu được ngưỡng lớn
    /// hơn mà vẫn an toàn cho SC-003.
    private static let avatarFetchTimeout: TimeInterval = 5

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler
        let content =
            (request.content.mutableCopy() as? UNMutableNotificationContent)
            ?? UNMutableNotificationContent()
        content.body = Self.replacingChompEmoticons(in: content.body)
        bestAttemptContent = content

        guard
            let avatarUrlString = request.content.userInfo["avatarUrl"] as? String,
            let avatarUrl = URL(string: avatarUrlString)
        else {
            // Không có avatarUrl hợp lệ (call/read-sync push không có field này,
            // hoặc URL hỏng) — không phải lỗi, hiển thị nguyên trạng.
            deliver(content)
            return
        }

        downloadAvatar(from: avatarUrl) { [weak self] attachment in
            guard let self = self else { return }
            if let attachment = attachment {
                content.attachments = [attachment]
            }
            self.deliver(content)
        }
    }

    /// Hệ điều hành gọi khi sắp hết thời gian xử lý mà extension chưa kịp gọi
    /// contentHandler — vẫn PHẢI hiển thị nội dung tốt nhất hiện có (không
    /// avatar) thay vì để thông báo biến mất hoàn toàn (FR-006).
    override func serviceExtensionTimeWillExpire() {
        if let content = bestAttemptContent {
            deliver(content)
        }
    }

    /// Emoticon `:v` đứng riêng thành một từ — cùng luật ranh giới với app
    /// (`core/text/chomp_emoticon_text.dart`) và backend
    /// (`MessagePreviewText.forNotification`).
    private static let chompEmoticonPattern = try? NSRegularExpression(
        pattern: "(?<!\\S):v(?!\\S)",
        options: [.caseInsensitive]
    )

    /// Phải trùng emoji mà app và backend dùng cho `:v` trong thông báo.
    private static let chompEmoticonEmoji = "😃"

    /// Trong app `:v` được vẽ thành biểu tượng riêng, nhưng thông báo của iOS
    /// chỉ hiện chữ thuần → đổi sang emoji gần giống. Backend mới đã tự đổi;
    /// bước này lo cho lúc máy chủ còn chạy bản cũ.
    static func replacingChompEmoticons(in text: String) -> String {
        guard let pattern = chompEmoticonPattern, !text.isEmpty else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return pattern.stringByReplacingMatches(
            in: text,
            range: range,
            withTemplate: NSRegularExpression.escapedTemplate(for: chompEmoticonEmoji)
        )
    }

    /// contentHandler chỉ được gọi đúng một lần — chốt bằng cách phát nil hoá
    /// ngay sau khi gọi, để didReceive/serviceExtensionTimeWillExpire không
    /// vô tình gọi lần hai nếu cả hai đường cùng chạy tới.
    private func deliver(_ content: UNNotificationContent) {
        guard let handler = contentHandler else { return }
        contentHandler = nil
        handler(content)
    }

    private func downloadAvatar(
        from url: URL,
        completion: @escaping (UNNotificationAttachment?) -> Void
    ) {
        let task = URLSession.shared.downloadTask(with: url) { location, _, error in
            guard let location = location, error == nil else {
                completion(nil)
                return
            }
            // UNNotificationAttachment cần file có phần mở rộng hợp lệ để hệ
            // điều hành nhận diện loại ảnh; file downloadTask trả về không có
            // đuôi nên phải move sang tên mới trước khi đính kèm.
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + ".png")
            do {
                try FileManager.default.moveItem(at: location, to: destination)
                let attachment = try UNNotificationAttachment(
                    identifier: "avatar",
                    url: destination,
                    options: nil
                )
                completion(attachment)
            } catch {
                completion(nil)
            }
        }

        // Timer chạy trên main run loop của tiến trình extension để đảm bảo
        // luôn được kích hoạt đúng hạn dù URLSession completion chạy trên
        // thread khác.
        let timeoutTimer = Timer.scheduledTimer(
            withTimeInterval: Self.avatarFetchTimeout, repeats: false
        ) { _ in
            task.cancel()
        }
        RunLoop.main.add(timeoutTimer, forMode: .common)

        task.resume()
    }
}
