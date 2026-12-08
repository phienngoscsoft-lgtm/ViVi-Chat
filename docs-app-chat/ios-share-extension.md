# iOS Share Extension — nhận chia sẻ từ hệ thống

Tài liệu này mô tả phần iOS của luồng "share sheet của hệ điều hành → ViVi Chat".
Phần Android không cần bước nào ở đây: `intent-filter` trong
[AndroidManifest.xml](../chat_frontend/android/app/src/main/AndroidManifest.xml) là đủ.

Trên iOS, app chỉ xuất hiện trong share sheet khi có một **Share Extension** riêng.
Extension chạy trong tiến trình khác, ghi dữ liệu vào `UserDefaults` của một
**App Group** dùng chung, rồi mở app chính bằng URL scheme
`ShareMedia-com.vivichat.app`. Không có App Group thì hai bên không thấy dữ liệu của nhau.

## Phần đã có trong repo

| Việc | Trạng thái |
|---|---|
| `AppGroupId` + `CFBundleURLTypes` trong [ios/Runner/Info.plist](../chat_frontend/ios/Runner/Info.plist) | xong |
| Cầu nối `UIScene` → plugin trong [ios/Runner/AppDelegate.swift](../chat_frontend/ios/Runner/AppDelegate.swift) | xong |
| Tầng Dart nhận & gửi (`features/share_receiver/`) | xong |
| Share Extension target (`ios/Share Extension/`), App Group ở cả hai target, Podfile | xong (2026-10-05) |
| Đăng ký App ID `com.vivichat.app.ShareExtension` + App Group trên developer portal | Xcode tự làm ở lần build có ký đầu tiên |
| Kiểm thử trên iPhone thật | **chưa làm** — ma trận ở cuối tài liệu |

### Vì sao cần `ShareIntentSceneBridge`

Runner khai báo `UIApplicationSceneManifest` (Flutter 3.41 dùng `FlutterSceneDelegate`),
nên iOS gọi `scene(_:openURLContexts:)` chứ **không** còn gọi
`application(_:open:options:)`. Plugin `receive_sharing_intent 1.8.1` chỉ đăng ký
qua `addApplicationDelegate`, tự nó sẽ không bao giờ thấy URL của extension.
Cầu nối trong `AppDelegate.swift` đăng ký thêm một `FlutterSceneLifeCycleDelegate`
và chuyển tiếp cả hai đường vào: app đang sống (`openURLContexts`) và khởi động
lạnh từ share sheet (`willConnectTo`, phải đi đường `didFinishLaunchingWithOptions`
của plugin để dữ liệu vào `initialMedia`).

## Target đã được dựng thế nào

Các bước dưới đây ĐÃ được thực hiện và nằm sẵn trong repo; giữ lại làm tài liệu để dựng lại
khi cần (đổi bundle id, thêm một phần mở rộng khác) hoặc để đối chiếu khi build hỏng.

Ba chỗ khác với hướng dẫn gốc của plugin:

- `MainInterface.storyboard` nằm thẳng trong `ios/Share Extension/`, không qua `Base.lproj`.
- Target dùng `Flutter/ShareExtension.{debug,release}.xcconfig` làm cấu hình nền. Hai file
  này kéo `Generated.xcconfig` vào để `$(FLUTTER_BUILD_NAME)` / `$(FLUTTER_BUILD_NUMBER)`
  trong `Info.plist` có giá trị — thiếu chúng phần mở rộng không có số phiên bản và bị App
  Store từ chối. Vì đã có cấu hình nền riêng, `pod install` in cảnh báo "did not set the
  base configuration" cho cấu hình Profile; cảnh báo đó vô hại, cùng loại với cảnh báo sẵn
  có của target `Runner`.
- Target có `FRAMEWORK_SEARCH_PATHS[sdk=…]` trỏ thẳng vào `Flutter.xcframework` trong
  `$(FLUTTER_ROOT)/bin/cache/artifacts/engine/` (cùng thư mục `podhelper` của Flutter gán cho
  các pod). Thiếu nó, build sạch báo `'Flutter/Flutter.h' file not found` khi biên dịch
  module `receive_sharing_intent`: phần mở rộng được build TRƯỚC bước Runner chép
  `Flutter.framework` vào thư mục sản phẩm. Lỗi này tự biến mất ở lần build thứ hai (framework
  đã nằm sẵn từ lần trước) nên rất dễ tưởng đã ổn — luôn kiểm bằng `flutter clean` rồi build.

Mở `chat_frontend/ios/Runner.xcworkspace` (workspace, không phải project).

### 1. Tạo target

`File > New > Target… > Share Extension`

- Product Name: **`Share Extension`** (đúng tên này — Podfile và tài liệu dựa vào nó)
- Bundle Identifier: `com.vivichat.app.ShareExtension`
- Language: Swift
- Bỏ tick **Activate scheme** khi Xcode hỏi.

Sau khi tạo, vào tab **General** của target `Share Extension`, đặt
**Minimum Deployments = iOS 15.0** cho khớp Runner.

### 2. Bật App Groups cho **cả hai** target

Với từng target (`Runner` và `Share Extension`): tab **Signing & Capabilities**
→ `+ Capability` → **App Groups** → thêm container:

```
group.com.vivichat.app
```

Cả hai target dùng Apple Team của bạn (đặt ở Signing & Capabilities), Automatic signing. Xcode sẽ tự đăng ký
App ID `com.vivichat.app.ShareExtension` kèm App Group trên developer portal.

> Tên group được ghi thẳng (không dùng biến `$(CUSTOM_GROUP_ID)`) trong cả hai
> `Info.plist` để hai target không thể lệch nhau.

### 3. Thay nội dung `ios/Share Extension/Info.plist`

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>AppGroupId</key>
	<string>group.com.vivichat.app</string>
	<key>CFBundleVersion</key>
	<string>$(FLUTTER_BUILD_NUMBER)</string>
	<key>CFBundleShortVersionString</key>
	<string>$(FLUTTER_BUILD_NAME)</string>
	<key>NSExtension</key>
	<dict>
		<key>NSExtensionAttributes</key>
		<dict>
			<key>PHSupportedMediaTypes</key>
			<array>
				<string>Video</string>
				<string>Image</string>
			</array>
			<key>NSExtensionActivationRule</key>
			<dict>
				<key>NSExtensionActivationSupportsText</key>
				<true/>
				<key>NSExtensionActivationSupportsWebURLWithMaxCount</key>
				<integer>1</integer>
				<key>NSExtensionActivationSupportsImageWithMaxCount</key>
				<integer>20</integer>
				<key>NSExtensionActivationSupportsMovieWithMaxCount</key>
				<integer>10</integer>
				<key>NSExtensionActivationSupportsFileWithMaxCount</key>
				<integer>10</integer>
			</dict>
		</dict>
		<key>NSExtensionMainStoryboard</key>
		<string>MainInterface</string>
		<key>NSExtensionPointIdentifier</key>
		<string>com.apple.share-services</string>
	</dict>
</dict>
</plist>
```

### 4. Thay nội dung `ios/Share Extension/ShareViewController.swift`

```swift
import receive_sharing_intent

/// Toàn bộ phần xử lý nằm trong RSIShareViewController của plugin: ghi dữ liệu
/// vào App Group rồi mở app chính. Màn chọn người nhận là màn Flutter
/// `/share-receiver`, không dựng UI riêng ở đây.
class ShareViewController: RSIShareViewController {
}
```

### 5. Podfile

Lồng target mới vào trong `target 'Runner'` của
[ios/Podfile](../chat_frontend/ios/Podfile):

```ruby
target 'Runner' do
  use_frameworks!

  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
  target 'RunnerTests' do
    inherit! :search_paths
  end

  target 'Share Extension' do
    inherit! :search_paths
  end
end
```

Rồi chạy:

```bash
cd chat_frontend/ios && pod install
```

> Chỉ thêm khối này **sau khi** target đã tồn tại trong Xcode — `pod install`
> sẽ báo lỗi "unable to find a target named Share Extension" nếu làm ngược lại.

### 6. Thứ tự Build Phases

Target `Runner` → tab **Build Phases** → kéo **`Embed Foundation Extensions`**
lên **trên** **`Thin Binary`**. Bỏ qua bước này sẽ gặp lỗi biên dịch
`no such module 'receive_sharing_intent'` khi build extension.

## Kiểm thử

```bash
cd chat_frontend && flutter build ios --debug
```

Rồi chạy trên iPhone thật (share sheet không đầy đủ trên simulator) và thử
theo ma trận: ảnh đơn, nhiều ảnh, video, PDF từ Files, text từ Notes, link từ
Safari — mỗi loại thử lúc app đang mở, chạy nền, tắt hẳn, và lúc chưa đăng nhập
(nội dung phải được giữ lại và mở màn chọn người nhận ngay sau khi đăng nhập).
