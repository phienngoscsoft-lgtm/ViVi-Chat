import 'dart:async';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/models/server_health.dart';
import 'package:chat_frontend/data/server_health_repository.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:chat_frontend/services/connection_monitor.dart';
import 'package:chat_frontend/services/device_network_status.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeHealthRepository extends ServerHealthRepository {
  ServerHealthProbe nextProbe;
  int probeCount = 0;

  _FakeHealthRepository(this.nextProbe);

  @override
  Future<ServerHealthProbe> probe() async {
    probeCount++;
    return nextProbe;
  }
}

class _FakeDeviceNetwork extends DeviceNetworkStatus {
  bool hasInterface = true;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<bool> hasNetworkInterface() async => hasInterface;

  Future<void> dispose() => _changes.close();
}

void main() {
  late StreamController<CentrifugoState> realtimeStates;
  late _FakeDeviceNetwork deviceNetwork;

  setUp(() {
    realtimeStates = StreamController<CentrifugoState>.broadcast();
    deviceNetwork = _FakeDeviceNetwork();
    serverReachabilitySignal.value = null;
  });

  tearDown(() async {
    await realtimeStates.close();
    await deviceNetwork.dispose();
  });

  ConnectionMonitor monitorWith(
    ServerHealthRepository repository, {
    CentrifugoState realtimeState = CentrifugoState.failed,
    bool inBackground = false,
  }) {
    return ConnectionMonitor(
      healthRepository: repository,
      realtimeStateStream: realtimeStates.stream,
      isAppInBackground: () => inBackground,
      initialRealtimeState: realtimeState,
      deviceNetwork: deviceNetwork,
    );
  }

  const respondedHealthy = ServerHealthProbe(
    outcome: ServerProbeOutcome.responded,
    httpStatus: 200,
    databaseUp: true,
    realtimeUp: true,
  );

  group('Quy trách nhiệm cho phía máy chủ', () {
    test(
      'Máy chủ từ chối kết nối → serverUnavailable, quy cho máy chủ',
      () async {
        final monitor = monitorWith(
          _FakeHealthRepository(
            const ServerHealthProbe(outcome: ServerProbeOutcome.refused),
          ),
        );
        addTearDown(monitor.dispose);

        await monitor.checkNow();

        expect(monitor.state.fault, ConnectionFault.serverUnavailable);
        expect(monitor.state.blame, ConnectionBlame.server);
      },
    );

    test('Máy chủ trả 500 → serverUnavailable dù nó có trả lời', () async {
      final monitor = monitorWith(
        _FakeHealthRepository(
          const ServerHealthProbe(
            outcome: ServerProbeOutcome.responded,
            httpStatus: 500,
          ),
        ),
      );
      addTearDown(monitor.dispose);

      await monitor.checkNow();

      expect(monitor.state.fault, ConnectionFault.serverUnavailable);
      expect(monitor.state.blame, ConnectionBlame.server);
    });

    test(
      'Máy chủ tự báo cơ sở dữ liệu hỏng → serverDegraded, quy cho máy chủ',
      () async {
        final monitor = monitorWith(
          _FakeHealthRepository(
            const ServerHealthProbe(
              outcome: ServerProbeOutcome.responded,
              httpStatus: 200,
              databaseUp: false,
              realtimeUp: true,
            ),
          ),
        );
        addTearDown(monitor.dispose);

        await monitor.checkNow();

        expect(monitor.state.fault, ConnectionFault.serverDegraded);
        expect(monitor.state.blame, ConnectionBlame.server);
      },
    );
  });

  group('Quy trách nhiệm cho mạng của người dùng', () {
    test(
      'Thiết bị không còn giao diện mạng nào → deviceOffline, không cần hỏi máy chủ',
      () async {
        deviceNetwork.hasInterface = false;
        final repository = _FakeHealthRepository(respondedHealthy);
        final monitor = monitorWith(repository);
        addTearDown(monitor.dispose);

        await monitor.checkNow();

        expect(monitor.state.fault, ConnectionFault.deviceOffline);
        expect(monitor.state.blame, ConnectionBlame.client);
        expect(
          repository.probeCount,
          0,
          reason: 'Mất mạng hẳn thì hỏi máy chủ cũng vô ích',
        );
      },
    );

    test(
      'Không tìm được đường tới máy chủ → networkPathBroken, quy cho mạng người dùng',
      () async {
        final monitor = monitorWith(
          _FakeHealthRepository(
            const ServerHealthProbe(outcome: ServerProbeOutcome.unreachable),
          ),
        );
        addTearDown(monitor.dispose);

        await monitor.checkNow();

        expect(monitor.state.fault, ConnectionFault.networkPathBroken);
        expect(monitor.state.blame, ConnectionBlame.client);
      },
    );
  });

  group('Không đủ bằng chứng thì không quy chụp', () {
    test(
      'Hết thời gian chờ → undetermined chứ không đổ lỗi bừa cho bên nào',
      () async {
        final monitor = monitorWith(
          _FakeHealthRepository(
            const ServerHealthProbe(outcome: ServerProbeOutcome.timedOut),
          ),
        );
        addTearDown(monitor.dispose);

        await monitor.checkNow();

        expect(monitor.state.fault, ConnectionFault.undetermined);
        expect(monitor.state.blame, ConnectionBlame.undetermined);
      },
    );

    test(
      'Máy chủ khoẻ nhưng kênh realtime của máy này không nối được → realtimeUnavailable',
      () async {
        final monitor = monitorWith(_FakeHealthRepository(respondedHealthy));
        addTearDown(monitor.dispose);

        await monitor.checkNow();

        expect(monitor.state.fault, ConnectionFault.realtimeUnavailable);
        expect(monitor.state.blame, ConnectionBlame.undetermined);
      },
    );
  });

  group('Hồi phục', () {
    test('Mọi thứ tốt và realtime đã nối → không báo lỗi gì', () async {
      final monitor = monitorWith(
        _FakeHealthRepository(respondedHealthy),
        realtimeState: CentrifugoState.connected,
      );
      addTearDown(monitor.dispose);

      await monitor.checkNow();

      expect(monitor.state.fault, ConnectionFault.none);
      expect(monitor.state.isHealthy, isTrue);
    });

    test(
      'Kênh realtime nối lại được → xoá cảnh báo ngay, không chờ kiểm tra lại',
      () async {
        final monitor = monitorWith(
          _FakeHealthRepository(
            const ServerHealthProbe(outcome: ServerProbeOutcome.refused),
          ),
        );
        addTearDown(monitor.dispose);
        await monitor.checkNow();
        expect(monitor.state.fault, ConnectionFault.serverUnavailable);

        realtimeStates.add(CentrifugoState.connected);
        await Future<void>.delayed(Duration.zero);

        expect(monitor.state.fault, ConnectionFault.none);
        expect(monitor.state.faultSince, isNull);
      },
    );

    test(
      'Mốc bắt đầu sự cố giữ nguyên qua nhiều lần kiểm tra liên tiếp',
      () async {
        final monitor = monitorWith(
          _FakeHealthRepository(
            const ServerHealthProbe(outcome: ServerProbeOutcome.refused),
          ),
        );
        addTearDown(monitor.dispose);

        await monitor.checkNow();
        final firstSeenAt = monitor.state.faultSince;
        await monitor.checkNow();

        expect(monitor.state.faultSince, firstSeenAt);
      },
    );
  });

  group('Ứng dụng chạy nền', () {
    test(
      'Đang ở nền → bỏ qua tín hiệu, không hỏi máy chủ (mobile chủ động ngắt realtime)',
      () async {
        final repository = _FakeHealthRepository(respondedHealthy);
        final monitor = monitorWith(repository, inBackground: true);
        addTearDown(monitor.dispose);

        realtimeStates.add(CentrifugoState.disconnected);
        await Future<void>.delayed(Duration.zero);

        expect(repository.probeCount, 0);
      },
    );
  });

  group('Mạng yếu', () {
    const slowButHealthy = ServerHealthProbe(
      outcome: ServerProbeOutcome.responded,
      httpStatus: 200,
      databaseUp: true,
      realtimeUp: true,
      latencyMs: 3000,
    );

    test(
      'Máy chủ trả lời nhưng rất chậm → slowLink, nghiêng về đường truyền',
      () async {
        final monitor = monitorWith(
          _FakeHealthRepository(slowButHealthy),
          realtimeState: CentrifugoState.connected,
        );
        addTearDown(monitor.dispose);

        await monitor.checkNow();

        expect(monitor.state.fault, ConnectionFault.slowLink);
        expect(monitor.state.blame, ConnectionBlame.undetermined);
      },
    );

    test(
      'Chậm VÀ realtime chết → báo mạng yếu, KHÔNG đổ cho tường lửa/proxy',
      () async {
        final monitor = monitorWith(_FakeHealthRepository(slowButHealthy));
        addTearDown(monitor.dispose);

        await monitor.checkNow();

        expect(
          monitor.state.fault,
          ConnectionFault.slowLink,
          reason:
              'Đường truyền chậm là nguyên nhân, WebSocket đứt chỉ là hệ quả',
        );
      },
    );

    test(
      'Realtime rớt 3 lần trong cửa sổ dù máy chủ vẫn tốt → slowLink',
      () async {
        final monitor = monitorWith(
          _FakeHealthRepository(respondedHealthy),
          realtimeState: CentrifugoState.connected,
        );
        addTearDown(monitor.dispose);

        for (var i = 0; i < 3; i++) {
          realtimeStates.add(CentrifugoState.failed);
          await Future<void>.delayed(Duration.zero);
          realtimeStates.add(CentrifugoState.connected);
          await Future<void>.delayed(Duration.zero);
        }
        await monitor.checkNow();

        expect(monitor.state.fault, ConnectionFault.slowLink);
      },
    );

    test(
      'Máy chủ chết rồi hồi phục (một lần đảo chiều) → KHÔNG bị coi là chập chờn',
      () async {
        final repository = _FakeHealthRepository(
          const ServerHealthProbe(outcome: ServerProbeOutcome.refused),
        );
        final monitor = monitorWith(
          repository,
          realtimeState: CentrifugoState.connected,
        );
        addTearDown(monitor.dispose);

        await monitor.checkNow();
        expect(monitor.state.fault, ConnectionFault.serverUnavailable);

        repository.nextProbe = respondedHealthy;
        await monitor.checkNow();

        expect(
          monitor.state.fault,
          ConnectionFault.none,
          reason: 'Hỏng rồi khỏi là chuyện thường, không phải mạng chập chờn',
        );
      },
    );
  });

  group('Chống nhấp nháy', () {
    test('Kết luận mới chỉ đổi banner khi lặp lại ở lần kiểm kế tiếp', () {
      fakeAsync((async) {
        // Controller dựng bên trong vùng thời gian giả để các sự kiện stream
        // cũng chạy theo đồng hồ giả.
        final states = StreamController<CentrifugoState>.broadcast();
        final monitor = ConnectionMonitor(
          healthRepository: _FakeHealthRepository(
            const ServerHealthProbe(outcome: ServerProbeOutcome.refused),
          ),
          realtimeStateStream: states.stream,
          isAppInBackground: () => false,
          initialRealtimeState: CentrifugoState.connected,
          deviceNetwork: deviceNetwork,
        );

        states.add(CentrifugoState.failed);
        async.elapse(ConnectionMonitor.realtimeGraceDelay + _oneSecond);

        expect(
          monitor.state.fault,
          ConnectionFault.none,
          reason: 'Lần đo đầu mới chỉ là nghi ngờ, chưa được hiện lên',
        );

        async.elapse(ConnectionMonitor.confirmationDelay + _oneSecond);

        expect(monitor.state.fault, ConnectionFault.serverUnavailable);

        monitor.dispose();
        states.close();
      });
    });

    test(
      'Người dùng tự bấm "Kiểm tra lại" → hiện kết luận ngay, không bắt chờ xác nhận',
      () async {
        final monitor = monitorWith(
          _FakeHealthRepository(
            const ServerHealthProbe(outcome: ServerProbeOutcome.refused),
          ),
        );
        addTearDown(monitor.dispose);

        await monitor.checkNow();

        expect(monitor.state.fault, ConnectionFault.serverUnavailable);
      },
    );
  });
}

const _oneSecond = Duration(seconds: 1);
