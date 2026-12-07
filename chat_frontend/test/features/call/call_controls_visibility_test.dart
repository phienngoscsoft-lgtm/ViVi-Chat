import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/core/call/call_ui_flags.dart';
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

/// Thanh điều khiển gọn kiểu Zalo: chỉ những nút dùng trong hầu hết cuộc gọi
/// được hiển thị. Cảm xúc / giơ tay / bình chọn / Hỏi–Đáp tắt hẳn khỏi giao
/// diện theo cờ tính năng; thêm người / đổi camera / chế độ xem chuyển xuống
/// bảng "⋯ Thêm" (xem `core/call/call_ui_flags.dart`). Code vẫn giữ nguyên.
void main() {
  late _MockCallRepository repo;
  late _MockCallMediaService media;
  late CallController controller;

  setUp(() {
    repo = _MockCallRepository();
    media = _MockCallMediaService();
    when(() => media.stateStream).thenAnswer((_) => const Stream.empty());
    when(() => media.callDataStream).thenAnswer((_) => const Stream.empty());
    when(() => media.roomChangedStream).thenAnswer((_) => const Stream.empty());
    when(() => media.localIdentity).thenReturn('u_me');
    when(() => media.participantIdentities()).thenReturn(const ['u_me']);
    controller = CallController(
      repo,
      media,
      ringtone: _FakeRingtone(),
      ensurePermissions: ({required bool video}) async {},
      foregroundService: _NoopForegroundService(),
    );
  });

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

  testWidgets('nút đã tắt cờ → không hiện trên thanh điều khiển', (
    tester,
  ) async {
    // given — mặc định các cờ phụ đều tắt
    expect(kEnableCallReactions, isFalse);
    expect(kEnableCallRaiseHand, isFalse);
    expect(kShowCallViewModeOnMainBar, isFalse);
    expect(kEnableCallPoll, isFalse);
    expect(kEnableCallQa, isFalse);
    expect(kShowCallInviteOnMainBar, isFalse);
    expect(kShowCallSwitchCameraOnMainBar, isFalse);

    // when
    await pumpControls(tester);

    // then
    expect(find.byKey(const Key('call-reaction')), findsNothing);
    expect(find.byKey(const Key('call-raise-hand')), findsNothing);
    expect(find.byKey(const Key('call-raised-hands-list')), findsNothing);
    expect(find.byKey(const Key('call-view-mode')), findsNothing);
    expect(find.byKey(const Key('call-poll')), findsNothing);
    expect(find.byKey(const Key('call-qa')), findsNothing);
    expect(find.byKey(const Key('call-invite')), findsNothing);
  });

  testWidgets('thanh chính đúng 5 nút: mic, loa, camera, ⋯, cúp', (
    tester,
  ) async {
    await pumpControls(tester);

    expect(find.byKey(const Key('call-toggle-mic')), findsOneWidget);
    expect(find.byKey(const Key('call-toggle-speaker')), findsOneWidget);
    expect(find.byKey(const Key('call-toggle-camera')), findsOneWidget);
    expect(find.byKey(const Key('call-more')), findsOneWidget);
    expect(find.byKey(const Key('call-hangup')), findsOneWidget);
  });
}
