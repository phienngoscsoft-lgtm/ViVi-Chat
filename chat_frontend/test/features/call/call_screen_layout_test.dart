import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/core/call/call_ui_flags.dart';
import 'package:chat_frontend/data/call_repository.dart';
import 'package:chat_frontend/data/models/call.dart';
import 'package:chat_frontend/features/call/call_controller.dart';
import 'package:chat_frontend/features/call/call_screen.dart';
import 'package:chat_frontend/features/call/call_state.dart';
import 'package:chat_frontend/features/call/widgets/call_controls.dart';
import 'package:chat_frontend/services/call_foreground_service.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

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

/// Bố cục màn hình gọi kiểu Zalo: lớp điều khiển tự ẩn khi đang xem video, cuộc
/// gọi đôi dùng ô lớn + PiP, nhóm đông vuốt trang, chạm ô để phóng to.
void main() {
  late _MockCallRepository repo;
  late _MockCallMediaService media;
  late CallController controller;
  late StreamController<void> roomChanges;

  const joinInfo = CallJoinInfo(
    call: Call(
      id: 'call_1',
      conversationId: 'c_1',
      initiatorId: 'u_me',
      mediaType: 'video',
      status: 'ringing',
    ),
    livekitUrl: 'ws://localhost:7880',
    livekitToken: 'token',
  );

  /// [cameraOn] = true để màn hình chọn bố cục video (không cần bật camera của
  /// mình — `toggleCamera` chạm platform channel nên không await được trong
  /// widget test).
  CallTileInfo tile(
    String identity, {
    bool isLocal = false,
    bool cameraOn = false,
  }) => CallTileInfo(
    identity: identity,
    name: identity,
    micMuted: false,
    cameraOn: cameraOn,
    isLocal: isLocal,
  );

  /// Người kia đang bật camera → màn hình vào bố cục video.
  void givenRemoteVideo(List<String> identities) {
    when(() => media.remoteParticipants()).thenReturn([
      for (final identity in identities) tile(identity, cameraOn: true),
    ]);
  }

  setUp(() {
    repo = _MockCallRepository();
    media = _MockCallMediaService();
    roomChanges = StreamController<void>.broadcast();
    when(() => media.stateStream).thenAnswer((_) => const Stream.empty());
    when(() => media.callDataStream).thenAnswer((_) => const Stream.empty());
    when(() => media.roomChangedStream).thenAnswer((_) => roomChanges.stream);
    when(() => media.localIdentity).thenReturn('u_me');
    when(() => media.participantIdentities()).thenReturn(const ['u_me']);
    when(() => media.dominantSpeaker).thenReturn(null);
    when(() => media.screenShareTiles()).thenReturn(const []);
    when(() => media.remoteParticipants()).thenReturn(const []);
    when(() => media.localTile()).thenReturn(tile('u_me', isLocal: true));
    when(() => media.hasRemoteParticipants).thenReturn(true);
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
    );
  });

  tearDown(() => roomChanges.close());

  /// Đưa controller vào đàm thoại video: gọi đi → người kia xuất hiện trong
  /// phòng LiveKit (đường vào `inCall` không phụ thuộc `call.status`).
  Future<void> enterVideoCall(WidgetTester tester, {bool video = true}) async {
    await controller.startCall(peerId: 'u_bob', video: video);
    roomChanges.add(null);
    await tester.pump();
    expect(controller.state.phase, CallPhase.inCall);
  }

  Future<void> pumpScreen(WidgetTester tester) async {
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
          home: CallScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  /// Độ mờ của lớp phủ bọc thanh điều khiển. Tìm theo tổ tiên của
  /// [CallControls] chứ không quét mọi [AnimatedOpacity] — trong cây còn hiệu
  /// ứng khác (quầng avatar) cũng dùng widget này.
  double chromeOpacity(WidgetTester tester) {
    final layer = find.ancestor(
      of: find.byType(CallControls),
      matching: find.byType(AnimatedOpacity),
    );
    expect(layer, findsOneWidget, reason: 'phải có lớp điều khiển để đo');
    return tester.widget<AnimatedOpacity>(layer).opacity;
  }

  group('Lớp điều khiển tự ẩn (GĐ1)', () {
    testWidgets('đang xem video → thanh điều khiển tự ẩn sau khoảng chờ', (
      tester,
    ) async {
      // given — đang đàm thoại, người kia đang bật camera (bố cục video)
      givenRemoteVideo(['u_bob']);
      await enterVideoCall(tester);
      await pumpScreen(tester);
      expect(chromeOpacity(tester), 1);

      // when — không thao tác gì hết khoảng chờ
      await tester.pump(kCallChromeAutoHideDelay);
      await tester.pump(kCallChromeFadeDuration);

      // then
      expect(chromeOpacity(tester), 0);
    });

    testWidgets('chạm màn hình khi đang ẩn → lớp điều khiển hiện lại', (
      tester,
    ) async {
      givenRemoteVideo(['u_bob']);
      await enterVideoCall(tester);
      await pumpScreen(tester);
      await tester.pump(kCallChromeAutoHideDelay);
      await tester.pump(kCallChromeFadeDuration);
      expect(chromeOpacity(tester), 0);

      // when — chạm vào khung hình
      await tester.tapAt(tester.getCenter(find.byType(CallScreen)));
      await tester.pump(kCallChromeFadeDuration);

      // then
      expect(chromeOpacity(tester), 1);
    });

    testWidgets('cuộc gọi thoại (không video) → không bao giờ tự ẩn', (
      tester,
    ) async {
      // given — đàm thoại nhưng không ai bật camera → bố cục audio
      await enterVideoCall(tester, video: false);
      await pumpScreen(tester);

      // when
      await tester.pump(kCallChromeAutoHideDelay);
      await tester.pump(kCallChromeFadeDuration);

      // then — nút cúp máy phải luôn bấm được ở màn thoại
      expect(chromeOpacity(tester), 1);
    });
  });

  group('Cuộc gọi đôi: ô lớn + PiP (GĐ2)', () {
    testWidgets('1 người kia + mình → có ô PiP nổi của mình', (tester) async {
      // given
      givenRemoteVideo(['u_bob']);
      await enterVideoCall(tester);

      // when
      await pumpScreen(tester);

      // then — ô nhỏ tồn tại và đang là chính mình
      final pip = find.byKey(const Key('call-self-pip'));
      expect(pip, findsOneWidget);
      expect(find.descendant(of: pip, matching: find.text('Bạn')), findsOne);
    });

    testWidgets('chạm ô PiP → hoán đổi ai được xem lớn', (tester) async {
      givenRemoteVideo(['u_bob']);
      await enterVideoCall(tester);
      await pumpScreen(tester);

      // when
      await tester.tap(find.byKey(const Key('call-self-pip')));
      await tester.pump();

      // then — người kia xuống ô nhỏ, mình lên ô lớn
      final pip = find.byKey(const Key('call-self-pip'));
      expect(find.descendant(of: pip, matching: find.text('u_bob')), findsOne);
    });
  });

  group('Lưới nhóm: vuốt trang + chạm để phóng to (GĐ3)', () {
    testWidgets('quá $kTilesPerPageLabel ô → lưới chuyển trang bằng vuốt', (
      tester,
    ) async {
      // given — 7 người khác + mình = 8 ô, vượt 6 ô/trang
      when(
        () => media.remoteParticipants(),
      ).thenReturn([for (var i = 0; i < 7; i++) tile('u_$i')]);
      await enterVideoCall(tester);

      // when
      await pumpScreen(tester);

      // then — dùng PageView, không còn nút mũi tên
      expect(find.byKey(const Key('call-grid-pages')), findsOneWidget);
      expect(find.byKey(const Key('call-page-next')), findsNothing);
    });

    testWidgets('ít người → một trang, không có PageView', (tester) async {
      givenRemoteVideo(['u_a', 'u_b']);
      await enterVideoCall(tester);

      await pumpScreen(tester);

      expect(find.byKey(const Key('call-grid-pages')), findsNothing);
    });

    testWidgets('chạm một ô trong lưới → phóng to người đó (spotlight)', (
      tester,
    ) async {
      givenRemoteVideo(['u_a', 'u_b']);
      await enterVideoCall(tester);
      await pumpScreen(tester);

      // when — chạm ô của u_a (lớp điều khiển đang hiện)
      await tester.tap(find.text('u_a'));
      await tester.pump();

      // then
      expect(controller.state.viewMode, CallViewMode.speaker);
      expect(controller.state.spotlightIdentity, 'u_a');
    });

    testWidgets('chạm lại đúng ô đang phóng to → về lưới', (tester) async {
      givenRemoteVideo(['u_a', 'u_b']);
      await enterVideoCall(tester);
      await pumpScreen(tester);

      await tester.tap(find.text('u_a'));
      await tester.pump();
      await tester.tap(find.text('u_a').first);
      await tester.pump();

      expect(controller.state.viewMode, CallViewMode.grid);
      expect(controller.state.spotlightIdentity, isNull);
    });

    testWidgets(
      'lớp điều khiển đang ẩn → cú chạm đầu chỉ đánh thức giao diện',
      (tester) async {
        when(
          () => media.remoteParticipants(),
        ).thenReturn([tile('u_a'), tile('u_b')]);
        await enterVideoCall(tester);
        await pumpScreen(tester);
        await tester.pump(kCallChromeAutoHideDelay);
        await tester.pump(kCallChromeFadeDuration);

        // when — chạm vào một ô trong lúc giao diện đang ẩn
        await tester.tap(find.text('u_a'));
        await tester.pump(kCallChromeFadeDuration);

        // then — chỉ hiện lại điều khiển, bố cục giữ nguyên
        expect(chromeOpacity(tester), 1);
        expect(controller.state.viewMode, CallViewMode.grid);
      },
    );
  });

  group('Tên nhóm của cuộc gọi', () {
    const roomLabel = Key('call-room-name');

    /// Vào một cuộc gọi NHÓM mà tiêu đề là tên người (kịch bản gọi trong nhóm
    /// nhưng màn hình đang gọi tên người khởi tạo).
    Future<void> enterRoomCall(
      WidgetTester tester, {
      required bool video,
    }) async {
      controller = CallController(
        repo,
        media,
        ringtone: _FakeRingtone(),
        ensurePermissions: ({required bool video}) async {},
        foregroundService: _NoopForegroundService(),
        roomNameOf: (conversationId) =>
            conversationId == 'c_1' ? 'Nhóm Dev' : null,
      );
      await controller.startCall(
        conversationId: 'c_1',
        video: video,
        peerName: 'Alice',
      );
      roomChanges.add(null);
      await tester.pump();
    }

    testWidgets('gọi video trong nhóm → header hiện tên nhóm', (tester) async {
      givenRemoteVideo(['u_bob']);
      await enterRoomCall(tester, video: true);

      await pumpScreen(tester);

      expect(find.byKey(roomLabel), findsOneWidget);
      expect(find.text('Nhóm Dev'), findsOneWidget);
    });

    testWidgets('gọi thoại trong nhóm → màn thoại hiện tên nhóm', (
      tester,
    ) async {
      await enterRoomCall(tester, video: false);

      await pumpScreen(tester);

      expect(find.byKey(roomLabel), findsOneWidget);
      expect(find.text('Nhóm Dev'), findsOneWidget);
    });

    testWidgets('cuộc gọi riêng → không có nhãn nhóm', (tester) async {
      await enterVideoCall(tester, video: false);

      await pumpScreen(tester);

      expect(find.byKey(roomLabel), findsNothing);
    });
  });

  group('Bảng "⋯ Thêm" (GĐ4)', () {
    Future<void> openMoreSheet(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('call-more')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('bấm ⋯ → mở bảng chứa các thao tác đã rời thanh chính', (
      tester,
    ) async {
      await enterVideoCall(tester);
      await pumpScreen(tester);

      await openMoreSheet(tester);

      // then — chỉ đổi chỗ đứng, không mất chức năng
      expect(find.byKey(const Key('more-invite')), findsOneWidget);
      expect(find.byKey(const Key('more-view-mode')), findsOneWidget);
    });

    testWidgets('tính năng đang tắt cờ → không có mặt cả trong bảng ⋯', (
      tester,
    ) async {
      // given — 4 tính năng chưa chốt giữ hay bỏ
      expect(kEnableCallReactions, isFalse);
      expect(kEnableCallRaiseHand, isFalse);
      expect(kEnableCallPoll, isFalse);
      expect(kEnableCallQa, isFalse);
      await enterVideoCall(tester);
      await pumpScreen(tester);

      await openMoreSheet(tester);

      // then — biến mất khỏi mọi lối vào của giao diện
      expect(find.byKey(const Key('more-reaction')), findsNothing);
      expect(find.byKey(const Key('more-raise-hand')), findsNothing);
      expect(find.byKey(const Key('more-raised-hands-list')), findsNothing);
      expect(find.byKey(const Key('more-poll')), findsNothing);
      expect(find.byKey(const Key('more-qa')), findsNothing);
    });
  });
}

/// Nhãn dùng trong tên test — giữ khớp với `kTilesPerPage` mà không nội suy
/// hằng số vào tên nhóm (tên test phải là literal để grep được).
const String kTilesPerPageLabel = '6';
