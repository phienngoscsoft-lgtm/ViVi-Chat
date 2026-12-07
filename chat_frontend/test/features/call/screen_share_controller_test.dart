import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/data/call_repository.dart';
import 'package:chat_frontend/data/models/call.dart';
import 'package:chat_frontend/features/call/call_controller.dart';
import 'package:chat_frontend/features/call/call_state.dart';
import 'package:chat_frontend/services/call_data_channel.dart';
import 'package:chat_frontend/services/call_foreground_service.dart';
import 'package:chat_frontend/services/call_media_service.dart';

class _MockCallRepository extends Mock implements CallRepository {}

class _MockCallMediaService extends Mock implements CallMediaService {}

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

/// Feature 023 — Chia sẻ màn hình: hành vi phía controller (bắt đầu/dừng,
/// thay-thế một-người-trình-bày, đồng bộ khi dừng ngoài app, tự chuyển bố cục).
/// Contract: specs/023-call-screen-share/contracts/screen-share-signaling.md
void main() {
  late _MockCallRepository repo;
  late _MockCallMediaService media;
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

  CallTileInfo shareTile(String identity) => CallTileInfo(
    identity: '$identity#screen',
    name: identity,
    micMuted: true,
    cameraOn: true,
    isScreenShare: true,
  );

  setUpAll(() {
    registerFallbackValue(CallDataType.screenShareTakeover);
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
    when(() => media.participantIdentities()).thenReturn(['u_me', 'u_bob']);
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
    when(() => media.setMicrophoneEnabled(any())).thenAnswer((_) async {});
    when(() => media.enableMicrophoneWithRetry()).thenAnswer((_) async => true);
    when(() => media.setSpeakerphoneOn(any())).thenAnswer((_) async {});
    when(() => media.hasRemoteParticipants).thenReturn(false);
    when(
      () => media.startScreenShare(sourceId: any(named: 'sourceId')),
    ).thenAnswer((_) async {});
    when(() => media.stopScreenShare()).thenAnswer((_) async {});
    when(() => media.isLocalScreenSharing).thenReturn(false);
    when(() => media.hasRemoteScreenShare).thenReturn(false);
    when(() => media.screenShareTiles()).thenReturn(const []);
    controller = CallController(
      repo,
      media,
      ringtone: _FakeRingtone(),
      ensurePermissions: ({required bool video}) async {},
      foregroundService: _NoopForegroundService(),
    );
  });

  tearDown(() {
    controller.dispose();
    dataEvents.close();
    roomChanges.close();
  });

  /// Đưa controller vào trạng thái đang trong cuộc gọi để các hành động chia sẻ
  /// (vốn no-op khi không active) chạy được.
  Future<void> enterCall() async {
    when(
      () => repo.createCall(
        conversationId: any(named: 'conversationId'),
        peerId: any(named: 'peerId'),
        mediaType: any(named: 'mediaType'),
      ),
    ).thenAnswer((_) async => joinInfo);
    await controller.startCall(peerId: 'u_bob', peerName: 'Bob');
  }

  group('startShare / stopShare (US1)', () {
    test(
      'startShare trên Web → gọi media.startScreenShare + cờ đang-chia-sẻ',
      () async {
        // given
        await enterCall();

        // when — Web không có sourceId
        await controller.startShare();

        // then
        verify(() => media.startScreenShare(sourceId: null)).called(1);
        expect(controller.state.isSharingScreen, isTrue);
        // Không có ai đang chia sẻ → không phát tín hiệu thay thế.
        verifyNever(
          () => media.publishCallData(
            CallDataType.screenShareTakeover,
            any(),
            reliable: any(named: 'reliable'),
          ),
        );
      },
    );

    test('stopShare → gọi media.stopScreenShare + tắt cờ', () async {
      await enterCall();
      await controller.startShare();

      await controller.stopShare();

      verify(() => media.stopScreenShare()).called(1);
      expect(controller.state.isSharingScreen, isFalse);
    });

    test('không active → startShare là no-op', () async {
      await controller.startShare();
      verifyNever(
        () => media.startScreenShare(sourceId: any(named: 'sourceId')),
      );
      expect(controller.state.isSharingScreen, isFalse);
    });
  });

  group('Một người trình bày tại một thời điểm (US3)', () {
    test(
      'startShare desktop với notifyTakeover → phát tín hiệu thay thế TRƯỚC khi capture',
      () async {
        // given
        await enterCall();

        // when — người mới thay thế người đang chia sẻ
        await controller.startShare(sourceId: 'window:1', notifyTakeover: true);

        // then — thứ tự: publish takeover (reliable) rồi mới startScreenShare
        verifyInOrder([
          () => media.publishCallData(
            CallDataType.screenShareTakeover,
            any(),
            reliable: true,
          ),
          () => media.startScreenShare(sourceId: 'window:1'),
        ]);
        expect(controller.state.isSharingScreen, isTrue);
      },
    );

    test(
      'nhận screen_share_takeover khi MÌNH đang chia sẻ → tự dừng (FR-010)',
      () async {
        // given — mình đang chia sẻ
        await enterCall();
        await controller.startShare();
        clearInteractions(media);

        // when — người khác giành lượt trình bày
        dataEvents.add(
          const CallDataEvent(
            type: CallDataType.screenShareTakeover,
            from: 'u_bob',
            ts: 1,
            payload: {},
          ),
        );
        await Future<void>.delayed(Duration.zero);

        // then
        verify(() => media.stopScreenShare()).called(1);
        expect(controller.state.isSharingScreen, isFalse);
      },
    );

    test('nhận takeover khi mình KHÔNG chia sẻ → bỏ qua', () async {
      await enterCall();

      dataEvents.add(
        const CallDataEvent(
          type: CallDataType.screenShareTakeover,
          from: 'u_bob',
          ts: 1,
          payload: {},
        ),
      );
      await Future<void>.delayed(Duration.zero);

      verifyNever(() => media.stopScreenShare());
    });
  });

  group('Đồng bộ & tự chuyển bố cục', () {
    test(
      'dừng chia sẻ ngoài app (track biến mất) → reconcile tắt cờ (FR-007)',
      () async {
        // given — đang chia sẻ, rồi track bị huỷ ở tầng SDK
        await enterCall();
        await controller.startShare();
        when(() => media.isLocalScreenSharing).thenReturn(false);

        // when — phòng thay đổi (LocalTrackUnpublished)
        roomChanges.add(null);
        await Future<void>.delayed(Duration.zero);

        // then
        expect(controller.state.isSharingScreen, isFalse);
      },
    );

    test(
      'vừa xuất hiện chia sẻ + đang ở lưới → tự chuyển sang chế độ người nói (FR-005a)',
      () async {
        // given — đang ở chế độ lưới, chưa có chia sẻ
        await enterCall();
        expect(controller.state.viewMode, CallViewMode.grid);

        // when — có người bắt đầu chia sẻ
        when(() => media.screenShareTiles()).thenReturn([shareTile('u_bob')]);
        roomChanges.add(null);
        await Future<void>.delayed(Duration.zero);

        // then — ô lớn được đưa lên (chế độ người nói)
        expect(controller.state.viewMode, CallViewMode.speaker);
      },
    );

    test(
      'người trình bày dừng chia sẻ → tự trả về lưới (không kẹt ở người nói)',
      () async {
        // given — đang xem chia sẻ ở chế độ người nói
        await enterCall();
        when(() => media.screenShareTiles()).thenReturn([shareTile('u_bob')]);
        roomChanges.add(null);
        await Future<void>.delayed(Duration.zero);
        expect(controller.state.viewMode, CallViewMode.speaker);

        // when — người kia dừng chia sẻ
        when(() => media.screenShareTiles()).thenReturn([]);
        roomChanges.add(null);
        await Future<void>.delayed(Duration.zero);

        // then — về lưới; nút đổi chế độ đang ẩn nên đây là đường thoát duy nhất
        expect(controller.state.viewMode, CallViewMode.grid);
        expect(controller.state.currentPage, 0);
      },
    );
  });
}
