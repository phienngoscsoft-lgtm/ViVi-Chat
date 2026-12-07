import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/services/call_push_api.dart';
import 'package:chat_frontend/services/call_push_service.dart';

class _MockCallPushApi extends Mock implements CallPushApi {}

class _MockCallkitBridge extends Mock implements CallkitBridge {}

void main() {
  late _MockCallPushApi api;
  late _MockCallkitBridge callkit;
  late StreamController<CallkitAction> actions;
  late CallPushService service;

  final now = DateTime.fromMillisecondsSinceEpoch(1784275800000);

  Map<String, dynamic> invitePush({
    String callId = 'call_1',
    String mediaType = 'audio',
    DateTime? at,
  }) => {
    'type': 'call_invite',
    'callId': callId,
    'conversationId': 'c_1',
    'isRoom': 'false',
    'mediaType': mediaType,
    'callerName': 'An Nguyễn',
    'callerAvatarUrl': 'https://cdn.example/av.webp',
    'at': '${(at ?? now).millisecondsSinceEpoch}',
  };

  setUpAll(() {
    registerFallbackValue(Duration.zero);
  });

  setUp(() {
    api = _MockCallPushApi();
    callkit = _MockCallkitBridge();
    actions = StreamController<CallkitAction>.broadcast();

    when(() => callkit.actions).thenAnswer((_) => actions.stream);
    // Mặc định là Android: UI native chỉ là màn đổ chuông. Nhóm test CallKit
    // bên dưới tự bật cờ này.
    when(() => callkit.systemOwnsCallUi).thenReturn(false);
    when(() => callkit.voipPushToken()).thenAnswer((_) async => null);
    when(() => callkit.endCall(any())).thenAnswer((_) async {});
    when(() => callkit.hideIncoming(any())).thenAnswer((_) async {});
    when(() => callkit.endAllCalls()).thenAnswer((_) async {});
    when(() => callkit.activeCalls()).thenAnswer((_) async => const []);
    when(
      () => callkit.showIncoming(
        callId: any(named: 'callId'),
        callerName: any(named: 'callerName'),
        avatarUrl: any(named: 'avatarUrl'),
        roomName: any(named: 'roomName'),
        isVideo: any(named: 'isVideo'),
        timeout: any(named: 'timeout'),
      ),
    ).thenAnswer((_) async {});
    when(() => api.decline(any())).thenAnswer((_) async {});

    service = CallPushService(api: api, callkit: callkit, now: () => now);
  });

  tearDown(() {
    service.dispose();
    actions.close();
  });

  void verifyNeverShown() {
    verifyNever(
      () => callkit.showIncoming(
        callId: any(named: 'callId'),
        callerName: any(named: 'callerName'),
        avatarUrl: any(named: 'avatarUrl'),
        roomName: any(named: 'roomName'),
        isVideo: any(named: 'isVideo'),
        timeout: any(named: 'timeout'),
      ),
    );
  }

  group('call_invite — guard chống chuông ma (FR-003)', () {
    test(
      'push quá 60 giây (thiết bị offline lúc gọi) → KHÔNG đổ chuông',
      () async {
        // SC-005: push "để dành" khi máy mất mạng không được tạo chuông muộn
        final stale = invitePush(at: now.subtract(const Duration(seconds: 61)));

        await service.handleBackgroundPush(stale);

        verifyNeverShown();
        verifyNever(() => api.getCallStatus(any()));
      },
    );

    test(
      'server báo call đã ended (bị hủy trong cửa sổ 60s) → đổ chuông rồi tắt ngay',
      () async {
        // Chuông hiện TRƯỚC (không chặn sau vòng mạng, tránh bị OS huỷ isolate
        // trước khi kịp show), rồi verify-then-cancel: ended → tắt chuông ma.
        when(
          () => api.getCallStatus('call_1'),
        ).thenAnswer((_) async => 'ended');

        await service.handleBackgroundPush(invitePush());

        verify(
          () => callkit.showIncoming(
            callId: 'call_1',
            callerName: any(named: 'callerName'),
            avatarUrl: any(named: 'avatarUrl'),
            isVideo: any(named: 'isVideo'),
            timeout: any(named: 'timeout'),
          ),
        ).called(1);
        verify(() => callkit.endCall('call_1')).called(1);
      },
    );

    test(
      'call còn ringing → đổ chuông đúng callId, tên người gọi, loại thoại',
      () async {
        when(
          () => api.getCallStatus('call_1'),
        ).thenAnswer((_) async => 'ringing');

        await service.handleBackgroundPush(invitePush());

        verify(
          () => callkit.showIncoming(
            callId: 'call_1',
            callerName: 'An Nguyễn',
            avatarUrl: 'https://cdn.example/av.webp',
            isVideo: false,
            timeout: CallPushService.ringTimeout,
          ),
        ).called(1);
      },
    );

    test('cuộc gọi video → hiển thị đúng loại video (FR-002)', () async {
      when(
        () => api.getCallStatus('call_1'),
      ).thenAnswer((_) async => 'ringing');

      await service.handleBackgroundPush(invitePush(mediaType: 'video'));

      verify(
        () => callkit.showIncoming(
          callId: 'call_1',
          callerName: any(named: 'callerName'),
          avatarUrl: any(named: 'avatarUrl'),
          isVideo: true,
          timeout: any(named: 'timeout'),
        ),
      ).called(1);
    });

    test(
      'API xác minh lỗi/mất mạng → VẪN đổ chuông (ưu tiên không nhỡ cuộc gọi thật)',
      () async {
        // R3: guard thời gian đã chặn push quá cũ; API lỗi không được chặn call thật
        when(() => api.getCallStatus('call_1')).thenAnswer((_) async => null);

        await service.handleBackgroundPush(invitePush());

        verify(
          () => callkit.showIncoming(
            callId: 'call_1',
            callerName: any(named: 'callerName'),
            avatarUrl: any(named: 'avatarUrl'),
            isVideo: any(named: 'isVideo'),
            timeout: any(named: 'timeout'),
          ),
        ).called(1);
      },
    );

    test('thiếu callId → bỏ qua im lặng', () async {
      await service.handleBackgroundPush({'type': 'call_invite'});

      verifyNeverShown();
    });

    test(
      'đang ĐỔ CHUÔNG cuộc khác (chuông còn hạn) → cuộc thứ hai KHÔNG đổ chuông (edge case spec)',
      () async {
        // 2 cuộc gọi đến gần đồng thời: cuộc 1 đang đổ chuông (chưa nghe, mới
        // hiện 5 giây trước) → giữ cuộc 1, không hiện cuộc 2.
        when(() => callkit.activeCalls()).thenAnswer(
          (_) async => [
            NativeCall(
              'call_1',
              false,
              shownAt: now.subtract(const Duration(seconds: 5)),
            ),
          ],
        );

        await service.handleBackgroundPush(invitePush(callId: 'call_2'));

        verifyNeverShown();
      },
    );

    test(
      'entry chuông MA (quá hạn / không rõ tuổi) → dọn rồi VẪN đổ chuông cuộc mới',
      () async {
        // Tiến trình bị giết giữa chừng đổ chuông → timeout của plugin không
        // chạy, entry "đang đổ chuông" kẹt vĩnh viễn trong ACTIVE_CALLS. Nếu
        // tính là bận sẽ chặn nhầm MỌI cuộc gọi sau ("phải tắt hẳn app").
        when(() => callkit.activeCalls()).thenAnswer(
          (_) async => [
            // quá hạn ringTimeout
            NativeCall(
              'call_old',
              false,
              shownAt: now.subtract(const Duration(seconds: 61)),
            ),
            // entry bản cũ — không có nhãn thời gian
            const NativeCall('call_legacy', false),
          ],
        );
        when(
          () => api.getCallStatus('call_2'),
        ).thenAnswer((_) async => 'ringing');

        await service.handleBackgroundPush(invitePush(callId: 'call_2'));

        verify(() => callkit.endCall('call_old')).called(1);
        verify(() => callkit.endCall('call_legacy')).called(1);
        verify(
          () => callkit.showIncoming(
            callId: 'call_2',
            callerName: any(named: 'callerName'),
            avatarUrl: any(named: 'avatarUrl'),
            isVideo: any(named: 'isVideo'),
            timeout: any(named: 'timeout'),
          ),
        ).called(1);
      },
    );

    test(
      'còn entry ĐÃ NGHE của cuộc trước (ma) → dọn đúng entry rồi VẪN đổ chuông cuộc mới',
      () async {
        // FR-006: cuộc trước đã cúp nhưng entry callkit (isAccepted=true) sót
        // lại. Nếu chặn như cũ → bỏ lỡ cuộc mới ("phải tắt hẳn app mới nhận").
        // Backend không mời máy đang bận → entry này chắc chắn là ma → dọn.
        when(
          () => callkit.activeCalls(),
        ).thenAnswer((_) async => const [NativeCall('call_1', true)]);
        when(
          () => api.getCallStatus('call_2'),
        ).thenAnswer((_) async => 'ringing');

        await service.handleBackgroundPush(invitePush(callId: 'call_2'));

        // dọn đúng entry ma (call_1), KHÔNG dùng endAllCalls (tránh đụng cuộc khác)
        verify(() => callkit.endCall('call_1')).called(1);
        verify(
          () => callkit.showIncoming(
            callId: 'call_2',
            callerName: any(named: 'callerName'),
            avatarUrl: any(named: 'avatarUrl'),
            isVideo: any(named: 'isVideo'),
            timeout: any(named: 'timeout'),
          ),
        ).called(1);
      },
    );

    test(
      'push retry cho chính cuộc ĐANG đàm thoại → KHÔNG hiện lại, KHÔNG end (chống ngắt cuộc gọi)',
      () async {
        // Regression: app nền/khoá màn khi đang đàm thoại, FCM gửi lại
        // call_invite cùng callId. Không được đụng vào cuộc đang gọi.
        when(
          () => callkit.activeCalls(),
        ).thenAnswer((_) async => const [NativeCall('call_1', true)]);

        await service.handleBackgroundPush(invitePush(callId: 'call_1'));

        verifyNeverShown();
        verifyNever(() => callkit.endCall(any()));
        verifyNever(() => api.getCallStatus(any()));
      },
    );
  });

  group('Guard treo trước khi đổ chuông — không được nhỡ cuộc gọi', () {
    // Gốc lỗi "cuộc gọi thứ hai không đổ chuông khi app chạy nền": platform
    // channel có thể treo khi main isolate còn sống cùng tiến trình. Mọi await
    // đứng TRƯỚC showIncoming phải có trần chờ; quá trần → bỏ guard, vẫn chuông.

    test('activeCalls TREO quá trần chờ → VẪN đổ chuông cuộc mới', () async {
      when(
        () => callkit.activeCalls(),
      ).thenAnswer((_) => Completer<List<NativeCall>>().future); // treo mãi
      when(
        () => api.getCallStatus('call_1'),
      ).thenAnswer((_) async => 'ringing');
      final hangingService = CallPushService(
        api: api,
        callkit: callkit,
        now: () => now,
        platformCallTimeout: const Duration(milliseconds: 20),
      );

      await hangingService.handleBackgroundPush(invitePush());

      verify(
        () => callkit.showIncoming(
          callId: 'call_1',
          callerName: any(named: 'callerName'),
          avatarUrl: any(named: 'avatarUrl'),
          isVideo: any(named: 'isVideo'),
          timeout: any(named: 'timeout'),
        ),
      ).called(1);
      hangingService.dispose();
    });

    test('dọn entry ma TREO quá trần chờ → VẪN đổ chuông cuộc mới', () async {
      when(
        () => callkit.activeCalls(),
      ).thenAnswer((_) async => const [NativeCall('call_1', true)]);
      when(
        () => callkit.endCall('call_1'),
      ).thenAnswer((_) => Completer<void>().future); // treo mãi
      when(
        () => api.getCallStatus('call_2'),
      ).thenAnswer((_) async => 'ringing');
      final hangingService = CallPushService(
        api: api,
        callkit: callkit,
        now: () => now,
        platformCallTimeout: const Duration(milliseconds: 20),
      );

      await hangingService.handleBackgroundPush(invitePush(callId: 'call_2'));

      verify(
        () => callkit.showIncoming(
          callId: 'call_2',
          callerName: any(named: 'callerName'),
          avatarUrl: any(named: 'avatarUrl'),
          isVideo: any(named: 'isVideo'),
          timeout: any(named: 'timeout'),
        ),
      ).called(1);
      hangingService.dispose();
    });
  });

  group('call_cancel — dừng chuông từ xa (FR-006)', () {
    test('đóng UI native đúng callId', () async {
      await service.handleBackgroundPush({
        'type': 'call_cancel',
        'callId': 'call_1',
        'reason': 'cancelled',
      });

      verify(() => callkit.endCall('call_1')).called(1);
    });

    test(
      'cancel tới trước invite (out-of-order) → invite có hiện nhưng bị tắt ngay',
      () async {
        // Mạng kém có thể đảo thứ tự 2 push. Invite đổ chuông trước, rồi guard
        // status (ended) tắt ngay — người dùng không thấy chuông kẹt.
        await service.handleBackgroundPush({
          'type': 'call_cancel',
          'callId': 'call_1',
          'reason': 'cancelled',
        });
        when(
          () => api.getCallStatus('call_1'),
        ).thenAnswer((_) async => 'ended');

        await service.handleBackgroundPush(invitePush());

        verify(() => callkit.endCall('call_1')).called(greaterThanOrEqualTo(1));
      },
    );

    // Trên máy thật, kết thúc Future của handler ngay sau `showIncoming` (để
    // push cancel không phải xếp hàng) làm máy khoá màn KHÔNG đổ chuông: FCM
    // background service chết trước khi native dựng xong UI + ringtone. Vòng
    // xác minh vì vậy phải nằm TRONG Future của handler.
    test(
      'xác minh trạng thái còn treo → handler invite CHƯA hoàn tất (giữ service nền sống)',
      () async {
        final hangingVerification = Completer<String?>();
        when(
          () => api.getCallStatus('call_1'),
        ).thenAnswer((_) => hangingVerification.future);

        var handlerDone = false;
        unawaited(
          service
              .handleBackgroundPush(invitePush())
              .then((_) => handlerDone = true),
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          handlerDone,
          false,
          reason: 'Future handler phải sống tới khi xác minh xong',
        );
        hangingVerification.complete('ringing');
        await Future<void>.delayed(Duration.zero);
        expect(handlerDone, true);
      },
    );

    // Chuông tắt nhưng màn hình "Nghe / Từ chối" nằm lại là lỗi đo được trên
    // máy thật: endCall dừng chuông, còn thứ đóng màn hình toàn màn hình là
    // đường dọn mà chỉ hideIncoming gọi chắc chắn.
    test('tắt chuông xong → đóng luôn màn hình cuộc gọi đến', () async {
      await service.endNativeIncoming('call_1');

      verify(() => callkit.endCall('call_1')).called(1);
      verify(() => callkit.hideIncoming('call_1')).called(1);
    });

    test(
      'endCall ném lỗi platform → nuốt lỗi, không crash isolate nền',
      () async {
        when(
          () => callkit.endCall(any()),
        ).thenThrow(Exception('no active call'));

        await service.endNativeIncoming('call_1');
        // không ném là pass
      },
    );
  });

  group('Hành động trên UI native (contract mục 3)', () {
    test('Từ chối → gọi POST decline qua CallPushApi (FR-005)', () async {
      when(
        () => api.getCallStatus('call_1'),
      ).thenAnswer((_) async => 'ringing');
      await service.handleBackgroundPush(invitePush());

      actions.add(const CallkitAction(CallkitActionType.decline, 'call_1'));
      await Future<void>.delayed(Duration.zero);

      verify(() => api.decline('call_1')).called(1);
    });

    // `FlutterCallkitIncoming.endCall` phát broadcast DECLINE cho entry chưa kịp
    // đánh dấu accepted, mà app gọi endCall chỉ để DỌN UI native (dedupe với lớp
    // phủ trong app, và ngay sau khi nghe máy). Nếu đẩy tiếp thành REST decline
    // thì backend chốt ENDED(declined) đúng lúc vừa bấm nghe → cuộc gọi chết.
    test(
      'decline của cuộc gọi đang xử lý trong app → KHÔNG gọi REST decline',
      () async {
        await service.attachSession(
          onAccept: (_) async {},
          isHandledInApp: (callId) => callId == 'call_1',
        );

        actions.add(const CallkitAction(CallkitActionType.decline, 'call_1'));
        await Future<void>.delayed(Duration.zero);

        verifyNever(() => api.decline(any()));
      },
    );

    test(
      'decline của cuộc gọi KHÔNG do app xử lý → vẫn gọi REST decline',
      () async {
        await service.attachSession(
          onAccept: (_) async {},
          isHandledInApp: (callId) => callId == 'call_khac',
        );

        actions.add(const CallkitAction(CallkitActionType.decline, 'call_1'));
        await Future<void>.delayed(Duration.zero);

        verify(() => api.decline('call_1')).called(1);
      },
    );

    test(
      'Nghe khi app đang chạy → gọi onAccept rồi dọn trạng thái callkit',
      () async {
        final acceptedIds = <String>[];
        await service.attachSession(
          onAccept: (callId) async => acceptedIds.add(callId),
        );

        actions.add(const CallkitAction(CallkitActionType.accept, 'call_1'));
        await Future<void>.delayed(Duration.zero);

        expect(acceptedIds, ['call_1']);
        // Chỉ ẩn UI đổ chuông. endCall ở đây sẽ phát broadcast "từ chối" vì
        // plugin gửi sự kiện ACCEPT cho Flutter TRƯỚC khi đánh dấu entry là
        // accepted → giết chính cuộc gọi vừa nhận.
        verify(() => callkit.hideIncoming('call_1')).called(1);
        verifyNever(() => callkit.endCall(any()));
      },
    );

    test(
      'App mở lạnh từ nút Nghe → cuộc gọi đã accept được xử lý từ activeCalls',
      () async {
        // FR-004: hành động accept xảy ra trước khi main isolate tồn tại
        when(
          () => callkit.activeCalls(),
        ).thenAnswer((_) async => const [NativeCall('call_7', true)]);
        final acceptedIds = <String>[];

        await service.attachSession(
          onAccept: (callId) async => acceptedIds.add(callId),
        );

        expect(acceptedIds, ['call_7']);
      },
    );

    test(
      'Timeout local → KHÔNG gọi API (server tự chốt missed qua job 017)',
      () async {
        when(
          () => api.getCallStatus('call_1'),
        ).thenAnswer((_) async => 'ringing');
        await service.handleBackgroundPush(invitePush());

        actions.add(const CallkitAction(CallkitActionType.timeout, 'call_1'));
        await Future<void>.delayed(Duration.zero);

        verifyNever(() => api.decline(any()));
      },
    );
  });

  group('Dedupe foreground (FR-007)', () {
    test(
      'isCallPushType nhận diện đúng call_invite/call_cancel để foreground bỏ qua',
      () {
        // onMessage (foreground) dùng check này để không đụng push call —
        // Centrifugo overlay 017 là nguồn chuông duy nhất khi app mở
        expect(CallPushService.isCallPushType('call_invite'), isTrue);
        expect(CallPushService.isCallPushType('call_cancel'), isTrue);
        expect(CallPushService.isCallPushType('message'), isFalse);
        expect(CallPushService.isCallPushType(null), isFalse);
      },
    );

    test(
      'sự kiện Centrifugo tới khi callkit đang hiển thị → endNativeIncoming đúng callId',
      () async {
        // global_chat_listener gọi endNativeIncoming khi RingStop tới qua
        // Centrifugo (cửa sổ giao thoa background→foreground, R5)
        await service.endNativeIncoming('call_1');

        verify(() => callkit.endCall('call_1')).called(1);
      },
    );

    test(
      'lớp phủ tiếp quản cuộc gọi ĐANG đổ chuông → chỉ ẩn UI, không endCall',
      () async {
        // Cuộc gọi còn sống: endCall sẽ phát broadcast "từ chối" cho entry chưa
        // accepted và backend chốt ENDED(declined) trước khi kịp bấm nghe. Guard
        // theo trạng thái không đủ — isolate nền của FCM cũng nghe sự kiện đó
        // nhưng không có trạng thái cuộc gọi để lọc.
        await service.hideNativeIncoming('call_1');

        verify(() => callkit.hideIncoming('call_1')).called(1);
        verifyNever(() => callkit.endCall(any()));
      },
    );

    test('hideIncoming ném lỗi platform → nuốt lỗi, không crash', () async {
      when(() => callkit.hideIncoming(any())).thenThrow(Exception('boom'));

      await service.hideNativeIncoming('call_1');
      // không ném là pass
    });
  });

  group('Hệ thống giữ UI cuộc gọi (CallKit trên iOS)', () {
    const graceForTest = Duration(milliseconds: 40);

    late _RecordingSystemCallUi systemUi;

    setUp(() {
      when(() => callkit.systemOwnsCallUi).thenReturn(true);
      service.dispose();
      service = CallPushService(
        api: api,
        callkit: callkit,
        now: () => now,
        systemUiGrace: graceForTest,
      );
      systemUi = _RecordingSystemCallUi();
      service.attachSystemCallUi(systemUi);
    });

    void activeCallsAre(List<NativeCall> calls) {
      when(() => callkit.activeCalls()).thenAnswer((_) async => calls);
    }

    group('Lệnh tắt chuông', () {
      test('cuộc gọi đang đổ chuông → kết thúc trên UI hệ thống', () async {
        activeCallsAre(const [NativeCall('call_1', false)]);

        await service.endNativeIncoming('call_1');

        verify(() => callkit.endCall('call_1')).called(1);
      });

      // Backend báo "đã nghe" cho MỌI máy của người dùng, kể cả máy vừa bấm
      // nghe. Trên iOS kết thúc entry CallKit là cắt tiếng cuộc gọi đó.
      test('cuộc gọi ĐÃ NGHE ở máy này → không đụng tới', () async {
        activeCallsAre(const [NativeCall('call_1', true)]);

        await service.endNativeIncoming('call_1');

        verifyNever(() => callkit.endCall(any()));
      });
    });

    group('shouldAppRingFor — lớp phủ trong app có đổ chuông không', () {
      test('hệ thống đang đổ chuông cuộc này → lớp phủ im lặng', () async {
        activeCallsAre(const [NativeCall('call_1', false)]);

        expect(await service.shouldAppRingFor('call_1'), isFalse);
      });

      test('máy chủ không đẩy push VoIP → lớp phủ đổ chuông ngay', () async {
        service.systemCallUiExpected = false;

        expect(await service.shouldAppRingFor('call_1'), isTrue);
      });

      test('push VoIP tới trong quãng chờ → lớp phủ im lặng', () async {
        service.systemCallUiExpected = true;

        final decision = service.shouldAppRingFor('call_1');
        actions.add(const CallkitAction(CallkitActionType.ringing, 'call_1'));

        expect(await decision, isFalse);
        expect(systemUi.ringing, ['call_1']);
      });

      test('hệ thống báo đổ chuông hai lần liên tiếp → không lỗi', () async {
        service.systemCallUiExpected = true;

        final decision = service.shouldAppRingFor('call_1');
        actions
          ..add(const CallkitAction(CallkitActionType.ringing, 'call_1'))
          ..add(const CallkitAction(CallkitActionType.ringing, 'call_1'));

        expect(await decision, isFalse);
        // Lần báo thứ hai được xử lý ở nhịp sự kiện kế tiếp.
        await Future<void>.delayed(Duration.zero);
        expect(systemUi.ringing, ['call_1', 'call_1']);
      });

      test(
        'hết quãng chờ mà hệ thống chưa đổ chuông → lớp phủ đổ chuông',
        () async {
          service.systemCallUiExpected = true;

          expect(await service.shouldAppRingFor('call_1'), isTrue);
        },
      );

      test('người gọi hủy trong quãng chờ → không đổ chuông lại', () async {
        service.systemCallUiExpected = true;

        final decision = service.shouldAppRingFor('call_1');
        await service.endNativeIncoming('call_1');

        expect(await decision, isFalse);
      });
    });

    group('Người dùng thao tác trên màn hình hệ thống', () {
      test('cúp máy → báo tầng feature để rời cuộc gọi', () async {
        actions.add(const CallkitAction(CallkitActionType.ended, 'call_1'));
        await Future<void>.delayed(Duration.zero);

        expect(systemUi.ended, ['call_1']);
      });

      // Plugin báo "đã cúp" giống hệt nhau cho lệnh của app và cú bấm của
      // người dùng; hiểu nhầm là cúp luôn cuộc gọi đang diễn ra trong app.
      test('"đã cúp" do chính app vừa dọn chuông thừa → KHÔNG báo', () async {
        activeCallsAre(const [NativeCall('call_1', false)]);
        await service.endNativeIncoming('call_1');

        actions.add(const CallkitAction(CallkitActionType.ended, 'call_1'));
        await Future<void>.delayed(Duration.zero);

        expect(systemUi.ended, isEmpty);
      });

      test('tắt tiếng → báo đúng trạng thái đích', () async {
        actions.add(
          const CallkitAction(
            CallkitActionType.muteChanged,
            'call_1',
            muted: true,
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(systemUi.muteChanges, [('call_1', true)]);
      });
    });

    group('Push thường tới sau push VoIP', () {
      test(
        'hệ thống đang đổ chuông đúng cuộc này → không báo trùng, không xác minh lại',
        () async {
          activeCallsAre(const [NativeCall('call_1', false)]);

          await service.handleBackgroundPush(invitePush());

          verifyNeverShown();
          verifyNever(() => api.getCallStatus(any()));
          verifyNever(() => callkit.endCall(any()));
        },
      );

      test(
        'push VoIP không tới (máy chủ chưa cấu hình APNs) → app tự báo cuộc gọi cho hệ thống',
        () async {
          when(
            () => api.getCallStatus('call_1'),
          ).thenAnswer((_) async => 'ringing');

          await service.handleBackgroundPush(invitePush());

          verify(
            () => callkit.showIncoming(
              callId: 'call_1',
              callerName: any(named: 'callerName'),
              avatarUrl: any(named: 'avatarUrl'),
              roomName: any(named: 'roomName'),
              isVideo: false,
              timeout: any(named: 'timeout'),
            ),
          ).called(1);
        },
      );
    });

    group('isRingingOnSystemUi', () {
      test('đang đổ chuông → true; đã nghe hoặc không còn → false', () async {
        activeCallsAre(const [
          NativeCall('call_reo', false),
          NativeCall('call_nghe', true),
        ]);

        expect(await service.isRingingOnSystemUi('call_reo'), isTrue);
        expect(await service.isRingingOnSystemUi('call_nghe'), isFalse);
        expect(await service.isRingingOnSystemUi('call_het'), isFalse);
      });
    });

    group('readVoipPushToken', () {
      test('hệ thống đã cấp token → trả token', () async {
        when(() => callkit.voipPushToken()).thenAnswer((_) async => 'a1b2c3');

        expect(await service.readVoipPushToken(), 'a1b2c3');
      });

      test('hệ thống chưa cấp (chuỗi rỗng) → null', () async {
        when(() => callkit.voipPushToken()).thenAnswer((_) async => '');

        expect(await service.readVoipPushToken(), isNull);
      });
    });
  });

  group('Android — UI native chỉ là màn đổ chuông', () {
    test('lớp phủ trong app luôn đổ chuông, không chờ', () async {
      service.systemCallUiExpected = true;

      expect(await service.shouldAppRingFor('call_1'), isTrue);
      verifyNever(() => callkit.activeCalls());
    });

    test('lệnh tắt chuông kết thúc cả entry đã nghe như trước', () async {
      when(
        () => callkit.activeCalls(),
      ).thenAnswer((_) async => const [NativeCall('call_1', true)]);

      await service.endNativeIncoming('call_1');

      verify(() => callkit.endCall('call_1')).called(1);
    });

    test('không có token VoIP', () async {
      expect(await service.readVoipPushToken(), isNull);
    });
  });

  group('Từ chối qua tầng feature (onDecline)', () {
    test('đã nối phiên kèm onDecline → không dùng CallPushApi', () async {
      final declined = <String>[];
      await service.attachSession(
        onAccept: (_) async {},
        onDecline: (callId) async => declined.add(callId),
      );

      actions.add(const CallkitAction(CallkitActionType.decline, 'call_1'));
      await Future<void>.delayed(Duration.zero);

      expect(declined, ['call_1']);
      verifyNever(() => api.decline(any()));
    });

    test('onDecline ném lỗi → nuốt lỗi, không làm sập luồng sự kiện', () async {
      await service.attachSession(
        onAccept: (_) async {},
        onDecline: (_) async => throw Exception('mất mạng'),
      );

      actions.add(const CallkitAction(CallkitActionType.decline, 'call_1'));
      await Future<void>.delayed(Duration.zero);
      actions.add(const CallkitAction(CallkitActionType.decline, 'call_2'));
      await Future<void>.delayed(Duration.zero);

      verifyNever(() => api.decline(any()));
    });
  });

  group('endAllNativeCalls (FR-006 — dọn entry ma khi cúp máy)', () {
    test(
      'cúp máy xong → endAllCalls dọn sạch để cuộc gọi sau không bị guard bận chặn',
      () async {
        // given — cuộc gọi 1 đã tạo entry callkit; sau khi cúp, controller gọi
        // endAllNativeCalls. Nếu không dọn, hasActiveCall của cuộc gọi 2 (khi
        // app chạy nền) sẽ thấy entry ma → bỏ qua, không đổ chuông.
        await service.endAllNativeCalls();

        // then — mọi entry native bị xoá
        verify(() => callkit.endAllCalls()).called(1);
      },
    );

    test('endAllCalls ném lỗi platform → nuốt lỗi, không crash', () async {
      when(
        () => callkit.endAllCalls(),
      ).thenThrow(Exception('platform channel lỗi'));

      // then — không ném ra ngoài
      await service.endAllNativeCalls();
      verify(() => callkit.endAllCalls()).called(1);
    });
  });

  group('callHandleLabel — dòng phụ trên UI cuộc gọi native', () {
    test('Cuộc gọi 1-1 thoại → chỉ có loại cuộc gọi', () {
      expect(callHandleLabel(isVideo: false), 'Cuộc gọi thoại');
    });

    test('Cuộc gọi 1-1 video → chỉ có loại cuộc gọi', () {
      expect(callHandleLabel(isVideo: true), 'Cuộc gọi video');
    });

    test('Cuộc gọi nhóm thoại → kèm tên nhóm', () {
      expect(
        callHandleLabel(isVideo: false, roomName: 'Team Dev'),
        'Cuộc gọi thoại · Team Dev',
      );
    });

    test('Cuộc gọi nhóm video → kèm tên nhóm', () {
      expect(
        callHandleLabel(isVideo: true, roomName: 'Team Dev'),
        'Cuộc gọi video · Team Dev',
      );
    });

    test(
      'Backend cũ chưa gửi tên nhóm (null) → không có dấu phân cách thừa',
      () {
        expect(
          callHandleLabel(isVideo: false, roomName: null),
          'Cuộc gọi thoại',
        );
      },
    );

    test('Tên nhóm chỉ có khoảng trắng → bỏ qua như không có', () {
      expect(callHandleLabel(isVideo: true, roomName: '   '), 'Cuộc gọi video');
    });
  });

  group('call_invite nhóm — tên nhóm xuống UI native', () {
    test('Push có conversationName → truyền tên nhóm cho callkit', () async {
      when(
        () => api.getCallStatus('call_1'),
      ).thenAnswer((_) async => 'ringing');
      final push = invitePush()..['conversationName'] = 'Team Dev';

      await service.handleBackgroundPush(push);

      verify(
        () => callkit.showIncoming(
          callId: 'call_1',
          callerName: any(named: 'callerName'),
          avatarUrl: any(named: 'avatarUrl'),
          roomName: 'Team Dev',
          isVideo: any(named: 'isVideo'),
          timeout: any(named: 'timeout'),
        ),
      ).called(1);
    });

    test('Push DM (không có conversationName) → roomName null', () async {
      when(
        () => api.getCallStatus('call_1'),
      ).thenAnswer((_) async => 'ringing');

      await service.handleBackgroundPush(invitePush());

      verify(
        () => callkit.showIncoming(
          callId: 'call_1',
          callerName: any(named: 'callerName'),
          avatarUrl: any(named: 'avatarUrl'),
          roomName: null,
          isVideo: any(named: 'isVideo'),
          timeout: any(named: 'timeout'),
        ),
      ).called(1);
    });
  });

  group('callAvatarOrDefault — ảnh người gọi trên UI cuộc gọi native', () {
    test('Người gọi có avatar → giữ nguyên URL của họ', () {
      expect(
        callAvatarOrDefault(
          'https://chat.example.com/avatars/user/abc_128.jpg',
        ),
        'https://chat.example.com/avatars/user/abc_128.jpg',
      );
    });

    test('Người gọi chưa đặt avatar (null) → dùng ảnh mặc định', () {
      expect(callAvatarOrDefault(null), defaultCallAvatarAsset);
    });

    test('Chuỗi rỗng → dùng ảnh mặc định', () {
      expect(callAvatarOrDefault(''), defaultCallAvatarAsset);
    });

    test('Chuỗi chỉ có khoảng trắng → dùng ảnh mặc định', () {
      // Backend bỏ khoá avatarUrl khi user chưa có ảnh, nhưng payload FCM là
      // map chuỗi nên một giá trị rỗng/space vẫn lọt xuống được.
      expect(callAvatarOrDefault('   '), defaultCallAvatarAsset);
    });

    test('Ảnh mặc định là asset đã khai trong pubspec, không phải URL', () {
      expect(defaultCallAvatarAsset, startsWith('assets/'));
      expect(defaultCallAvatarAsset, isNot(startsWith('http')));
    });
  });
}

/// Ghi lại những gì [CallPushService] báo lên từ màn hình cuộc gọi của hệ thống.
class _RecordingSystemCallUi implements SystemCallUiListener {
  final List<String> ringing = [];
  final List<String> ended = [];
  final List<(String, bool)> muteChanges = [];

  @override
  void onRinging(String callId) => ringing.add(callId);

  @override
  Future<void> onEnded(String callId) async => ended.add(callId);

  @override
  Future<void> onMuteChanged(String callId, {required bool muted}) async =>
      muteChanges.add((callId, muted));
}
