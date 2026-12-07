import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/data/call_repository.dart';
import 'package:chat_frontend/features/call/call_controller.dart';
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

/// Feature 023 — Guard nền tảng của nút Chia sẻ màn hình: chỉ hiện trên
/// Web/desktop, ẩn trên iOS/Android (FR-004).
void main() {
  late _MockCallMediaService media;
  late CallController controller;

  setUp(() {
    media = _MockCallMediaService();
    when(() => media.stateStream).thenAnswer((_) => const Stream.empty());
    when(() => media.callDataStream).thenAnswer((_) => const Stream.empty());
    when(() => media.roomChangedStream).thenAnswer((_) => const Stream.empty());
    when(() => media.localIdentity).thenReturn('u_me');
    when(() => media.participantIdentities()).thenReturn(const ['u_me']);
    controller = CallController(
      _MockCallRepository(),
      media,
      ringtone: _FakeRingtone(),
      ensurePermissions: ({required bool video}) async {},
      foregroundService: _NoopForegroundService(),
    );
  });

  // controller do ProviderScope sở hữu (overrideWith) nên tự bị dispose khi cây
  // widget bị huỷ — không tự gọi dispose ở đây (tránh double-dispose).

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

  testWidgets('desktop (macOS) → hiện nút chia sẻ màn hình', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    await pumpControls(tester);
    expect(find.byKey(const Key('call-screen-share')), findsOneWidget);
    // Chưa chia sẻ → icon "bắt đầu chia sẻ".
    expect(find.byIcon(Icons.screen_share), findsOneWidget);
    // Reset trong thân test (trước khi khung kiểm bất biến chạy).
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('mobile (Android) → ẩn nút chia sẻ màn hình (FR-004)', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await pumpControls(tester);
    expect(find.byKey(const Key('call-screen-share')), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
