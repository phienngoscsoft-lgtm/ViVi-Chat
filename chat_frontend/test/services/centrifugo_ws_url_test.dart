import 'package:chat_frontend/services/centrifugo_ws_url.dart';
import 'package:flutter_test/flutter_test.dart';

const _serverSaysLocalhost = 'ws://localhost:8000/connection/websocket';
const _emulatorUrl = 'ws://10.0.2.2:8000/connection/websocket';
const _lanUrl = 'ws://192.168.0.105:8000/connection/websocket';
const _productionUrl =
    'wss://chat.sync.greentomatoes.online/connection/websocket';

void main() {
  group('Bản debug — địa chỉ trong env/*.json quyết định', () {
    test(
      'Máy thật Android nối qua USB (dev.json) → giữ localhost, KHÔNG bẻ sang máy ảo',
      () {
        expect(
          resolveCentrifugoWsUrl(
            configuredWsUrl: _serverSaysLocalhost,
            serverWsUrl: _serverSaysLocalhost,
            isAndroid: true,
            isDebugBuild: true,
          ),
          _serverSaysLocalhost,
          reason: 'bẻ sang 10.0.2.2 là lý do máy thật không nối được realtime',
        );
      },
    );

    test(
      'Máy ảo Android (dev-android.json) → dùng đúng 10.0.2.2 như file ghi',
      () {
        expect(
          resolveCentrifugoWsUrl(
            configuredWsUrl: _emulatorUrl,
            serverWsUrl: _serverSaysLocalhost,
            isAndroid: true,
            isDebugBuild: true,
          ),
          _emulatorUrl,
        );
      },
    );

    test('Máy thật qua Wi-Fi (dev-lan.json) → dùng IP LAN', () {
      expect(
        resolveCentrifugoWsUrl(
          configuredWsUrl: _lanUrl,
          serverWsUrl: _serverSaysLocalhost,
          isAndroid: true,
          isDebugBuild: true,
        ),
        _lanUrl,
      );
    });

    test('Không truyền cấu hình → nghe máy chủ, máy ảo vẫn được bẻ như cũ', () {
      expect(
        resolveCentrifugoWsUrl(
          configuredWsUrl: '',
          serverWsUrl: _serverSaysLocalhost,
          isAndroid: true,
          isDebugBuild: true,
        ),
        _emulatorUrl,
      );
    });

    test(
      'Web/iOS/desktop không truyền cấu hình → nghe máy chủ, không bẻ gì',
      () {
        expect(
          resolveCentrifugoWsUrl(
            configuredWsUrl: '',
            serverWsUrl: _serverSaysLocalhost,
            isAndroid: false,
            isDebugBuild: true,
          ),
          _serverSaysLocalhost,
        );
      },
    );
  });

  group('Bản release — luôn nghe máy chủ', () {
    test(
      'Build nhầm file env của khách khác → vẫn nối đúng hệ thống máy chủ trả về',
      () {
        expect(
          resolveCentrifugoWsUrl(
            configuredWsUrl:
                'wss://chat.sync.greentomatoes.online/connection/websocket',
            serverWsUrl: _productionUrl,
            isAndroid: true,
            isDebugBuild: false,
          ),
          _productionUrl,
          reason: 'bản đã giao khách không được để file env quyết định',
        );
      },
    );

    test(
      'Android release nhận địa chỉ loopback → vẫn bẻ sang máy ảo như hành vi cũ',
      () {
        expect(
          resolveCentrifugoWsUrl(
            configuredWsUrl: '',
            serverWsUrl: 'ws://127.0.0.1:8000/connection/websocket',
            isAndroid: true,
            isDebugBuild: false,
          ),
          _emulatorUrl,
          reason: 'bản release giữ nguyên hành vi cũ, không được đổi ngầm',
        );
      },
    );

    test('iOS/desktop release → dùng nguyên địa chỉ máy chủ trả về', () {
      expect(
        resolveCentrifugoWsUrl(
          configuredWsUrl: 'ws://localhost:8000/connection/websocket',
          serverWsUrl: _productionUrl,
          isAndroid: false,
          isDebugBuild: false,
        ),
        _productionUrl,
      );
    });
  });
}
