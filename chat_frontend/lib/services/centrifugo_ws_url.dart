/// Chọn địa chỉ WebSocket để nối tới Centrifugo.
///
/// Ba nguồn cùng nói về một thứ nên phải có thứ tự rõ ràng:
///  - [configuredWsUrl] — `CENTRIFUGO_WS_URL` truyền lúc chạy (`env/*.json`),
///  - [serverWsUrl] — địa chỉ backend trả kèm token realtime,
///  - phép đổi `localhost` → `10.0.2.2` cho máy ảo Android.
///
/// Tách khỏi `centrifugo_service.dart` để kiểm được bằng test: chôn trong
/// `connect()` thì chỉ phát hiện sai bằng cách cầm từng loại máy chạy thử.
library;

/// Địa chỉ máy chủ nhìn từ BÊN TRONG máy ảo Android — `localhost` ở đó là chính
/// máy ảo, không phải máy đang chạy backend.
const String androidEmulatorHost = '10.0.2.2';

/// Địa chỉ cuối cùng để mở WebSocket.
///
/// Bản release luôn nghe [serverWsUrl] ([isDebugBuild] = false): địa chỉ realtime
/// của bản đã giao khách phải do máy chủ quyết định, để build nhầm file env
/// không biến thành một app trỏ sang hệ thống của khách khác.
///
/// Bản debug ưu tiên [configuredWsUrl] khi nó được truyền, vì đó là thứ người
/// đang dev vừa chọn: `dev.json` cho máy thật nối qua USB, `dev-lan.json` cho
/// Wi-Fi, `dev-android.json` cho máy ảo. Không truyền thì giữ nguyên hành vi cũ
/// — nghe máy chủ, và đổi loopback sang [androidEmulatorHost] để máy ảo còn nối
/// được. Phép đổi đó CHỈ đúng với máy ảo, nên khi đã có cấu hình tường minh thì
/// không áp dụng nữa.
String resolveCentrifugoWsUrl({
  required String configuredWsUrl,
  required String serverWsUrl,
  required bool isAndroid,
  required bool isDebugBuild,
}) {
  if (isDebugBuild && configuredWsUrl.isNotEmpty) return configuredWsUrl;
  if (!isAndroid) return serverWsUrl;
  return serverWsUrl
      .replaceAll('localhost', androidEmulatorHost)
      .replaceAll('127.0.0.1', androidEmulatorHost);
}
