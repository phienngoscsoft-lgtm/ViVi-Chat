import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/features/call/call_controller.dart';

class _MockAudioPlayer extends Mock implements AudioPlayer {}

void main() {
  late _MockAudioPlayer player;
  late AudioPlayerCallRingtone ringtone;

  setUpAll(() {
    registerFallbackValue(ReleaseMode.loop);
    registerFallbackValue(AssetSource('fallback.wav'));
    registerFallbackValue(AudioContext());
  });

  setUp(() {
    player = _MockAudioPlayer();
    when(() => player.setReleaseMode(any())).thenAnswer((_) async {});
    when(() => player.setAudioContext(any())).thenAnswer((_) async {});
    when(
      () => player.play(any(), volume: any(named: 'volume')),
    ).thenAnswer((_) async {});
    when(() => player.stop()).thenAnswer((_) async {});
    ringtone = AudioPlayerCallRingtone(createPlayer: () => player);
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  /// Chạy hết chuỗi `await` bên trong lượt phát (đặt session → play).
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  String playedAsset() {
    final source =
        verify(
              () => player.play(captureAny(), volume: any(named: 'volume')),
            ).captured.single
            as AssetSource;
    return source.path;
  }

  List<AudioContext> appliedContexts() => verify(
    () => player.setAudioContext(captureAny()),
  ).captured.cast<AudioContext>();

  group('Android — chọn luồng âm thanh', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);

    test(
      'Ringback người gọi → luồng cuộc gọi, không câm khi máy rung và không theo âm lượng media',
      () async {
        ringtone.start(outgoing: true);
        await settle();

        expect(
          appliedContexts().last.android.usageType,
          AndroidUsageType.voiceCommunication,
          reason:
              'luồng chuông câm khi máy để rung; luồng media theo âm lượng '
              'media (Oppo của khách để 2/16 → không nghe thấy)',
        );
        expect(playedAsset(), 'sounds/call_ringback.wav');
      },
    );

    test('Ringback gọi thoại (loa ngoài tắt) → ra loa trong', () async {
      ringtone.start(outgoing: true);
      await settle();

      expect(appliedContexts().last.android.isSpeakerphoneOn, isFalse);
    });

    test(
      'Ringback khi bật loa ngoài → ra loa ngoài, máy vẫn ở chế độ thường',
      () async {
        ringtone.start(outgoing: true, speakerOn: true);
        await settle();

        final android = appliedContexts().last.android;
        expect(android.isSpeakerphoneOn, isTrue);
        expect(
          android.audioMode,
          AndroidAudioMode.normal,
          reason: 'chế độ đàm thoại là của WebRTC — chuông không được giành',
        );
      },
    );

    test(
      'Chuông cuộc gọi đến → luồng chuông, theo chế độ chuông của máy',
      () async {
        ringtone.start();
        await settle();

        final android = appliedContexts().single.android;
        expect(android.usageType, AndroidUsageType.notificationRingtone);
        expect(android.isSpeakerphoneOn, isFalse);
        expect(playedAsset(), 'sounds/call_ringtone.wav');
      },
    );
  });

  group('Android — LiveKit xoá cờ loa ngoài mỗi lần rời phòng', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);

    test(
      'Mỗi lần đổ chuông đều ghi lại cờ loa ngoài (đổi qua giá trị ngược trước, vì audioplayers bỏ qua context trùng)',
      () async {
        ringtone.start(outgoing: true, speakerOn: true);
        await settle();
        ringtone.stop();
        ringtone.start(outgoing: true, speakerOn: true);
        await settle();

        final speakerFlags = appliedContexts()
            .map((context) => context.android.isSpeakerphoneOn)
            .toList();
        expect(speakerFlags, [
          false,
          true,
          false,
          true,
        ], reason: 'cuộc gọi thứ hai cũng phải ghi lại loa ngoài');
      },
    );
  });

  group('iOS — audio session dùng chung cả app', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);

    test(
      'Mỗi lần đổ chuông đều đặt lại session playback (LiveKit đổi về soloAmbient sau mỗi cuộc gọi)',
      () async {
        ringtone.start(outgoing: true);
        await settle();
        ringtone.stop();
        ringtone.start(outgoing: true);
        await settle();

        final contexts = appliedContexts();
        expect(
          contexts,
          hasLength(2),
          reason: 'cuộc gọi thứ hai cũng phải đặt lại session',
        );
        expect(
          contexts.map((context) => context.iOS.category),
          everyElement(AVAudioSessionCategory.playback),
          reason: 'playback không bị công tắc Im lặng tắt tiếng',
        );
      },
    );
  });

  group('Thứ tự start/stop', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);

    test(
      'stop() tới trong lúc đang đặt session → KHÔNG phát (chuông không hồi sinh)',
      () async {
        final sessionApplied = Completer<void>();
        when(
          () => player.setAudioContext(any()),
        ).thenAnswer((_) => sessionApplied.future);

        ringtone.start();
        ringtone.stop();
        sessionApplied.complete();
        await settle();

        verifyNever(() => player.play(any(), volume: any(named: 'volume')));
      },
    );

    test('Đặt session lỗi → vẫn phát chuông', () async {
      when(
        () => player.setAudioContext(any()),
      ).thenThrow(Exception('session busy'));

      ringtone.start(outgoing: true);
      await settle();

      expect(playedAsset(), 'sounds/call_ringback.wav');
    });
  });

  test(
    'Desktop không có audio session → phát thẳng, không đặt session',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

      ringtone.start(outgoing: true);
      await settle();

      verifyNever(() => player.setAudioContext(any()));
      expect(playedAsset(), 'sounds/call_ringback.wav');
    },
  );
}
