import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/call_repository.dart';
import 'package:chat_frontend/data/models/call.dart';
import 'package:chat_frontend/features/call/active_call_status.dart';
import 'package:chat_frontend/features/call/call_controller.dart';
import 'package:chat_frontend/features/call/widgets/call_banner.dart';
import 'package:chat_frontend/services/call_foreground_service.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/services/call_proximity_service.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _MockCallRepository extends Mock implements CallRepository {}

class _MockCallMediaService extends Mock implements CallMediaService {}

/// Foreground service no-op — widget test không đụng plugin wakelock/foreground.
class _NoopForegroundService extends CallForegroundService {
  @override
  Future<void> start({required bool video}) async {}

  @override
  Future<void> stop() async {}
}

/// Cảm biến tiệm cận no-op — widget test không đụng platform channel.
class _NoopProximityService extends CallProximityService {
  @override
  Future<void> setActive(bool value) async {}
}

/// Feature 017 — banner "cuộc gọi đang diễn ra" (FR-013).
void main() {
  const channel = 'chat:room:c_room1';

  late _MockCallRepository repo;
  late _MockCallMediaService media;

  CallStatusEvent status({
    String status = 'active',
    int count = 3,
    String callId = 'call_1',
  }) => CallStatusEvent(
    callId: callId,
    status: status,
    mediaType: 'audio',
    participantCount: count,
    participantIds: const [],
  );

  Call call({String status = 'active', String id = 'call_1'}) => Call(
    id: id,
    conversationId: 'c_room1',
    initiatorId: 'u_alice',
    mediaType: 'audio',
    status: status,
  );

  setUp(() {
    repo = _MockCallRepository();
    media = _MockCallMediaService();
    when(() => media.stateStream).thenAnswer((_) => const Stream.empty());
    when(() => media.callDataStream).thenAnswer((_) => const Stream.empty());
    when(() => media.roomChangedStream).thenAnswer((_) => const Stream.empty());
    when(() => media.disconnect()).thenAnswer((_) async {});
    // Mặc định server xác nhận cuộc gọi còn sống → banner giữ nguyên.
    when(() => repo.getById(any())).thenAnswer((_) async => call());
  });

  ProviderContainer containerWith() {
    final container = ProviderContainer(
      overrides: [
        callRepositoryProvider.overrideWithValue(repo),
        callControllerProvider.overrideWith(
          (ref) => CallController(
            repo,
            media,
            ensurePermissions: ({required bool video}) async {},
            foregroundService: _NoopForegroundService(),
            proximityService: _NoopProximityService(),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Widget app(ProviderContainer container) => UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(body: CallBanner(channel: channel)),
    ),
  );

  testWidgets('kênh có cuộc gọi sống → hiện banner với số người', (
    tester,
  ) async {
    final container = containerWith();
    container
        .read(activeCallStatusProvider.notifier)
        .handleStatus(channel, status());

    await tester.pumpWidget(app(container));

    expect(find.text('Cuộc gọi đang diễn ra · 3 người'), findsOneWidget);
    expect(find.text('Tham gia'), findsOneWidget);
  });

  testWidgets('không có cuộc gọi → không render gì', (tester) async {
    final container = containerWith();

    await tester.pumpWidget(app(container));

    expect(find.text('Tham gia'), findsNothing);
  });

  testWidgets('call.status ended → banner biến mất (FR-015)', (tester) async {
    final container = containerWith();
    final notifier = container.read(activeCallStatusProvider.notifier);
    notifier.handleStatus(channel, status());

    await tester.pumpWidget(app(container));
    expect(find.text('Tham gia'), findsOneWidget);

    notifier.handleStatus(channel, status(status: 'ended', count: 0));
    await tester.pump();

    expect(find.text('Tham gia'), findsNothing);
  });

  testWidgets('số người cập nhật realtime theo call.status', (tester) async {
    final container = containerWith();
    final notifier = container.read(activeCallStatusProvider.notifier);
    notifier.handleStatus(channel, status(count: 2));

    await tester.pumpWidget(app(container));
    expect(find.text('Cuộc gọi đang diễn ra · 2 người'), findsOneWidget);

    notifier.handleStatus(channel, status(count: 5));
    await tester.pump();

    expect(find.text('Cuộc gọi đang diễn ra · 5 người'), findsOneWidget);
  });

  group('Banner ma — lỡ mất sự kiện call.status ended', () {
    testWidgets('server báo cuộc gọi đã kết thúc → banner tự gỡ', (
      tester,
    ) async {
      // given — client vẫn giữ trạng thái "đang diễn ra" (event ended không tới)
      when(
        () => repo.getById('call_1'),
      ).thenAnswer((_) async => call(status: 'ended'));
      final container = containerWith();
      container
          .read(activeCallStatusProvider.notifier)
          .handleStatus(channel, status());

      // when — banner hiện lên và tự đối chiếu với server
      await tester.pumpWidget(app(container));
      await tester.pump();

      // then
      expect(find.text('Tham gia'), findsNothing);
      expect(container.read(activeCallStatusProvider), isEmpty);
    });

    testWidgets('cuộc gọi không còn tồn tại (404 → null) → banner tự gỡ', (
      tester,
    ) async {
      when(() => repo.getById('call_1')).thenAnswer((_) async => null);
      final container = containerWith();
      container
          .read(activeCallStatusProvider.notifier)
          .handleStatus(channel, status());

      await tester.pumpWidget(app(container));
      await tester.pump();

      expect(find.text('Tham gia'), findsNothing);
    });

    testWidgets('không xác minh được (lỗi mạng) → GIỮ banner', (tester) async {
      when(() => repo.getById('call_1')).thenThrow(Exception('mất mạng'));
      final container = containerWith();
      container
          .read(activeCallStatusProvider.notifier)
          .handleStatus(channel, status());

      await tester.pumpWidget(app(container));
      await tester.pump();

      expect(
        find.text('Tham gia'),
        findsOneWidget,
        reason: 'chỉ bằng chứng "đã kết thúc" mới được phép gỡ banner',
      );
    });

    testWidgets('bấm Tham gia mà cuộc gọi đã tàn (410) → toast + gỡ banner', (
      tester,
    ) async {
      when(
        () => repo.accept('call_1'),
      ).thenThrow(ApiException(410, 'CALL_ENDED', 'Cuộc gọi đã kết thúc'));
      final container = containerWith();
      container
          .read(activeCallStatusProvider.notifier)
          .handleStatus(channel, status());

      await tester.pumpWidget(app(container));
      await tester.tap(find.byKey(const Key('call-banner-join')));
      await tester.pump();
      await tester.pump();

      expect(find.text('Cuộc gọi đã kết thúc'), findsOneWidget);
      expect(find.text('Tham gia'), findsNothing);
      expect(container.read(activeCallStatusProvider), isEmpty);

      // Xả timer tự tắt của toast để test không kết thúc khi còn timer treo.
      await tester.pump(const Duration(seconds: 3));
    });
  });
}
