import 'dart:async';

import 'package:chat_frontend/data/appointment_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/models/appointment.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/shared_item.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/info/conversation_info_panel.dart';
import 'package:chat_frontend/features/chat/info/conversation_info_state.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
// `Page` của shared_item.dart trùng tên với `Page` route của Flutter.
import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 015 — Nhắc hẹn trong DM.
///
/// Hồi quy: hàng "Nhắc hẹn" ở panel thông tin DM trên wide-layout từng
/// `context.push('/chat/:peerId/info/reminders')` — route chưa bao giờ được
/// khai báo trong router nên rơi vào màn lỗi go_router, khiến nhắc hẹn trông
/// như chưa triển khai cho chat 1-1. Đúng hành vi: mở subview ngay trong panel,
/// giống nhánh DM mobile và nhánh nhóm.
void main() {
  group('Panel thông tin DM (wide-layout) — hàng "Nhắc hẹn"', () {
    testWidgets('Chạm "Nhắc hẹn" → mở subview trong panel, không điều hướng', (
      tester,
    ) async {
      // given — panel DM ở wide-layout, chưa mở subview nào
      final harness = _PanelHarness();
      await harness.pump(tester);
      expect(harness.container.read(reminderBoardOpenProvider), isFalse);

      // when
      await tester.tap(find.text('Nhắc hẹn'));
      await tester.pumpAndSettle();

      // then — subview mở tại chỗ; header "Nhắc hẹn" của subview thay panel
      expect(harness.container.read(reminderBoardOpenProvider), isTrue);
      expect(
        find.text('Chưa có nhắc hẹn nào trong hội thoại này'),
        findsOneWidget,
      );
      // Panel gốc đã bị subview che → hàng tuỳ chọn không còn trên cây widget.
      expect(find.byIcon(Icons.alarm), findsNothing);
    });

    testWidgets('Subview nạp danh sách nhắc hẹn theo peerId của DM', (
      tester,
    ) async {
      // given — DM chưa có conversation thật ("u_me_u_peer" là dm-key tổng hợp)
      final harness = _PanelHarness(conversationId: 'u_me_u_peer');
      await harness.pump(tester);

      // when
      await tester.tap(find.text('Nhắc hẹn'));
      await tester.pumpAndSettle();

      // then — gửi peerId để backend tự resolve, không gửi dm-key làm id
      expect(harness.appointmentRepo.lastPeerId, 'u_peer');
      expect(harness.appointmentRepo.lastConversationId, isNull);
    });
  });
}

class _PanelHarness {
  _PanelHarness({this.conversationId = 'c_1'});

  final String conversationId;
  final _FakeConversationRepository conversationRepo =
      _FakeConversationRepository();
  final _FakeMediaRepository mediaRepo = _FakeMediaRepository();
  final _FakeAppointmentRepository appointmentRepo =
      _FakeAppointmentRepository();
  final _FakeCentrifugoService centrifugo = _FakeCentrifugoService();
  late final ProviderContainer container;

  Future<void> pump(WidgetTester tester) async {
    // Wide-layout: ≥ Breakpoints.touchSidePanel để panel đi vào nhánh desktop.
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    container = ProviderContainer(
      overrides: [
        conversationRepositoryProvider.overrideWithValue(conversationRepo),
        mediaRepositoryProvider.overrideWithValue(mediaRepo),
        appointmentRepositoryProvider.overrideWithValue(appointmentRepo),
        centrifugoServiceProvider.overrideWith((ref) => centrifugo),
        myUserIdProvider.overrideWith((ref) async => 'u_me'),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(centrifugo.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: ConversationInfoPanel(
              conversationId: conversationId,
              peerId: 'u_peer',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

class _FakeConversationRepository implements ConversationRepository {
  @override
  Future<ConversationInfo?> getCachedConversationInfo(
    String conversationId,
  ) async => null;

  @override
  Future<ConversationInfo> getConversationInfo(String conversationId) async =>
      ConversationInfo(
        conversationId: conversationId,
        type: 'dm',
        peer: const UserSummary(
          id: 'u_peer',
          username: 'peer',
          displayName: 'Người đối diện',
        ),
        isPinned: false,
        mediaCount: 0,
        fileCount: 0,
        linkCount: 0,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeMediaRepository implements MediaRepository {
  @override
  Future<Page<MediaItem>> getCachedConversationMedia(
    String conversationId,
  ) async => const Page(items: []);

  @override
  Future<Page<FileItem>> getCachedConversationFiles(
    String conversationId,
  ) async => const Page(items: []);

  @override
  Future<Page<LinkItem>> getCachedConversationLinks(
    String conversationId,
  ) async => const Page(items: []);

  @override
  Future<Page<MediaItem>> listConversationMedia(
    String conversationId, {
    String type = 'both',
    int limit = 8,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async => const Page(items: []);

  @override
  Future<Page<FileItem>> listConversationFiles(
    String conversationId, {
    int limit = 5,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
    String? fileType,
  }) async => const Page(items: []);

  @override
  Future<Page<LinkItem>> listConversationLinks(
    String conversationId, {
    int limit = 5,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async => const Page(items: []);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeAppointmentRepository implements AppointmentRepository {
  String? lastConversationId;
  String? lastPeerId;

  @override
  Future<List<Appointment>> listAppointments({
    String? conversationId,
    String? peerId,
  }) async {
    lastConversationId = conversationId;
    lastPeerId = peerId;
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeCentrifugoService implements CentrifugoService {
  final StreamController<CentrifugoState> _stateCtrl =
      StreamController<CentrifugoState>.broadcast();

  @override
  Stream<CentrifugoState> get stateStream => _stateCtrl.stream;

  @override
  Future<void> dispose() => _stateCtrl.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
