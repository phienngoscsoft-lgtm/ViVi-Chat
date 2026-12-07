import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/data/call_repository.dart';
import 'package:chat_frontend/data/models/call.dart';
import 'package:chat_frontend/features/call/call_controller.dart';
import 'package:chat_frontend/features/call/call_state.dart';
import 'package:chat_frontend/features/call/widgets/call_controls.dart';
import 'package:chat_frontend/services/call_foreground_service.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/services/call_proximity_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _MockCallRepository extends Mock implements CallRepository {}

class _MockCallMediaService extends Mock implements CallMediaService {}

/// Khoá màn theo cảm biến tiệm cận chạm platform channel — thay bằng no-op để
/// test không phụ thuộc native.
class _NoopProximityService extends CallProximityService {
  @override
  Future<void> setActive(bool value) async {}
}

class _NoopForegroundService extends CallForegroundService {
  @override
  Future<void> start({required bool video}) async {}
  @override
  Future<void> stop() async {}
}

class _FakeRingtone implements CallRingtone {
  @override
  void start({bool outgoing = false, bool speakerOn = false}) {}
  @override
  void stop() {}
  @override
  void prime() {}
  @override
  void dispose() {}
}

/// Micro, loa và camera — track của chính mình — phải dùng được NGAY khi đang
/// gọi đi / đang kết nối: người dùng thường tắt tiếng, bật loa, hoặc tắt camera
/// trước khi bên kia nghe máy. Trước đây mọi nút đều khoá tới khi vào đàm thoại
/// nên lúc đó chỉ còn nút cúp máy bấm được; riêng nút camera còn sót lại cả sau
/// lần nới khoá đầu tiên dù camera đã phát hình thật từ lúc đổ chuông.
void main() {
  late _MockCallRepository repo;
  late _MockCallMediaService media;
  late CallController controller;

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

  setUp(() {
    repo = _MockCallRepository();
    media = _MockCallMediaService();
    when(() => media.stateStream).thenAnswer((_) => const Stream.empty());
    when(() => media.callDataStream).thenAnswer((_) => const Stream.empty());
    when(() => media.roomChangedStream).thenAnswer((_) => const Stream.empty());
    when(() => media.localIdentity).thenReturn('u_me');
    when(() => media.participantIdentities()).thenReturn(const ['u_me']);
    when(() => media.hasRemoteParticipants).thenReturn(false);
    when(() => media.disconnect()).thenAnswer((_) async {});
    when(
      () => media.connect(
        url: any(named: 'url'),
        token: any(named: 'token'),
      ),
    ).thenAnswer((_) async {});
    when(() => media.setMicrophoneEnabled(any())).thenAnswer((_) async {});
    when(() => media.enableMicrophoneWithRetry()).thenAnswer((_) async => true);
    when(() => media.setSpeakerphoneOn(any())).thenAnswer((_) async {});
    when(() => media.setCameraEnabled(any())).thenAnswer((_) async {});
    when(
      () => repo.createCall(
        conversationId: any(named: 'conversationId'),
        peerId: any(named: 'peerId'),
        mediaType: any(named: 'mediaType'),
      ),
    ).thenAnswer((_) async => joinInfo);
    controller = CallController(
      repo,
      media,
      ringtone: _FakeRingtone(),
      ensurePermissions: ({required bool video}) async {},
      foregroundService: _NoopForegroundService(),
      proximityService: _NoopProximityService(),
    );
  });

  // controller do ProviderScope sở hữu (overrideWith) nên tự bị dispose theo cây
  // widget — không tự gọi dispose ở đây (tránh double-dispose).

  Future<void> pumpControls(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          callMediaServiceProvider.overrideWithValue(media),
          callControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(body: CallControls()),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('đang đổ chuông gọi đi → tắt tiếng được ngay', (tester) async {
    // given — đã bấm gọi, bên kia chưa nghe máy
    await controller.startCall(peerId: 'u_bob');
    expect(controller.state.phase, CallPhase.outgoingRinging);
    await pumpControls(tester);

    // when
    await tester.tap(find.byKey(const Key('call-toggle-mic')));
    await tester.pump();

    // then — trạng thái tắt tiếng được ghi nhận để khi vào đàm thoại vẫn giữ
    expect(controller.state.micEnabled, false);
  });

  testWidgets(
    'đang đổ chuông gọi đi → loa ngoài bật sẵn, bấm là tắt được ngay',
    (tester) async {
      await controller.startCall(peerId: 'u_bob');
      expect(controller.state.speakerOn, true);
      await pumpControls(tester);

      await tester.tap(find.byKey(const Key('call-toggle-speaker')));
      await tester.pump();

      verify(() => media.setSpeakerphoneOn(false)).called(1);
      expect(controller.state.speakerOn, false);
    },
  );

  testWidgets('đang đổ chuông gọi video → tắt được camera đang phát hình', (
    tester,
  ) async {
    // given — gọi video: camera đã publish ngay khi vào phòng, trước lúc bên
    // kia nghe máy (CallController.startCall → _connectMedia).
    await controller.startCall(peerId: 'u_bob', video: true);
    expect(controller.state.phase, CallPhase.outgoingRinging);
    expect(controller.state.cameraEnabled, true);
    await pumpControls(tester);

    // when
    await tester.tap(find.byKey(const Key('call-toggle-camera')));
    await tester.pump();

    // then
    verify(() => media.setCameraEnabled(false)).called(1);
    expect(controller.state.cameraEnabled, false);
  });

  testWidgets('đang đổ chuông gọi thoại → bật được camera', (tester) async {
    await controller.startCall(peerId: 'u_bob');
    await pumpControls(tester);

    await tester.tap(find.byKey(const Key('call-toggle-camera')));
    await tester.pump();

    verify(() => media.setCameraEnabled(true)).called(1);
    expect(controller.state.cameraEnabled, true);
  });

  testWidgets('không có cuộc gọi nào → nút micro không bấm được', (
    tester,
  ) async {
    await pumpControls(tester);

    await tester.tap(find.byKey(const Key('call-toggle-mic')));
    await tester.pump();

    expect(controller.state.micEnabled, true);
    verifyNever(() => media.setMicrophoneEnabled(any()));
  });

  testWidgets('không có cuộc gọi nào → nút camera không bấm được', (
    tester,
  ) async {
    await pumpControls(tester);

    await tester.tap(find.byKey(const Key('call-toggle-camera')));
    await tester.pump();

    expect(controller.state.cameraEnabled, false);
    verifyNever(() => media.setCameraEnabled(any()));
  });
}
