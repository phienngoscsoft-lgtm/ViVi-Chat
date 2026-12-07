import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/call_repository.dart';
import 'package:chat_frontend/data/models/call.dart';
import 'package:chat_frontend/features/call/call_controller.dart';
import 'package:chat_frontend/features/call/call_state.dart';
import 'package:chat_frontend/features/call/native_call_ui_session.dart';
import 'package:chat_frontend/services/call_data_channel.dart';
import 'package:chat_frontend/services/call_foreground_service.dart';
import 'package:chat_frontend/services/call_lock_screen_service.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/services/call_proximity_service.dart';
import 'package:chat_frontend/services/call_push_api.dart';
import 'package:chat_frontend/services/call_push_service.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';

class _MockCallRepository extends Mock implements CallRepository {}

class _MockCallMediaService extends Mock implements CallMediaService {}

class _MockCallPushApi extends Mock implements CallPushApi {}

class _MockCallkitBridge extends Mock implements CallkitBridge {}

class _NoopForegroundService extends CallForegroundService {
  @override
  Future<void> start({required bool video}) async {}

  @override
  Future<void> stop() async {}
}

class _NoopProximityService extends CallProximityService {
  @override
  Future<void> setActive(bool value) async {}
}

class _NoopLockScreenService extends CallLockScreenService {
  @override
  Future<void> setShowOverLockScreen(bool value) async {}
}

class _SilentRingtone implements CallRingtone {
  bool ringing = false;

  @override
  void start({bool outgoing = false, bool speakerOn = false}) => ringing = true;

  @override
  void stop() => ringing = false;

  @override
  void prime() {}

  @override
  void dispose() {}
}

/// iOS: màn hình cuộc gọi của hệ thống (CallKit) nối vào luồng cuộc gọi của app.
void main() {
  // Luồng "bấm Nghe thất bại" tra navigator gốc để hiện toast.
  TestWidgetsFlutterBinding.ensureInitialized();

  const callId = 'call_1';
  const ringCheckInterval = Duration(seconds: 2);

  late _MockCallRepository repo;
  late _MockCallMediaService media;
  late _MockCallPushApi pushApi;
  late _MockCallkitBridge callkit;
  late _SilentRingtone ringtone;
  late StreamController<CallkitAction> actions;
  late CallPushService pushService;
  late CallController controller;
  late ProviderContainer container;

  const joinInfo = CallJoinInfo(
    call: Call(
      id: callId,
      conversationId: 'c_1',
      initiatorId: 'u_alice',
      mediaType: 'audio',
      status: 'active',
    ),
    livekitUrl: 'ws://localhost:7880',
    livekitToken: 'token',
  );

  Call callWithStatus(String status) => Call(
    id: callId,
    conversationId: 'c_1',
    initiatorId: 'u_alice',
    mediaType: 'audio',
    status: status,
  );

  const invite = CallInviteEvent(
    callId: callId,
    conversationId: 'c_1',
    isRoom: false,
    mediaType: 'audio',
    initiatorId: 'u_alice',
    initiatorName: 'Alice',
    at: 0,
  );

  void systemUiShows(List<NativeCall> calls) {
    when(() => callkit.activeCalls()).thenAnswer((_) async => calls);
  }

  /// Dựng phiên như lần build đầu tiên của app.
  void startSession() => container.read(systemCallUiSessionProvider);

  Future<void> emit(CallkitAction action) async {
    actions.add(action);
    await Future<void>.delayed(Duration.zero);
  }

  setUp(() {
    repo = _MockCallRepository();
    media = _MockCallMediaService();
    pushApi = _MockCallPushApi();
    callkit = _MockCallkitBridge();
    ringtone = _SilentRingtone();
    actions = StreamController<CallkitAction>.broadcast();

    when(() => media.stateStream).thenAnswer((_) => const Stream.empty());
    when(
      () => media.callDataStream,
    ).thenAnswer((_) => const Stream<CallDataEvent>.empty());
    when(
      () => media.roomChangedStream,
    ).thenAnswer((_) => const Stream<void>.empty());
    when(() => media.hasRemoteParticipants).thenReturn(false);
    when(() => media.disconnect()).thenAnswer((_) async {});
    when(
      () => media.connect(
        url: any(named: 'url'),
        token: any(named: 'token'),
      ),
    ).thenAnswer((_) async {});
    when(() => media.enableMicrophoneWithRetry()).thenAnswer((_) async => true);
    when(() => media.setMicrophoneEnabled(any())).thenAnswer((_) async {});
    when(() => media.setSpeakerphoneOn(any())).thenAnswer((_) async {});

    when(() => repo.accept(callId)).thenAnswer((_) async => joinInfo);
    when(() => repo.leave(any())).thenAnswer((_) async {});
    when(() => repo.decline(any())).thenAnswer((_) async {});

    when(() => callkit.systemOwnsCallUi).thenReturn(true);
    when(() => callkit.actions).thenAnswer((_) => actions.stream);
    when(() => callkit.endCall(any())).thenAnswer((_) async {});
    when(() => callkit.hideIncoming(any())).thenAnswer((_) async {});
    when(() => callkit.endAllCalls()).thenAnswer((_) async {});
    systemUiShows(const []);

    pushService = CallPushService(api: pushApi, callkit: callkit);
    controller = CallController(
      repo,
      media,
      ringtone: ringtone,
      ensurePermissions: ({required bool video}) async {},
      foregroundService: _NoopForegroundService(),
      proximityService: _NoopProximityService(),
      lockScreenService: _NoopLockScreenService(),
      pushService: pushService,
    );
    container = ProviderContainer(
      overrides: [
        callPushServiceProvider.overrideWithValue(pushService),
        callRepositoryProvider.overrideWithValue(repo),
        callControllerProvider.overrideWith((ref) => controller),
      ],
    );
  });

  tearDown(() {
    container.dispose();
    pushService.dispose();
    actions.close();
  });

  group('Hệ thống bắt đầu đổ chuông', () {
    test('lớp phủ trong app đang reo cùng cuộc → lớp phủ nhường lại', () async {
      startSession();
      controller.handleInvite(invite);
      expect(ringtone.ringing, isTrue);

      await emit(const CallkitAction(CallkitActionType.ringing, callId));

      expect(ringtone.ringing, isFalse);
      expect(controller.state.phase, CallPhase.idle);
      verifyNever(() => repo.decline(any()));
    });

    test(
      'đã nghe bằng lớp phủ trước khi push VoIP tới → dọn chuông hệ thống, cuộc gọi vẫn sống',
      () async {
        startSession();
        await controller.acceptFromPush(callId);
        systemUiShows(const [NativeCall(callId, false)]);

        await emit(const CallkitAction(CallkitActionType.ringing, callId));
        // Plugin báo lại "đã cúp" rồi "từ chối" cho chính lệnh dọn vừa rồi.
        await emit(const CallkitAction(CallkitActionType.ended, callId));
        await emit(const CallkitAction(CallkitActionType.decline, callId));

        verify(() => callkit.endCall(callId)).called(1);
        expect(controller.state.isActive, isTrue);
        verifyNever(() => repo.leave(any()));
        verifyNever(() => repo.decline(any()));
      },
    );
  });

  group('Người dùng thao tác trên màn hình hệ thống', () {
    test('bấm Nghe → vào cuộc gọi qua luồng accept', () async {
      // Chỉ kiểm phần vào cuộc gọi: mở màn hình gọi cần router thật.
      when(
        () => repo.accept(callId),
      ).thenThrow(ApiException(410, 'CALL_ENDED', 'đã kết thúc'));
      startSession();

      await emit(const CallkitAction(CallkitActionType.accept, callId));

      verify(() => repo.accept(callId)).called(1);
    });

    test(
      'bấm Nghe nhưng cuộc gọi vừa kết thúc (410) → kết thúc luôn trên màn hình hệ thống',
      () async {
        when(
          () => repo.accept(callId),
        ).thenThrow(ApiException(410, 'CALL_ENDED', 'đã kết thúc'));
        startSession();

        await emit(const CallkitAction(CallkitActionType.accept, callId));

        // Nếu không, CallKit hiện "đang đàm thoại" cho một cuộc không có tiếng.
        verify(() => callkit.endAllCalls()).called(1);
        expect(controller.state.phase, CallPhase.idle);
      },
    );

    test('bấm Từ chối → từ chối qua repository (tự làm mới phiên)', () async {
      startSession();
      // attachSession đọc activeCalls bất đồng bộ trước khi nhận sự kiện.
      await Future<void>.delayed(Duration.zero);

      await emit(const CallkitAction(CallkitActionType.decline, callId));

      verify(() => repo.decline(callId)).called(1);
      verifyNever(() => pushApi.decline(any()));
    });

    test('cúp máy khi đang đàm thoại → rời cuộc gọi', () async {
      startSession();
      await controller.acceptFromPush(callId);

      await emit(const CallkitAction(CallkitActionType.ended, callId));

      verify(() => repo.leave(callId)).called(1);
      expect(controller.state.phase, CallPhase.idle);
    });

    test('"đã cúp" của một cuộc KHÁC cuộc đang đàm thoại → bỏ qua', () async {
      startSession();
      await controller.acceptFromPush(callId);

      await emit(const CallkitAction(CallkitActionType.ended, 'call_khac'));

      verifyNever(() => repo.leave(any()));
      expect(controller.state.isActive, isTrue);
    });

    test('tắt tiếng → tắt micro của cuộc gọi', () async {
      startSession();
      await controller.acceptFromPush(callId);

      await emit(
        const CallkitAction(CallkitActionType.muteChanged, callId, muted: true),
      );

      verify(() => media.setMicrophoneEnabled(false)).called(1);
      expect(controller.state.micEnabled, isFalse);
    });
  });

  group('Theo dõi chuông — tắt khi lệnh hủy không tới được máy', () {
    test('máy chủ báo cuộc gọi đã kết thúc → tắt chuông hệ thống', () {
      fakeAsync((async) {
        systemUiShows(const [NativeCall(callId, false)]);
        when(
          () => repo.getById(callId),
        ).thenAnswer((_) async => callWithStatus('ended'));
        startSession();
        actions.add(const CallkitAction(CallkitActionType.ringing, callId));
        async.flushMicrotasks();

        async.elapse(ringCheckInterval);

        verify(() => callkit.endCall(callId)).called(1);
      });
    });

    test('cuộc gọi không còn tồn tại (404) → tắt chuông hệ thống', () {
      fakeAsync((async) {
        systemUiShows(const [NativeCall(callId, false)]);
        when(() => repo.getById(callId)).thenAnswer((_) async => null);
        startSession();
        actions.add(const CallkitAction(CallkitActionType.ringing, callId));
        async.flushMicrotasks();

        async.elapse(ringCheckInterval);

        verify(() => callkit.endCall(callId)).called(1);
      });
    });

    test('cuộc gọi còn đổ chuông → giữ chuông và hỏi tiếp nhịp sau', () {
      fakeAsync((async) {
        systemUiShows(const [NativeCall(callId, false)]);
        when(
          () => repo.getById(callId),
        ).thenAnswer((_) async => callWithStatus('ringing'));
        startSession();
        actions.add(const CallkitAction(CallkitActionType.ringing, callId));
        async.flushMicrotasks();

        async.elapse(ringCheckInterval * 3);

        verifyNever(() => callkit.endCall(any()));
        verify(() => repo.getById(callId)).called(3);
      });
    });

    // Cuộc gọi nhóm chuyển sang `active` ngay khi có người đầu tiên nghe, trong
    // khi những người còn lại vẫn đang được mời.
    test('cuộc gọi nhóm đã có người nghe (active) → vẫn giữ chuông', () {
      fakeAsync((async) {
        systemUiShows(const [NativeCall(callId, false)]);
        when(
          () => repo.getById(callId),
        ).thenAnswer((_) async => callWithStatus('active'));
        startSession();
        actions.add(const CallkitAction(CallkitActionType.ringing, callId));
        async.flushMicrotasks();

        async.elapse(ringCheckInterval);

        verifyNever(() => callkit.endCall(any()));
      });
    });

    test('không hỏi được máy chủ (mất mạng) → giữ chuông', () {
      fakeAsync((async) {
        systemUiShows(const [NativeCall(callId, false)]);
        when(() => repo.getById(callId)).thenThrow(Exception('mất mạng'));
        startSession();
        actions.add(const CallkitAction(CallkitActionType.ringing, callId));
        async.flushMicrotasks();

        async.elapse(ringCheckInterval);

        verifyNever(() => callkit.endCall(any()));
      });
    });

    test('người dùng đã nghe / từ chối → thôi hỏi máy chủ', () {
      fakeAsync((async) {
        systemUiShows(const [NativeCall(callId, true)]);
        startSession();
        actions.add(const CallkitAction(CallkitActionType.ringing, callId));
        async.flushMicrotasks();

        async.elapse(ringCheckInterval * 3);

        verifyNever(() => repo.getById(any()));
      });
    });
  });

  group('Android — UI native chỉ là màn đổ chuông', () {
    test(
      'không nối phiên từ lúc khởi động (global_chat_listener lo sau đăng nhập)',
      () async {
        when(() => callkit.systemOwnsCallUi).thenReturn(false);

        startSession();
        await Future<void>.delayed(Duration.zero);

        verifyNever(() => callkit.actions);
      },
    );
  });
}
