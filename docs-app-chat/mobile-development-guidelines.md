# Hướng dẫn Phát triển Mobile & Đánh giá Kỹ thuật (Mobile Guidelines & Review)

Tài liệu này tổng hợp toàn bộ các lưu ý kiến trúc, cấu hình hệ điều hành (OS), quản lý kết nối realtime, bảo mật dữ liệu cục bộ và các hố sâu (gotchas) kỹ thuật khi đưa phần frontend Flutter (`chat_frontend`) lên hai nền tảng di động **Android** và **iOS**.

---

## 1. Cấu hình Quyền & Nền tảng (Platform & Permissions)

Thiếu cấu hình quyền trong file native hoặc thiếu mô tả lý do sử dụng sẽ khiến ứng dụng crash ngay lập tức hoặc bị từ chối phát hành trên các kho ứng dụng (App Store / Google Play).

### Android (`AndroidManifest.xml`)
*Vị trí file:* [AndroidManifest.xml](file:///Users/phiennv/my_projects/app-chat/chat_frontend/android/app/src/main/AndroidManifest.xml)

Thêm các quyền sau vào trong thẻ `<manifest>`:

```xml
<!-- Quyền kết nối Internet (Bắt buộc cho bản build Release) -->
<uses-permission android:name="android.permission.INTERNET"/>

<!-- Quyền sử dụng Camera (Chụp ảnh/quay video gửi đi) -->
<uses-permission android:name="android.permission.CAMERA" />

<!-- Quyền đọc bộ nhớ (Chọn ảnh/file gửi đi) -->
<!-- Dành cho Android 12 trở xuống -->
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="32" />

<!-- Dành cho Android 13 trở lên (API 33+) -->
<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />
<uses-permission android:name="android.permission.READ_MEDIA_VIDEO" />

<!-- Quyền hiển thị thông báo (Bắt buộc trên Android 13+) -->
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
```

### iOS (`Info.plist`)
*Vị trí file:* [Info.plist](file:///Users/phiennv/my_projects/app-chat/chat_frontend/ios/Runner/Info.plist)

Thêm các mô tả bảo mật sau vào trong thẻ `<dict>` để tránh việc iOS kill ứng dụng khi truy cập tài nguyên phần cứng:

```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>Ứng dụng cần truy cập thư viện ảnh để gửi hình ảnh trong cuộc trò chuyện.</string>
<key>NSCameraUsageDescription</key>
<string>Ứng dụng cần truy cập máy ảnh để gọi video, chụp và gửi ảnh trong cuộc trò chuyện.</string>
<key>NSMicrophoneUsageDescription</key>
<string>Ứng dụng cần truy cập micro để gọi thoại/video, ghi âm tin nhắn thoại và quay video kèm âm thanh.</string>

<!-- Đăng ký các schema được phép mở thông qua url_launcher -->
<key>LSApplicationQueriesSchemes</key>
<array>
    <string>http</string>
    <string>https</string>
    <string>mailto</string>
    <string>tel</string>
</array>
```

**Quyền xin qua `permission_handler` phải bật thêm trong [Podfile](../chat_frontend/ios/Podfile).** Trên iOS plugin này tắt sẵn mọi quyền lúc biên dịch: thiếu cờ thì `Permission.xxx.request()` trả "từ chối vĩnh viễn" ngay, không hiện hộp thoại của iOS, dù `Info.plist` đã có mô tả. Hiện đang bật `PERMISSION_MICROPHONE` và `PERMISSION_CAMERA` (dùng cho cuộc gọi); thêm quyền mới thì thêm cờ vào `PERMISSION_HANDLER_ENABLED_FLAGS` rồi chạy lại `pod install`.

---

## 2. Quản lý Kết nối Realtime (Centrifugo Lifecycle)

Thiết bị di động có cơ chế tiết kiệm pin rất nghiêm ngặt, thường tự động ngắt kết nối mạng hoặc đóng các socket chạy ngầm.

### Quản lý Trạng thái Ứng dụng (AppLifecycleState)
*   **Vấn đề:** Khi ứng dụng bị đẩy xuống background (`paused`/`detached`), hệ điều hành sẽ treo socket. Nếu không ngắt kết nối chủ động, session của client trên Centrifugo Server sẽ bị kẹt (ghost connection).
*   **Giải pháp:** 
    *   Chủ động gọi ngắt kết nối Centrifugo khi ứng dụng ngưng hoạt động (`AppLifecycleState.paused`).
    *   Lắng nghe sự kiện `AppLifecycleState.resumed` để kích hoạt kết nối lại và đồng bộ hóa danh sách hội thoại.

### Lắng nghe trạng thái mạng (Connectivity)
*   Không nên chỉ dựa vào sự kiện `AppLifecycleState` để reconnect. Hãy sử dụng thư viện `connectivity_plus` để phát hiện thời điểm thiết bị chuyển đổi trạng thái mạng (ví dụ từ mất mạng sang có mạng, từ Wi-Fi sang 4G) để gọi `centrifugoSvc.forceReconnect()` lập tức.

---

## 3. Tích hợp Push Notifications (FCM / APNs)

WebSockets không thể nhận dữ liệu khi ứng dụng di động bị đóng hẳn hoặc chạy ngầm lâu. **Push Notification là bắt buộc đối với ứng dụng chat di động.**

1.  **Firebase Messaging & APNs:** Cấu hình Firebase Cloud Messaging (FCM) cho Android và Apple Push Notification service (APNs) cho iOS.
2.  **Đăng ký Push Token:** Gửi thiết bị token (push token) lên Backend Spring Boot mỗi khi khởi động app thành công để liên kết token với `userId`.
3.  **Xử lý Logic Backend:** Khi gửi tin nhắn thông qua Outbox, nếu phát hiện user nhận không có kết nối socket hoạt động, backend sẽ gọi API FCM/APNs để gửi thông báo đẩy.
4.  **Điều hướng từ Notification:** Bắt sự kiện click vào thông báo kể cả khi app đang mở, đang chạy ngầm hoặc đã bị tắt hoàn toàn (`getNotificationAppLaunchDetails` hoặc `getInitialMessage`) để tự động mở phòng chat tương ứng.

---

## 4. Bảo mật Cơ sở dữ liệu Cục bộ (Hive Encryption)

Khi cache dữ liệu offline lên thiết bị di động, cần phòng chống rủi ro rò rỉ dữ liệu khi thiết bị bị root hoặc jailbreak.

*   **Vấn đề:** Mặc định Hive ghi dữ liệu dưới dạng file nhị phân không mã hóa trên ổ đĩa thiết bị.
*   **Giải pháp:** 
    1.  Sinh một khóa mã hóa ngẫu nhiên 256-bit (32 bytes).
    2.  Lưu trữ khóa này vào **Keychain (iOS)** / **Keystore (Android)** sử dụng thư viện `flutter_secure_storage` với cấu hình an toàn nhất:
        ```dart
        const secureStorage = FlutterSecureStorage(
          aOptions: AndroidOptions(encryptedSharedPreferences: true),
          iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
        );
        ```
    3.  Đọc khóa lên khi khởi chạy app và mở Box Hive kèm theo cấu hình mã hóa:
        ```dart
        final key = await secureStorage.read(key: 'hive_encryption_key');
        final keyBytes = base64Url.decode(key);
        await Hive.openBox('cached_messages', encryptionCipher: HiveAesCipher(keyBytes));
        ```

---

## 5. Các Hố Sâu Hệ Điều Hành (OS-Specific Gotchas)

### Sự cố Crash do khôi phục sao lưu Android (Auto Backup)
*   **Triệu chứng:** Người dùng đổi máy hoặc gỡ app cài lại thì app bị crash liên tục khi vừa khởi động.
*   **Nguyên nhân:** Tính năng Auto Backup của Android tự động sao lưu file Shared Preferences đã được mã hóa của `flutter_secure_storage` lên cloud, nhưng không sao lưu khóa giải mã nằm trong chip bảo mật cứng Keystore. Khi khôi phục ở máy mới, app cố đọc file backup nhưng không giải mã được dẫn đến ném lỗi `CryptographicException` gây crash.
*   **Cách xử lý:** 
    *   Bọc tất cả các hàm đọc storage của `AuthStorage` trong khối `try-catch`.
    *   Nếu bắt được lỗi mã hóa/giải mã, gọi `_storage.deleteAll()` để reset bộ nhớ đệm và bắt đầu lại phiên đăng nhập sạch.
    *   Cân nhắc tắt tự động sao lưu dữ liệu nhạy cảm trong file `AndroidManifest.xml` (`android:allowBackup="false"`).

### Keychain iOS không tự xóa khi Gỡ Ứng dụng (Residual Keychain)
*   **Triệu chứng:** Gỡ app cài lại nhưng người dùng vẫn ở trạng thái đã đăng nhập, tuy nhiên database offline (Hive) đã bị xóa sạch dẫn đến lỗi không đồng bộ dữ liệu.
*   **Nguyên nhân:** Apple không tự động xóa Keychain khi gỡ app.
*   **Cách xử lý:** Sử dụng một cờ hiệu `is_first_run` lưu trong `shared_preferences` (vì `shared_preferences` luôn bị xóa khi gỡ cài đặt app). Ở lần khởi chạy đầu tiên, nếu phát hiện cờ này chưa được set, hãy gọi lệnh xóa sạch Keychain để dọn dẹp bộ nhớ đệm cũ:
    ```dart
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('is_first_run') ?? true) {
      await secureStorage.deleteAll(); // Xoá sạch keychain cũ
      await prefs.setBool('is_first_run', false);
    }
    ```

---

## 6. Tối ưu hóa UI/UX & Hiệu năng trên Mobile

### Điều chỉnh Emoji / Sticker Picker
*   Tránh sử dụng popover lơ lửng (`OverlayPortal`) với chiều rộng cố định lớn hơn chiều rộng màn hình mobile.
*   Trên mobile, hãy chuyển picker thành dạng hiển thị **inline** dưới đáy màn hình (đè lên vị trí bàn phím ảo cũ) hoặc sử dụng `showModalBottomSheet`.

### Giới hạn Bộ nhớ Giải mã Hình ảnh (Image Memory Limit)
*   Để tránh lỗi tràn bộ nhớ (OutOfMemory) trên các thiết bị cấu hình thấp khi cuộn tin nhắn chứa nhiều ảnh:
    *   Sử dụng tham số `memCacheWidth` và `memCacheHeight` trên `CachedNetworkImage` để giới hạn độ phân giải ảnh giải mã trong RAM về đúng kích thước hiển thị trên UI, thay vì giải mã toàn bộ ảnh gốc dung lượng lớn.

### Nén File & Theo dõi Tiến trình gửi
*   Chủ động nén hình ảnh/video bằng thư viện client-side trước khi gửi lên API Server.
*   Sử dụng thư viện HTTP hỗ trợ báo cáo tiến trình upload (như `dio` hoặc tùy biến stream) để hiển thị tiến độ gửi file cho người dùng di động (ví dụ: *"Đang gửi: 80%"*).

---

## 7. Tối Ưu Hóa Kiến Trúc & Trải Nghiệm Chat Chuyên Sâu (Advanced Chat Architecture)

Đối với một ứng dụng nhắn tin thời gian thực ở quy mô sản xuất (Production-ready), việc tối ưu hoá kiến trúc để tiết kiệm băng thông mạng, giảm tải cho CPU/RAM thiết bị và bảo vệ tài nguyên máy chủ là tối quan trọng.

### 🔴 Điểm Nghẽn Hiệu Năng: Lạm dụng `ref.invalidate(conversationsProvider)`
*   **Hiện trạng:** Trong [global_chat_listener.dart](file:///Users/phiennv/my_projects/app-chat/chat_frontend/lib/services/global_chat_listener.dart) ở dòng 125, mỗi khi nhận được tin nhắn realtime từ Centrifugo, ứng dụng thực hiện `ref.invalidate(conversationsProvider)`. Điều này bắt buộc ứng dụng phải gửi một truy vấn HTTP `GET /api/conversations` lên server để tải lại toàn bộ danh sách hội thoại nhằm cập nhật tin nhắn mới nhất và badge chưa đọc.
*   **Tác hại trên di động:**
    1.  **Hao pin cực lớn:** Việc gửi HTTP request liên tục mỗi khi có tin nhắn mới sẽ đánh thức và giữ chip sóng di động (cellular radio chip) ở trạng thái tiêu thụ năng lượng cao (Radio High-Power State). Nếu người dùng ở trong các nhóm chat hoạt động mạnh (ví dụ 1 tin nhắn/giây), thiết bị sẽ cạn pin chỉ sau vài giờ.
    2.  **Quá tải Server:** Khi số lượng client di động tăng lên, mỗi tin nhắn gửi đi sẽ nhân bản số lượng request kéo (pull) HTTP lên gấp hàng nghìn lần, dễ gây sập API Server.
    3.  **UI Jank (Giật lag):** Việc giải mã dữ liệu JSON của toàn bộ danh sách hội thoại liên tục trên Main Thread gây nghẽn giao diện.
*   **Giải pháp xử lý:**
    *   **Cập nhật Cục bộ (In-Memory Mutation):** Thay vì hủy trạng thái và fetch lại từ mạng, hãy chuyển `ConversationsProvider` thành một `StateNotifier` hoặc `Notifier` của Riverpod.
    *   Khi có tin nhắn mới đẩy qua socket, client tự động cập nhật phần tử tương ứng trong danh sách hội thoại ngay tại bộ nhớ (Sắp xếp lại thứ tự hội thoại lên đầu, cập nhật preview tin nhắn mới nhất, tăng số unread count cục bộ). Chỉ fetch lại từ server khi app mở lại sau thời gian dài offline.

### Dự Phòng Giao Thức Kết Nối (Fallback Transports) trên Mobile Carrier
*   **Vấn đề:** Giao thức WebSocket thuần yêu cầu kết nối TCP liên tục trên cổng chuyên dụng. Trên mạng di động của một số nhà mạng hoặc mạng Wi-Fi công cộng (sân bay, quán cafe) có cấu hình tường lửa (firewall/proxy) nghiêm ngặt, cổng kết nối WebSocket có thể bị chặn hoàn toàn.
*   **Giải pháp:** 
    *   Cấu hình Centrifugo Client hỗ trợ cơ chế tự động hạ cấp giao thức kết nối (protocol fallback) sang **Server-Sent Events (SSE)** hoặc **HTTP Long-Polling**.
    *   SSE chạy trên giao thức HTTP/HTTPS tiêu chuẩn (cổng 80/443) nên hầu như không bao giờ bị chặn và hoạt động cực kỳ bền bỉ trên sóng di động chập chờn.

### Đồng bộ hóa trạng thái Đọc Đa Thiết Bị (Multi-Device Read Receipt Sync)
*   **Vấn đề:** Người dùng đăng nhập đồng thời trên cả điện thoại và máy tính. Khi họ đọc tin nhắn trên máy tính, chấm đỏ thông báo chưa đọc trên điện thoại phải biến mất ngay lập tức và ngược lại.
*   **Giải pháp:** 
    *   Khi nhận được event `ChatReadEvent` hoặc `ChatReadAllSyncEvent` từ Centrifugo, hãy cập nhật ngay trạng thái đọc cục bộ của hội thoại đó để ẩn unread badge trên giao diện di động.
    *   Khi ứng dụng di động chuyển từ background lên foreground (`AppLifecycleState.resumed`), hãy thực hiện một request gọi API đồng bộ nhanh trạng thái đọc (`GET /api/conversations/unread-sync`) để quét sạch các chấm đỏ chưa đọc đã được xử lý từ các thiết bị khác khi app di động đang offline.

### Tối ưu hóa Database: Chuyển đổi từ Hive sang Isar hoặc SQLite (Drift)
*   **Vấn đề:** Hive là cơ sở dữ liệu NoSQL dạng key-value, hoạt động bằng cách tải toàn bộ chỉ mục (index) và bản ghi của box đang mở vào bộ nhớ RAM. Khi lịch sử chat cục bộ tích lũy qua nhiều năm lên đến hàng chục nghìn tin nhắn, Hive sẽ ngốn lượng lớn RAM và việc ghi file đồng bộ có thể block UI thread.
*   **Giải pháp lâu dài:** 
    *   Cân nhắc di chuyển sang **Isar** hoặc **Drift (SQLite)** khi ứng dụng đạt quy mô lớn. 
    *   Cả hai đều hỗ trợ lazy-loading cực tốt (chỉ tải lên RAM các tin nhắn đang hiển thị trên màn hình), cho phép tìm kiếm văn bản toàn văn (Full-Text Search - FTS) nhanh chóng và có thể chạy bất đồng bộ hoàn toàn trên các **Flutter Isolates (luồng nền độc lập)** giúp giao diện di động đạt độ mượt mà 120 FPS ổn định.

