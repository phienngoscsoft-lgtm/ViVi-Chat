import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/data/call_repository.dart';
import 'package:chat_frontend/data/models/call.dart';
import 'package:chat_frontend/features/call/call_controller.dart';
import 'package:chat_frontend/core/call/call_interaction_constants.dart';
import 'package:chat_frontend/features/call/call_state.dart';
import 'package:chat_frontend/services/call_data_channel.dart';
import 'package:chat_frontend/services/call_foreground_service.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/services/call_lock_screen_service.dart';
import 'package:chat_frontend/services/call_proximity_service.dart';
import 'package:chat_frontend/services/call_push_service.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';

class _MockCallRepository extends Mock implements CallRepository {}

class _MockCallMediaService extends Mock implements CallMediaService {}

/// Foreground service no-op — unit test không đụng plugin wakelock/foreground.
class _NoopForegroundService extends CallForegroundService {
  @override
  Future<void> start({required bool video}) async {}

  @override
  Future<void> stop() async {}
}

/// Ghi lại yêu cầu khoá màn hình theo cảm biến tiệm cận — unit test không đụng
/// platform channel.
class _FakeProximityService extends CallProximityService {
  final List<bool> calls = [];
  bool? get lastValue => calls.isEmpty ? null : calls.last;

  @override
  Future<void> setActive(bool value) async => calls.add(value);
}

/// Ghi lại yêu cầu hiện đè màn khoá — unit test không đụng platform channel.
class _FakeLockScreenService extends CallLockScreenService {
  final List<bool> calls = [];

  @override
  Future<void> setShowOverLockScreen(bool value) async => calls.add(value);
}

/// Chuông no-op — unit test không đụng platform channel audioplayers.
class _FakeRingtone implements CallRingtone {
  bool ringing = false;
  bool outgoing = false;
  bool speakerOn = false;
  bool primed = false;
  int startCount = 0;

  @override
  void start({bool outgoing = false, bool speakerOn = false}) {
    ringing = true;
    this.outgoing = outgoing;
    this.speakerOn = speakerOn;
    startCount++;
  }

  @override
  void stop() => ringing = false;

  @override
  void prime() => primed = true;

  @override
  void dispose() {}
}

/// UI cuộc gọi native giả — chỉ ghi lại lệnh dọn, không đụng platform channel.
/// Dùng để kiểm chứng rằng `call.ring.stop` tắt được màn hình "Nghe / Từ chối"
/// của callkit ngay cả khi app không có chuông in-app nào đang reo.
class _FakeCallkitBridge implements CallkitBridge {
  final List<String> endedCallIds = [];
  final List<String> hiddenCallIds = [];

  @override
  Future<void> showIncoming({
    required String callId,
    required String callerName,
    String? avatarUrl,
    String? roomName,
    required bool isVideo,
    required Duration timeout,
  }) async {}

  @override
  Future<void> endCall(String callId) async => endedCallIds.add(callId);

  @override
  Future<void> hideIncoming(String callId) async => hiddenCallIds.add(callId);

  @override
  Future<void> endAllCalls() async {}

  @override
  Future<List<NativeCall>> activeCalls() async => const [];

  @override
  Future<bool> canUseFullScreenIntent() async => true;

  @override
  Future<void> openFullScreenIntentSettings() async {}

  @override
  bool get systemOwnsCallUi => false;

  @override
  Future<String?> voipPushToken() async => null;

  @override
  Stream<CallkitAction> get actions => const Stream.empty();
}

/// Feature 017 — vòng đời cuộc gọi phía client (US1).
void main() {
  late _MockCallRepository repo;
  late _MockCallMediaService media;
  late _FakeRingtone ringtone;
  late _FakeProximityService proximity;
  late _FakeLockScreenService lockScreen;
  late _FakeCallkitBridge callkit;
  late CallController controller;
  late StreamController<CallDataEvent> dataEvents;
  late StreamController<void> roomChanges;

  const joinInfo = CallJoinInfo(
    call: Call(
      id: 'call_1',
      conversationId: 'c_1',
      initiatorId: 'u_me',
      mediaType: 'audio',
      status: 'ringing',
    ),
    livekitUrl: 'ws://localhost:7880',
    livekitToken: 'token',
  );

  CallInviteEvent invite({
    String callId = 'call_9',
    String mediaType = 'audio',
    bool isRoom = false,
    String? conversationName,
  }) => CallInviteEvent(
    callId: callId,
    conversationId: 'c_9',
    isRoom: isRoom,
    mediaType: mediaType,
    initiatorId: 'u_alice',
    initiatorName: 'Alice',
    conversationName: conversationName,
    at: 0,
  );

  setUpAll(() {
    registerFallbackValue(CallDataType.reaction);
    registerFallbackValue(<String, dynamic>{});
  });

  setUp(() {
    repo = _MockCallRepository();
    media = _MockCallMediaService();
    dataEvents = StreamController<CallDataEvent>.broadcast();
    roomChanges = StreamController<void>.broadcast();
    when(() => media.stateStream).thenAnswer((_) => const Stream.empty());
    when(() => media.callDataStream).thenAnswer((_) => dataEvents.stream);
    when(() => media.roomChangedStream).thenAnswer((_) => roomChanges.stream);
    when(() => media.localIdentity).thenReturn('u_me');
    when(
      () => media.participantIdentities(),
    ).thenReturn(['u_me', 'u_bob', 'u_carol']);
    when(
      () =>
          media.publishCallData(any(), any(), reliable: any(named: 'reliable')),
    ).thenAnswer((_) async {});
    when(() => media.disconnect()).thenAnswer((_) async {});
    when(
      () => media.connect(
        url: any(named: 'url'),
        token: any(named: 'token'),
      ),
    ).thenAnswer((_) async {});
    when(() => media.enableMicrophoneWithRetry()).thenAnswer((_) async => true);
    when(() => media.setMicrophoneEnabled(any())).thenAnswer((_) async {});
    when(() => media.setCameraEnabled(any())).thenAnswer((_) async {});
    when(() => media.setSpeakerphoneOn(any())).thenAnswer((_) async {});
    // Mặc định chưa ai vào phòng — test nào cần fallback "bên kia đã vào" thì
    // tự bật lại cờ này.
    when(() => media.hasRemoteParticipants).thenReturn(false);
    // Feature 023 — roomChanged giờ đồng bộ cả trạng thái chia sẻ màn hình.
    when(() => media.screenShareTiles()).thenReturn(const []);
    when(() => media.isLocalScreenSharing).thenReturn(false);
    ringtone = _FakeRingtone();
    proximity = _FakeProximityService();
    lockScreen = _FakeLockScreenService();
    callkit = _FakeCallkitBridge();
    controller = CallController(
      repo,
      media,
      ringtone: ringtone,
      ensurePermissions: ({required bool video}) async {},
      foregroundService: _NoopForegroundService(),
      proximityService: proximity,
      lockScreenService: lockScreen,
      pushService: CallPushService(callkit: callkit),
    );
  });

  tearDown(() {
    controller.dispose();
    dataEvents.close();
    roomChanges.close();
  });

  group('startCall — gọi đi (FR-001)', () {
    test('tạo call qua REST, kết nối media, phase = outgoingRinging', () async {
      when(
        () => repo.createCall(
          conversationId: any(named: 'conversationId'),
          peerId: any(named: 'peerId'),
          mediaType: any(named: 'mediaType'),
        ),
      ).thenAnswer((_) async => joinInfo);

      final started = await controller.startCall(
        peerId: 'u_bob',
        peerName: 'Bob',
      );

      expect(started, true);
      expect(controller.state.phase, CallPhase.outgoingRinging);
      expect(controller.state.callId, 'call_1');
      expect(controller.state.peerName, 'Bob');
      expect(ringtone.ringing, true, reason: 'người gọi nghe ringback khi chờ');
      expect(
        ringtone.outgoing,
        true,
        reason: 'dùng tone ringback, không phải chuông đến',
      );
      verify(
        () => media.connect(url: 'ws://localhost:7880', token: 'token'),
      ).called(1);
      // Micro CHƯA bật khi đang đổ chuông: bật micro sẽ kích hoạt audio session
      // voice của WebRTC và làm câm ringback (bật khi bên kia nghe máy).
      verifyNever(() => media.enableMicrophoneWithRetry());
    });

    test(
      'bên kia nghe máy (participantCount >= 2) → vào đàm thoại, tắt ringback',
      () async {
        when(
          () => repo.createCall(
            conversationId: any(named: 'conversationId'),
            peerId: any(named: 'peerId'),
            mediaType: any(named: 'mediaType'),
          ),
        ).thenAnswer((_) async => joinInfo);
        await controller.startCall(peerId: 'u_bob');
        expect(ringtone.ringing, true);

        controller.handleStatus(
          const CallStatusEvent(
            callId: 'call_1',
            status: 'active',
            mediaType: 'audio',
            participantCount: 2,
            participantIds: ['u_me', 'u_bob'],
          ),
        );

        expect(controller.state.phase, CallPhase.inCall);
        expect(ringtone.ringing, false, reason: 'nghe máy thì tắt ringback');
        // Micro bị hoãn lúc đổ chuông giờ được bật để vào đàm thoại hai chiều.
        verify(() => media.enableMicrophoneWithRetry()).called(1);
      },
    );

    test('đang trong cuộc gọi khác → không bắt đầu cuộc mới', () async {
      controller.handleInvite(invite());

      final started = await controller.startCall(peerId: 'u_bob');

      expect(started, false);
      verifyNever(
        () => repo.createCall(
          conversationId: any(named: 'conversationId'),
          peerId: any(named: 'peerId'),
          mediaType: any(named: 'mediaType'),
        ),
      );
    });
  });

  // Khách báo người gọi không nghe chuông chờ. Mọi thao tác chạm audio session
  // của WebRTC lúc đang đổ chuông (bật micro, đổi loa) đều làm câm ringback, nên
  // chúng phải hoãn tới lúc bên kia nghe máy.
  group('Giữ ringback trong lúc đổ chuông gọi đi', () {
    Future<void> startOutgoingCall({bool video = false}) async {
      when(
        () => repo.createCall(
          conversationId: any(named: 'conversationId'),
          peerId: any(named: 'peerId'),
          mediaType: any(named: 'mediaType'),
        ),
      ).thenAnswer((_) async => joinInfo);
      await controller.startCall(peerId: 'u_bob', video: video);
      expect(controller.state.phase, CallPhase.outgoingRinging);
    }

    const peerAnswered = CallStatusEvent(
      callId: 'call_1',
      status: 'active',
      mediaType: 'audio',
      participantCount: 2,
      participantIds: ['u_me', 'u_bob'],
    );

    test(
      'quay lại app khi đang đổ chuông → KHÔNG bật micro sớm, ringback vẫn phát',
      () async {
        await startOutgoingCall();

        await controller.onAppResumed();

        verifyNever(() => media.setMicrophoneEnabled(any()));
        expect(ringtone.ringing, isTrue);
      },
    );

    test('quay lại app khi đang đàm thoại → bật lại micro như cũ', () async {
      await startOutgoingCall();
      controller.handleStatus(peerAnswered);

      await controller.onAppResumed();

      verify(() => media.setMicrophoneEnabled(true)).called(1);
    });

    test(
      'tắt tiếng khi đang đổ chuông → chỉ ghi nhận, bên kia nghe máy thì không publish micro',
      () async {
        await startOutgoingCall();

        await controller.setMicrophoneEnabled(false);

        verifyNever(() => media.setMicrophoneEnabled(any()));
        expect(controller.state.micEnabled, isFalse);

        controller.handleStatus(peerAnswered);
        await Future<void>.delayed(Duration.zero);

        verifyNever(() => media.enableMicrophoneWithRetry());
      },
    );

    test(
      'đổi loa khi đang đổ chuông → đổi loa rồi phát lại ringback (iOS LiveKit vừa đặt session soloAmbient)',
      () async {
        await startOutgoingCall();
        final startsBeforeToggle = ringtone.startCount;

        await controller.toggleSpeakerphone();

        verify(() => media.setSpeakerphoneOn(false)).called(1);
        expect(controller.state.speakerOn, isFalse);
        expect(
          ringtone.startCount,
          startsBeforeToggle + 1,
          reason: 'phát lại để chuông đặt lại audio session của nó',
        );
        expect(ringtone.outgoing, isTrue);
      },
    );

    test(
      'gọi thoại → ringback ra loa ngoài mặc định (cầm máy nhìn màn hình vẫn nghe thấy)',
      () async {
        await startOutgoingCall();

        expect(ringtone.outgoing, isTrue);
        expect(
          ringtone.speakerOn,
          isTrue,
          reason:
              'ở loa trong phải áp tai mới nghe — khách báo "không có chuông"',
        );
        expect(controller.state.speakerOn, isTrue);
        expect(proximity.lastValue, isNot(isTrue));
      },
    );

    test('gọi video → ringback ra loa ngoài', () async {
      await startOutgoingCall(video: true);

      expect(ringtone.speakerOn, isTrue);
      expect(controller.state.speakerOn, isTrue);
    });

    test(
      'tắt loa lúc đổ chuông → ringback về loa trong + khoá màn theo cảm biến tiệm cận',
      () async {
        await startOutgoingCall();

        await controller.toggleSpeakerphone();

        expect(ringtone.speakerOn, isFalse);
        expect(
          proximity.lastValue,
          isTrue,
          reason: 'người gọi kề máy vào tai nghe ringback — má chạm nút Hủy',
        );
      },
    );

    test(
      'không đụng nút loa → bên kia nghe máy thì gọi thoại về loa trong như cũ',
      () async {
        await startOutgoingCall();
        clearInteractions(media);

        controller.handleStatus(peerAnswered);
        await Future<void>.delayed(Duration.zero);

        verify(() => media.setSpeakerphoneOn(false)).called(1);
        expect(controller.state.speakerOn, isFalse);
      },
    );

    test(
      'tự chọn loa ngoài lúc đổ chuông rồi bên kia nghe máy → vẫn loa ngoài (không bị đặt lại theo loại cuộc gọi)',
      () async {
        await startOutgoingCall();
        await controller.toggleSpeakerphone(); // tắt
        await controller.toggleSpeakerphone(); // bật lại
        clearInteractions(media);

        controller.handleStatus(peerAnswered);
        await Future<void>.delayed(Duration.zero);

        verify(() => media.setSpeakerphoneOn(true)).called(1);
        verifyNever(() => media.setSpeakerphoneOn(false));
        expect(controller.state.speakerOn, isTrue);
      },
    );

    test('bật loa khi đang đàm thoại → không phát lại ringback', () async {
      await startOutgoingCall();
      controller.handleStatus(peerAnswered);
      final startsBeforeToggle = ringtone.startCount;

      await controller.toggleSpeakerphone();

      expect(ringtone.startCount, startsBeforeToggle);
      expect(ringtone.ringing, isFalse);
    });
  });

  // Đường chính để thoát pha đổ chuông là `call.status` qua Centrifugo, nhưng
  // nó có thể tới trễ hoặc mất hẳn trên mobile (kênh hội thoại chưa subscribe,
  // WebSocket bị OS đóng băng lúc màn hình tắt, outbox nghẽn). Khi đó micro của
  // người gọi không bao giờ được bật → bên kia không nghe thấy gì. Sự có mặt
  // của participant trong phòng LiveKit là đường dự phòng chắc chắn hơn.
  group(
    'Vào đàm thoại theo tín hiệu LiveKit (dự phòng khi mất call.status)',
    () {
      Future<void> startOutgoingCall({String mediaType = 'audio'}) async {
        when(
          () => repo.createCall(
            conversationId: any(named: 'conversationId'),
            peerId: any(named: 'peerId'),
            mediaType: any(named: 'mediaType'),
          ),
        ).thenAnswer((_) async => joinInfo);
        await controller.startCall(
          peerId: 'u_bob',
          video: mediaType == 'video',
        );
      }

      test(
        'người kia vào phòng LiveKit mà KHÔNG có call.status → vào đàm thoại, '
        'tắt ringback, bật micro',
        () async {
          await startOutgoingCall();
          expect(controller.state.phase, CallPhase.outgoingRinging);
          expect(ringtone.ringing, true);

          // given — bên kia đã nối media; when — LiveKit báo phòng thay đổi
          when(() => media.hasRemoteParticipants).thenReturn(true);
          roomChanges.add(null);
          await Future<void>.delayed(Duration.zero);

          // then
          expect(controller.state.phase, CallPhase.inCall);
          expect(controller.state.connectedAt, isNotNull);
          expect(
            ringtone.ringing,
            false,
            reason: 'vào đàm thoại thì tắt ringback',
          );
          verify(() => media.enableMicrophoneWithRetry()).called(1);
        },
      );

      test('phòng thay đổi nhưng chưa ai vào → vẫn đang đổ chuông', () async {
        await startOutgoingCall();

        roomChanges.add(null);
        await Future<void>.delayed(Duration.zero);

        expect(controller.state.phase, CallPhase.outgoingRinging);
        expect(ringtone.ringing, true);
        verifyNever(() => media.enableMicrophoneWithRetry());
      });

      test(
        'đang đổ chuông cuộc gọi ĐẾN → không tự nhận thay người dùng',
        () async {
          controller.handleInvite(invite());
          when(() => media.hasRemoteParticipants).thenReturn(true);

          roomChanges.add(null);
          await Future<void>.delayed(Duration.zero);

          expect(controller.state.phase, CallPhase.incomingRinging);
          verifyNever(() => media.enableMicrophoneWithRetry());
        },
      );

      test(
        'user đã tắt tiếng khi đang chờ → vào đàm thoại vẫn giữ tắt',
        () async {
          await startOutgoingCall();
          await controller.toggleMicrophone();

          when(() => media.hasRemoteParticipants).thenReturn(true);
          roomChanges.add(null);
          await Future<void>.delayed(Duration.zero);

          expect(controller.state.micEnabled, false);
          verifyNever(() => media.enableMicrophoneWithRetry());
        },
      );
    },
  );

  // LiveKit mặc định phát ra loa ngoài; không đặt tường minh thì nút loa trên
  // UI hiển thị ngược với thực tế và lần bấm đầu tiên không đổi được gì.
  group('Đường ra âm thanh khi vào đàm thoại', () {
    Future<void> answerIncomingCall({required String mediaType}) async {
      controller.handleInvite(invite(mediaType: mediaType));
      when(() => repo.accept(any())).thenAnswer(
        (_) async => CallJoinInfo(
          call: Call(
            id: 'call_9',
            conversationId: 'c_9',
            initiatorId: 'u_alice',
            mediaType: mediaType,
            status: 'active',
          ),
          livekitUrl: 'ws://localhost:7880',
          livekitToken: 'token',
        ),
      );
      await controller.acceptIncoming();
      // Đường ra âm thanh được áp không chặn luồng vào đàm thoại — nhường một
      // vòng event loop để lệnh platform kịp chạy.
      await Future<void>.delayed(Duration.zero);
    }

    test('cuộc gọi thoại → áp tai (loa ngoài tắt)', () async {
      await answerIncomingCall(mediaType: 'audio');

      verify(() => media.setSpeakerphoneOn(false)).called(1);
      expect(controller.state.speakerOn, false);
    });

    test('cuộc gọi video → loa ngoài', () async {
      await answerIncomingCall(mediaType: 'video');

      verify(() => media.setSpeakerphoneOn(true)).called(1);
      expect(controller.state.speakerOn, true);
    });

    // Nghe qua loa trong nghĩa là người dùng kề máy vào tai: màn hình phải tắt
    // theo cảm biến tiệm cận, nếu không má chạm trúng nút "Kết thúc" và cúp máy
    // giữa cuộc gọi (đã tái hiện được trên máy thật).
    test(
      'gọi thoại (loa trong) → khoá màn hình theo cảm biến tiệm cận',
      () async {
        await answerIncomingCall(mediaType: 'audio');

        expect(proximity.lastValue, true);
      },
    );

    test(
      'cuộc gọi video → KHÔNG khoá màn hình (người dùng nhìn hình)',
      () async {
        await answerIncomingCall(mediaType: 'video');

        expect(proximity.lastValue, false);
      },
    );

    test('bật loa ngoài giữa cuộc gọi thoại → mở khoá màn hình', () async {
      await answerIncomingCall(mediaType: 'audio');
      expect(proximity.lastValue, true);

      await controller.toggleSpeakerphone();

      expect(proximity.lastValue, false);
    });

    test('cuộc gọi kết thúc → luôn trả màn hình về bình thường', () async {
      await answerIncomingCall(mediaType: 'audio');
      expect(proximity.lastValue, true);

      controller.handleStatus(
        const CallStatusEvent(
          callId: 'call_9',
          status: 'ended',
          mediaType: 'audio',
          participantCount: 0,
          participantIds: [],
        ),
      );

      expect(proximity.lastValue, false);
    });
  });

  // Chuông có thể hiện đồng thời ở UI cuộc gọi native (push) và lớp phủ trong
  // app (Centrifugo). Bấm "Nghe" ở native khi lớp phủ cũng đang reo từng bị
  // guard `isActive` chặn — người dùng phải bấm thêm lần nữa mới vào cuộc gọi.
  group('yieldRingingToSystemUi — nhường chuông cho màn hình hệ thống', () {
    test('lớp phủ đang đổ chuông đúng cuộc này → tắt chuông, về idle', () {
      controller.handleInvite(invite(callId: 'call_9'));
      expect(ringtone.ringing, isTrue);

      controller.yieldRingingToSystemUi('call_9');

      expect(ringtone.ringing, isFalse);
      expect(controller.state.phase, CallPhase.idle);
    });

    test('nhường chuông KHÔNG từ chối cuộc gọi trên máy chủ', () {
      controller.handleInvite(invite(callId: 'call_9'));

      controller.yieldRingingToSystemUi('call_9');

      verifyNever(() => repo.decline(any()));
    });

    test('lớp phủ đang đổ chuông cuộc KHÁC → giữ nguyên', () {
      controller.handleInvite(invite(callId: 'call_9'));

      controller.yieldRingingToSystemUi('call_khac');

      expect(ringtone.ringing, isTrue);
      expect(controller.state.phase, CallPhase.incomingRinging);
    });
  });

  group('setMicrophoneEnabled — micro theo trạng thái đích', () {
    test(
      'đang trong cuộc gọi, tắt tiếng → tắt micro và cập nhật state',
      () async {
        when(() => repo.accept('call_1')).thenAnswer((_) async => joinInfo);
        await controller.acceptFromPush('call_1');
        expect(controller.state.micEnabled, isTrue);

        await controller.setMicrophoneEnabled(false);

        verify(() => media.setMicrophoneEnabled(false)).called(1);
        expect(controller.state.micEnabled, isFalse);
      },
    );

    test(
      'micro đã ở đúng trạng thái → không gọi xuống media lần nữa',
      () async {
        when(() => repo.accept('call_1')).thenAnswer((_) async => joinInfo);
        await controller.acceptFromPush('call_1');

        await controller.setMicrophoneEnabled(true);

        verifyNever(() => media.setMicrophoneEnabled(any()));
      },
    );

    test('không có cuộc gọi nào → bỏ qua', () async {
      await controller.setMicrophoneEnabled(false);

      verifyNever(() => media.setMicrophoneEnabled(any()));
      expect(controller.state.phase, CallPhase.idle);
    });
  });

  group('acceptFromPush — bấm Nghe trên UI cuộc gọi native', () {
    CallJoinInfo acceptedJoinInfo({String callId = 'call_9'}) => CallJoinInfo(
      call: Call(
        id: callId,
        conversationId: 'c_9',
        initiatorId: 'u_alice',
        mediaType: 'audio',
        status: 'active',
      ),
      livekitUrl: 'ws://localhost:7880',
      livekitToken: 'token',
    );

    test('lớp phủ đang đổ chuông đúng cuộc này → vẫn vào cuộc gọi', () async {
      controller.handleInvite(invite());
      when(
        () => repo.accept('call_9'),
      ).thenAnswer((_) async => acceptedJoinInfo());

      final joined = await controller.acceptFromPush('call_9');

      expect(joined, true);
      expect(controller.state.phase, CallPhase.inCall);
      expect(ringtone.ringing, false, reason: 'nghe máy thì tắt chuông');
      expect(
        controller.state.peerName,
        'Alice',
        reason: 'giữ thông tin người gọi từ lời mời, không dựng state trắng',
      );
    });

    test('đang đàm thoại cuộc khác → bỏ qua, không connect lần hai', () async {
      controller.handleInvite(invite());
      when(
        () => repo.accept('call_9'),
      ).thenAnswer((_) async => acceptedJoinInfo());
      await controller.acceptFromPush('call_9');
      clearInteractions(media);

      final joined = await controller.acceptFromPush('call_khac');

      expect(joined, false);
      verifyNever(
        () => media.connect(
          url: any(named: 'url'),
          token: any(named: 'token'),
        ),
      );
    });
  });

  group('handleInvite — đổ chuông (FR-002)', () {
    test(
      'idle nhận invite → phase incomingRinging với thông tin người gọi',
      () {
        controller.handleInvite(invite());

        expect(controller.state.phase, CallPhase.incomingRinging);
        expect(controller.state.callId, 'call_9');
        expect(controller.state.peerName, 'Alice');
      },
    );

    test('đang bận thì bỏ qua invite mới (FR-008 phía client)', () {
      controller.handleInvite(invite());
      controller.handleInvite(invite(callId: 'call_khac'));

      expect(controller.state.callId, 'call_9');
    });
  });

  group('handleRingStop — dừng chuông đa thiết bị (FR-021)', () {
    test('accepted_elsewhere đúng callId → về idle im lặng', () {
      controller.handleInvite(invite());

      controller.handleRingStop(
        const CallRingStopEvent(callId: 'call_9', reason: 'accepted_elsewhere'),
      );

      expect(controller.state.phase, CallPhase.idle);
    });

    test('ring.stop của callId khác → giữ nguyên chuông đang reo', () {
      controller.handleInvite(invite());

      controller.handleRingStop(
        const CallRingStopEvent(callId: 'call_khac', reason: 'cancelled'),
      );

      expect(controller.state.phase, CallPhase.incomingRinging);
    });

    test(
      'app ở nền (không có chuông in-app) → vẫn tắt màn hình cuộc gọi native',
      () async {
        // given — chuông đang do UI native đổ, state controller vẫn là initial
        expect(controller.state.phase, CallPhase.idle);

        // when — người gọi hủy máy
        controller.handleRingStop(
          const CallRingStopEvent(callId: 'call_9', reason: 'cancelled'),
        );
        await Future<void>.delayed(Duration.zero);

        // then — màn hình "Nghe / Từ chối" của callkit phải được gỡ
        expect(callkit.endedCallIds, ['call_9']);
      },
    );

    test('ring.stop cũng dọn UI native khi chuông in-app đang reo', () async {
      controller.handleInvite(invite());

      controller.handleRingStop(
        const CallRingStopEvent(callId: 'call_9', reason: 'cancelled'),
      );
      await Future<void>.delayed(Duration.zero);

      expect(callkit.endedCallIds, ['call_9']);
      expect(controller.state.phase, CallPhase.idle);
    });

    test('timeout → phase ended với lý do "Cuộc gọi nhỡ"', () {
      controller.handleInvite(invite());

      controller.handleRingStop(
        const CallRingStopEvent(callId: 'call_9', reason: 'timeout'),
      );

      expect(controller.state.phase, CallPhase.ended);
      expect(controller.state.endReason, 'Cuộc gọi nhỡ');
    });
  });

  group('acceptIncoming / declineIncoming (FR-003)', () {
    test('accept → gọi REST accept + connect media + phase inCall', () async {
      when(() => repo.accept('call_9')).thenAnswer((_) async => joinInfo);
      controller.handleInvite(invite());

      await controller.acceptIncoming();

      expect(controller.state.phase, CallPhase.inCall);
      verify(() => repo.accept('call_9')).called(1);
      verify(
        () => media.connect(
          url: any(named: 'url'),
          token: any(named: 'token'),
        ),
      ).called(1);
      verify(() => media.enableMicrophoneWithRetry()).called(1);
    });

    // Bug máy thật (Vsmart Live / Android 10): publish micro là một round-trip
    // signaling tới LiveKit, đo được 6,3s lúc chạy được và quá hạn lúc hỏng.
    // Trước đây nó nằm trong connect() nên vừa bấm "Nghe" là màn hình đứng ở
    // "Đang kết nối" ~10s rồi cuộc gọi tự cúp.
    test(
      'publish micro thất bại → cuộc gọi VẪN vào đàm thoại, nút micro về tắt',
      () async {
        when(() => repo.accept('call_9')).thenAnswer((_) async => joinInfo);
        when(
          () => media.enableMicrophoneWithRetry(),
        ).thenAnswer((_) async => false);
        controller.handleInvite(invite());

        await controller.acceptIncoming();
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.state.phase,
          CallPhase.inCall,
          reason: 'mất đường tiếng ra không được làm chết cuộc gọi',
        );
        expect(
          controller.state.micEnabled,
          false,
          reason: 'hiển thị đúng sự thật để người dùng bấm bật lại',
        );
        verifyNever(() => media.disconnect());
      },
    );

    test(
      'decline → gọi REST decline + về idle ngay (không chờ mạng)',
      () async {
        when(() => repo.decline('call_9')).thenAnswer((_) async {});
        controller.handleInvite(invite());

        await controller.declineIncoming();

        expect(controller.state.phase, CallPhase.idle);
        verify(() => repo.decline('call_9')).called(1);
      },
    );

    test(
      'acceptFromPush gọi 2 lần đồng thời (attachSession + actions) → chỉ connect LiveKit MỘT lần',
      () async {
        // Bug "đang gọi vài giây rồi tự kết thúc": nếu 2 lời gọi cùng vượt guard
        // → connect LiveKit 2 lần → lần 2 disconnect lần 1 → server nhận
        // CLIENT_INITIATED leave → kết thúc cuộc gọi 1-1.
        when(() => repo.accept('call_1')).thenAnswer((_) async => joinInfo);

        final results = await Future.wait([
          controller.acceptFromPush('call_1'),
          controller.acceptFromPush('call_1'),
        ]);

        // Đúng một lời gọi thắng, lời còn lại no-op nhờ guard đồng bộ.
        expect(results.where((joined) => joined).length, 1);
        verify(
          () => media.connect(
            url: any(named: 'url'),
            token: any(named: 'token'),
          ),
        ).called(1);
      },
    );
  });

  group('hangUp (FR-004, FR-006)', () {
    test('đang đổ chuông gọi đi → cancel; đã nối → leave', () async {
      when(
        () => repo.createCall(
          conversationId: any(named: 'conversationId'),
          peerId: any(named: 'peerId'),
          mediaType: any(named: 'mediaType'),
        ),
      ).thenAnswer((_) async => joinInfo);
      when(() => repo.cancel('call_1')).thenAnswer((_) async {});
      await controller.startCall(peerId: 'u_bob');

      await controller.hangUp();

      expect(controller.state.phase, CallPhase.idle);
      verify(() => repo.cancel('call_1')).called(1);
      verify(() => media.disconnect()).called(greaterThanOrEqualTo(1));
    });

    // Máy bên kia chỉ tắt màn hình cuộc gọi đến khi server chốt cuộc gọi
    // (call.ring.stop / push call_cancel). Ngắt media có thể mất vài giây khi
    // WebSocket LiveKit bị OS đóng băng lúc app ở nền / khoá màn — nếu cancel
    // xếp sau nó thì người nhận còn nghe chuông suốt quãng đó.
    test('ngắt media treo → vẫn gọi cancel ngay, không chờ media', () async {
      when(
        () => repo.createCall(
          conversationId: any(named: 'conversationId'),
          peerId: any(named: 'peerId'),
          mediaType: any(named: 'mediaType'),
        ),
      ).thenAnswer((_) async => joinInfo);
      when(() => repo.cancel('call_1')).thenAnswer((_) async {});
      await controller.startCall(peerId: 'u_bob');
      final hangingDisconnect = Completer<void>();
      when(
        () => media.disconnect(),
      ).thenAnswer((_) => hangingDisconnect.future);

      final hangUp = controller.hangUp();
      await Future<void>.delayed(Duration.zero);

      verify(() => repo.cancel('call_1')).called(1);
      hangingDisconnect.complete();
      await hangUp;
    });
  });

  // Bật thường trực thì app hiện đè màn khoá khi máy chưa mở khoá, mở trình
  // chọn tệp là bị đá về màn khoá (Oppo).
  group('Hiện màn gọi đè màn khoá — chỉ trong lúc có cuộc gọi', () {
    test('chưa có cuộc gọi → không báo native gì', () {
      expect(lockScreen.calls, isEmpty);
    });

    test('gọi đi → bật; cúp máy → tắt', () async {
      // given
      when(
        () => repo.createCall(
          conversationId: any(named: 'conversationId'),
          peerId: any(named: 'peerId'),
          mediaType: any(named: 'mediaType'),
        ),
      ).thenAnswer((_) async => joinInfo);
      when(() => repo.cancel('call_1')).thenAnswer((_) async {});

      // when
      await controller.startCall(peerId: 'u_bob');
      await controller.hangUp();

      // then
      expect(lockScreen.calls, [
        true,
        false,
      ], reason: 'mỗi cạnh chuyển chỉ báo đúng một lần');
    });
  });

  group('handleStatus — trạng thái từ backend', () {
    test(
      'call.status ended của cuộc hiện tại → kết thúc + ngắt media',
      () async {
        when(
          () => repo.createCall(
            conversationId: any(named: 'conversationId'),
            peerId: any(named: 'peerId'),
            mediaType: any(named: 'mediaType'),
          ),
        ).thenAnswer((_) async => joinInfo);
        await controller.startCall(peerId: 'u_bob');

        controller.handleStatus(
          const CallStatusEvent(
            callId: 'call_1',
            status: 'ended',
            mediaType: 'audio',
            participantCount: 0,
            participantIds: [],
          ),
        );

        expect(controller.state.phase, CallPhase.ended);
      },
    );

    test(
      'participantCount ≥ 2 khi đang chờ → chuyển inCall (bên kia đã nghe)',
      () async {
        when(
          () => repo.createCall(
            conversationId: any(named: 'conversationId'),
            peerId: any(named: 'peerId'),
            mediaType: any(named: 'mediaType'),
          ),
        ).thenAnswer((_) async => joinInfo);
        await controller.startCall(peerId: 'u_bob');

        controller.handleStatus(
          const CallStatusEvent(
            callId: 'call_1',
            status: 'active',
            mediaType: 'audio',
            participantCount: 2,
            participantIds: ['u_me', 'u_bob'],
          ),
        );

        expect(controller.state.phase, CallPhase.inCall);
        expect(controller.state.participantCount, 2);
      },
    );
  });

  group('inviteParticipants — mời thêm người (mô hình Zalo)', () {
    Future<void> enterActiveCall() async {
      when(
        () => repo.createCall(
          conversationId: any(named: 'conversationId'),
          peerId: any(named: 'peerId'),
          mediaType: any(named: 'mediaType'),
        ),
      ).thenAnswer((_) async => joinInfo);
      await controller.startCall(peerId: 'u_bob');
      controller.handleStatus(
        const CallStatusEvent(
          callId: 'call_1',
          status: 'active',
          mediaType: 'audio',
          participantCount: 2,
          participantIds: ['u_me', 'u_bob'],
        ),
      );
    }

    test(
      'đang trong cuộc gọi → gọi REST invite với callId + userIds',
      () async {
        when(() => repo.invite(any(), any())).thenAnswer((_) async {});
        await enterActiveCall();

        await controller.inviteParticipants(['u_carol', 'u_dave']);

        verify(() => repo.invite('call_1', ['u_carol', 'u_dave'])).called(1);
      },
    );

    test('không trong cuộc gọi (idle) → không gọi REST invite', () async {
      when(() => repo.invite(any(), any())).thenAnswer((_) async {});

      await controller.inviteParticipants(['u_carol']);

      verifyNever(() => repo.invite(any(), any()));
    });

    test('danh sách rỗng → không gọi REST invite', () async {
      when(() => repo.invite(any(), any())).thenAnswer((_) async {});
      await enterActiveCall();

      await controller.inviteParticipants(const []);

      verifyNever(() => repo.invite(any(), any()));
    });
  });

  // ===== Feature 021 — Tương tác trong cuộc gọi =====

  CallDataEvent handEvent(String from, {required bool raised}) => CallDataEvent(
    type: CallDataType.hand,
    from: from,
    ts: 0,
    payload: {'raised': raised},
  );

  CallDataEvent reactionEvent(String from, String emoji) => CallDataEvent(
    type: CallDataType.reaction,
    from: from,
    ts: 0,
    payload: {'emoji': emoji},
  );

  // Đưa controller vào trạng thái đang hoạt động (isActive) để nhận sự kiện.
  void activate() => controller.handleInvite(invite());

  // Đẩy một sự kiện qua data channel và chờ stream giao (microtask).
  Future<void> deliver(CallDataEvent event) async {
    dataEvents.add(event);
    await Future<void>.delayed(Duration.zero);
  }

  group('Giơ tay (FR-009/010/011)', () {
    test(
      'toggleRaisedHand → thêm mình vào danh sách + phát reliable',
      () async {
        // given
        activate();

        // when
        await controller.toggleRaisedHand();

        // then
        expect(controller.state.isHandRaisedBy('u_me'), isTrue);
        verify(
          () => media.publishCallData(CallDataType.hand, {
            'raised': true,
          }, reliable: true),
        ).called(1);
      },
    );

    test('toggle lần hai → hạ tay, xoá khỏi danh sách', () async {
      activate();
      await controller.toggleRaisedHand();

      await controller.toggleRaisedHand();

      expect(controller.state.isHandRaisedBy('u_me'), isFalse);
    });

    test(
      'nhận hand từ nhiều người → danh sách theo thứ tự thời gian',
      () async {
        // given
        activate();

        // when — bob giơ trước, carol giơ sau
        await deliver(handEvent('u_bob', raised: true));
        await deliver(handEvent('u_carol', raised: true));

        // then
        final hands = controller.state.raisedHands;
        expect(hands.map((h) => h.identity), ['u_bob', 'u_carol']);
      },
    );

    test('nhận hand raised:false → gỡ người đó khỏi danh sách', () async {
      activate();
      await deliver(handEvent('u_bob', raised: true));

      await deliver(handEvent('u_bob', raised: false));

      expect(controller.state.isHandRaisedBy('u_bob'), isFalse);
    });

    test(
      'người rời phòng (roomChanged) → dọn khỏi danh sách giơ tay',
      () async {
        // given — bob đang giơ tay
        activate();
        await deliver(handEvent('u_bob', raised: true));
        // when — bob rời: participantIdentities không còn u_bob
        when(
          () => media.participantIdentities(),
        ).thenReturn(['u_me', 'u_carol']);
        roomChanges.add(null);
        await Future<void>.delayed(Duration.zero);

        // then
        expect(controller.state.isHandRaisedBy('u_bob'), isFalse);
      },
    );

    test('bỏ qua sự kiện từ người không còn trong phòng (FR-005)', () async {
      activate();
      // u_ghost không nằm trong participantIdentities đã stub.
      await deliver(handEvent('u_ghost', raised: true));

      expect(controller.state.raisedHands, isEmpty);
    });
  });

  group('Reactions (FR-006/007/008, SC-007)', () {
    test('nhận reaction → thêm emoji bay gắn đúng người gửi', () async {
      activate();

      await deliver(reactionEvent('u_bob', '👍'));

      final reactions = controller.state.flyingReactions;
      expect(reactions, hasLength(1));
      expect(reactions.first.targetIdentity, 'u_bob');
      expect(reactions.first.emoji, '👍');
    });

    test('sendReaction → hiện ngay trên ô mình + phát lossy', () async {
      activate();

      await controller.sendReaction('🎉');

      expect(
        controller.state.flyingReactions.any((r) => r.targetIdentity == 'u_me'),
        isTrue,
      );
      verify(
        () => media.publishCallData(CallDataType.reaction, {
          'emoji': '🎉',
        }, reliable: false),
      ).called(1);
    });

    test('spam vượt trần mỗi ô → giới hạn kMaxReactionsPerTile', () async {
      activate();

      for (var i = 0; i < kMaxReactionsPerTile + 3; i++) {
        await deliver(reactionEvent('u_bob', '👍'));
      }

      expect(
        controller.state.flyingReactions
            .where((r) => r.targetIdentity == 'u_bob')
            .length,
        kMaxReactionsPerTile,
      );
    });

    test('reaction tự biến mất sau kReactionTtl (FR-007)', () {
      // Dùng sendReaction để _addFlyingReaction (và Timer gỡ) chạy TRONG zone
      // fakeAsync — sự kiện qua stream lại chạy ở zone của setUp nên Timer thật.
      fakeAsync((async) {
        activate();
        controller.sendReaction('👍');
        async.flushMicrotasks();
        expect(controller.state.flyingReactions, hasLength(1));

        async.elapse(kReactionTtl + const Duration(milliseconds: 100));

        expect(controller.state.flyingReactions, isEmpty);
      });
    });
  });

  group('Chế độ xem & phân trang (FR-014/017)', () {
    test('mặc định là chế độ lưới', () {
      expect(controller.state.viewMode, CallViewMode.grid);
    });

    test('toggleViewMode → lưới ⇄ người nói', () {
      controller.toggleViewMode();
      expect(controller.state.viewMode, CallViewMode.speaker);

      controller.toggleViewMode();
      expect(controller.state.viewMode, CallViewMode.grid);
    });

    test('setCallPage → đổi trang hiện tại', () {
      controller.setCallPage(1);
      expect(controller.state.currentPage, 1);
    });
  });

  group('Tên gợi nhớ trên màn hình gọi đến', () {
    test(
      'Đã đặt tên gợi nhớ cho người gọi → hiện tên đó, không phải tên toàn cục',
      () {
        // Không dùng controller của setUp: chỗ cần kiểm nằm ở hàm tra tên được
        // tiêm từ provider.
        final withNames = CallController(
          repo,
          media,
          ringtone: ringtone,
          ensurePermissions: ({required bool video}) async {},
          foregroundService: _NoopForegroundService(),
          proximityService: proximity,
          preferredNameOf: (userId) => userId == 'u_alice' ? 'Bố' : null,
        );
        addTearDown(withNames.dispose);

        withNames.handleInvite(invite());

        expect(withNames.state.peerName, 'Bố');
      },
    );

    test('Chưa đặt tên gợi nhớ → giữ tên người gọi do máy chủ gửi', () {
      controller.handleInvite(invite());

      expect(controller.state.peerName, 'Alice');
    });
  });

  group('Tên nhóm của cuộc gọi', () {
    /// Controller có tra được tên nhóm — hàm tra do provider tiêm vào.
    CallController controllerKnowingRoom() {
      final withRoomName = CallController(
        repo,
        media,
        ringtone: ringtone,
        ensurePermissions: ({required bool video}) async {},
        foregroundService: _NoopForegroundService(),
        proximityService: proximity,
        roomNameOf: (conversationId) =>
            conversationId == 'c_9' ? 'Nhóm Gia đình' : null,
      );
      addTearDown(withRoomName.dispose);
      return withRoomName;
    }

    test('Cuộc gọi nhóm đến → giữ tên nhóm bên cạnh tên người gọi', () {
      final withRoomName = controllerKnowingRoom();

      withRoomName.handleInvite(invite(isRoom: true));

      expect(withRoomName.state.peerName, 'Alice');
      expect(withRoomName.state.roomName, 'Nhóm Gia đình');
      expect(withRoomName.state.roomLabel, 'Nhóm Gia đình');
    });

    test('Cuộc gọi riêng đến → không có tên nhóm', () {
      final withRoomName = controllerKnowingRoom();

      withRoomName.handleInvite(invite());

      expect(withRoomName.state.roomName, isNull);
      expect(withRoomName.state.roomLabel, isNull);
    });

    test(
      'Không tra được nhóm trong danh sách (khách được mời) → dùng tên server gửi kèm',
      () {
        // Khách được mời vào cuộc gọi KHÔNG phải thành viên nhóm nên hội thoại
        // đó không có trong danh sách của họ — nếu chỉ tra local thì màn hình
        // gọi đến trống tên nhóm.
        controller.handleInvite(
          invite(isRoom: true, conversationName: 'Team Dev'),
        );

        expect(controller.state.roomName, 'Team Dev');
        expect(controller.state.roomLabel, 'Team Dev');
      },
    );

    test('Tên tra được từ danh sách được ưu tiên hơn tên server gửi', () {
      // Danh sách hội thoại đã áp tên gợi nhớ của chính người nhận.
      final withRoomName = controllerKnowingRoom();

      withRoomName.handleInvite(
        invite(isRoom: true, conversationName: 'Tên trên server'),
      );

      expect(withRoomName.state.roomName, 'Nhóm Gia đình');
    });

    test('Gọi đi theo hội thoại → là cuộc gọi nhóm, có tên nhóm', () async {
      when(
        () => repo.createCall(
          conversationId: any(named: 'conversationId'),
          peerId: any(named: 'peerId'),
          mediaType: any(named: 'mediaType'),
        ),
      ).thenAnswer((_) async => joinInfo);
      final withRoomName = controllerKnowingRoom();

      await withRoomName.startCall(
        conversationId: 'c_9',
        peerName: 'Nhóm Gia đình',
      );

      expect(withRoomName.state.isRoom, isTrue);
      expect(withRoomName.state.roomName, 'Nhóm Gia đình');
      // Tiêu đề đã chính là tên nhóm → không hiện thêm nhãn lặp lại.
      expect(withRoomName.state.roomLabel, isNull);
    });

    test('Gọi đi cho một người → không phải cuộc gọi nhóm', () async {
      when(
        () => repo.createCall(
          conversationId: any(named: 'conversationId'),
          peerId: any(named: 'peerId'),
          mediaType: any(named: 'mediaType'),
        ),
      ).thenAnswer((_) async => joinInfo);
      final withRoomName = controllerKnowingRoom();

      await withRoomName.startCall(peerId: 'u_bob', peerName: 'Bob');

      expect(withRoomName.state.isRoom, isFalse);
      expect(withRoomName.state.roomName, isNull);
    });

    test('Tham gia cuộc gọi nhóm đang diễn ra → tra được tên nhóm', () async {
      when(() => repo.accept(any())).thenAnswer((_) async => joinInfo);
      final withRoomName = controllerKnowingRoom();

      await withRoomName.joinOngoing(
        callId: 'call_1',
        conversationId: 'c_9',
        mediaType: 'audio',
        peerName: 'Cuộc gọi nhóm',
      );

      expect(withRoomName.state.roomLabel, 'Nhóm Gia đình');
    });
  });
}
