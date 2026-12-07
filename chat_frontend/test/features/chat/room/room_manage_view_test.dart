// Feature 029 — Màn "Quản lý nhóm" thôi nói dối.
//
// Trước đợt này màn hình không có test nào, và mọi ô bật/tắt chỉ là biến cục bộ
// trong widget. Test ở đây khoá đúng ba điều: ô hiển thị giá trị THẬT từ
// provider, gạt ô gọi repository, và mục ngoài phạm vi không giả vờ dùng được.
// Feature 037 biến "Chế độ phê duyệt thành viên mới" thành công tắc thật; chỉ
// còn "link tham gia nhóm" là "Sắp có".
import 'dart:async';

import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/room_join_request.dart';
import 'package:chat_frontend/data/models/room_settings.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/room/widgets/room_manage_view.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _FakeRoomRepository extends Mock implements RoomRepository {}

class _FakeCentrifugoService extends Mock implements CentrifugoService {}

/// Chỉ để nhánh "đồng bộ lại danh sách sau khi giải tán" chạy được trong test —
/// danh sách rỗng là đủ, bài test này không kiểm nội dung danh sách.
class _FakeConversationRepository extends Mock
    implements ConversationRepository {}

const _roomId = 'c_room029';

ConversationInfo _roomInfo({required bool amIAdmin, bool amIOwner = false}) =>
    ConversationInfo(
      conversationId: _roomId,
      type: 'room',
      name: 'Nhóm thử nghiệm',
      myRole: amIAdmin ? 'admin' : 'member',
      amIOwner: amIOwner,
      isPinned: false,
      mediaCount: 0,
      fileCount: 0,
      linkCount: 0,
    );

void main() {
  setUpAll(() => registerFallbackValue(RoomSettings.defaults));

  late _FakeRoomRepository repository;
  late _FakeCentrifugoService centrifugo;
  late _FakeConversationRepository conversations;
  late StreamController<ChatEvent> events;

  setUp(() {
    repository = _FakeRoomRepository();
    centrifugo = _FakeCentrifugoService();
    conversations = _FakeConversationRepository();
    when(() => conversations.getCachedConversationsSync()).thenReturn(const []);
    when(
      () => conversations.syncConversationsDirect(),
    ).thenAnswer((_) async => const []);
    events = StreamController<ChatEvent>.broadcast();
    when(
      () => centrifugo.subscribeChannel(any()),
    ).thenAnswer((_) => events.stream);
    when(
      () => repository.getRoomSettings(_roomId),
    ).thenAnswer((_) async => RoomSettings.defaults);
    when(
      () => repository.listJoinRequests(_roomId),
    ).thenAnswer((_) async => const <RoomJoinRequest>[]);
  });

  tearDown(() => events.close());

  Future<void> pumpView(
    WidgetTester tester, {
    bool amIAdmin = true,
    bool amIOwner = false,
    RoomSettings? settings,
  }) async {
    when(
      () => repository.getRoomSettings(_roomId),
    ).thenAnswer((_) async => settings ?? RoomSettings.defaults);

    // Router thật (không phải `home:`) vì giải tán nhóm xong màn hình điều
    // hướng về danh sách hội thoại — không có router thì nhánh đó không chạy được.
    final router = GoRouter(
      initialLocation: '/manage',
      routes: [
        GoRoute(
          path: '/manage',
          builder: (_, _) => Scaffold(
            body: RoomManageView(
              info: _roomInfo(amIAdmin: amIAdmin, amIOwner: amIOwner),
            ),
          ),
        ),
        GoRoute(
          path: '/conversations',
          builder: (_, _) =>
              const Scaffold(body: Text('danh-sách-hội-thoại-stub')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomRepositoryProvider.overrideWithValue(repository),
          centrifugoServiceProvider.overrideWithValue(centrifugo),
          conversationRepositoryProvider.overrideWithValue(conversations),
          currentAccountIdProvider.overrideWithValue('u_me'),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Màn hình dài hơn khung test — cuộn tới mục cần xem trước khi tìm.
  Future<void> scrollTo(WidgetTester tester, String label) async {
    await tester.scrollUntilVisible(
      find.text(label),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  group('Hiển thị giá trị thật từ cấu hình nhóm', () {
    testWidgets('Nhóm đang khoá gửi tin → ô "Gửi tin nhắn" không tick', (
      tester,
    ) async {
      await pumpView(
        tester,
        settings: RoomSettings.defaults.copyWith(allowMemberSendMessage: false),
      );

      final checkbox = tester.widget<Container>(
        find
            .descendant(
              of: find.ancestor(
                of: find.text('Gửi tin nhắn'),
                matching: find.byType(InkWell),
              ),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = checkbox.decoration as BoxDecoration;
      expect(
        decoration.color,
        Colors.transparent,
        reason: 'ô không tick khi quyền đã bị tắt',
      );
    });

    testWidgets(
      'Công tắc đánh dấu tin trưởng/phó nhóm phản ánh cấu hình đã lưu',
      (tester) async {
        await pumpView(
          tester,
          settings: RoomSettings.defaults.copyWith(
            highlightAdminMessages: false,
          ),
        );

        // Đúng ba công tắc: phê duyệt (037), đánh dấu tin, đọc lịch sử. Mục
        // "link tham gia nhóm" chưa làm nên không có công tắc để gạt nhầm.
        final toggles = tester.widgetList<Switch>(find.byType(Switch)).toList();
        expect(toggles, hasLength(3));
        expect(
          toggles[1].value,
          isFalse,
          reason: 'công tắc thứ hai là "Đánh dấu tin nhắn từ trưởng/phó nhóm"',
        );
        expect(toggles.last.value, isTrue);
      },
    );
  });

  group('Gạt ô ghi xuống server', () {
    testWidgets('Bỏ tick "Tạo mới bình chọn" → gọi repository với cờ đã tắt', (
      tester,
    ) async {
      when(() => repository.updateRoomSettings(_roomId, any())).thenAnswer(
        (_) async =>
            RoomSettings.defaults.copyWith(allowMemberCreatePoll: false),
      );
      await pumpView(tester);

      await tester.tap(find.text('Tạo mới bình chọn'));
      await tester.pumpAndSettle();

      final captured =
          verify(
                () => repository.updateRoomSettings(_roomId, captureAny()),
              ).captured.single
              as RoomSettings;
      expect(captured.allowMemberCreatePoll, isFalse);
      expect(
        captured.allowMemberPin,
        isTrue,
        reason: 'ghi trọn bộ nhưng chỉ đổi đúng cờ vừa gạt',
      );
    });

    testWidgets('Thành viên thường mở màn hình → chạm vào ô không ghi gì', (
      tester,
    ) async {
      await pumpView(tester, amIAdmin: false);

      await tester.tap(find.text('Tạo mới bình chọn'));
      await tester.pumpAndSettle();

      verifyNever(() => repository.updateRoomSettings(any(), any()));
    });
  });

  group('US5 — không hứa những gì chưa làm được', () {
    testWidgets(
      'Mục link tham gia nhóm hiện nhãn "Sắp có", không có công tắc',
      (tester) async {
        await pumpView(tester);

        await scrollTo(tester, 'Cho phép dùng link tham gia nhóm');
        expect(find.text('Cho phép dùng link tham gia nhóm'), findsOneWidget);
        expect(find.text('Sắp có'), findsOneWidget);
        expect(find.byType(Switch), findsNWidgets(3));
      },
    );

    testWidgets('Chạm vào mục link tham gia nhóm → không ghi cấu hình nào', (
      tester,
    ) async {
      await pumpView(tester);

      await scrollTo(tester, 'Cho phép dùng link tham gia nhóm');
      await tester.tap(find.text('Cho phép dùng link tham gia nhóm'));
      await tester.pumpAndSettle();

      verifyNever(() => repository.updateRoomSettings(any(), any()));
    });
  });

  group('037 — Chế độ phê duyệt thành viên mới', () {
    // FR-023: mục này thôi là "Sắp có", thành công tắc thật.
    testWidgets('Gạt công tắc phê duyệt → ghi cờ đã tắt xuống server', (
      tester,
    ) async {
      when(() => repository.updateRoomSettings(_roomId, any())).thenAnswer(
        (_) async =>
            RoomSettings.defaults.copyWith(requireMemberApproval: false),
      );
      await pumpView(tester);

      await scrollTo(tester, 'Chế độ phê duyệt thành viên mới');
      await tester.tap(find.text('Chế độ phê duyệt thành viên mới'));
      await tester.pumpAndSettle();

      final captured =
          verify(
                () => repository.updateRoomSettings(_roomId, captureAny()),
              ).captured.single
              as RoomSettings;
      expect(captured.requireMemberApproval, isFalse);
    });

    testWidgets('Phê duyệt bật → có lối vào "Duyệt thành viên"', (
      tester,
    ) async {
      await pumpView(tester);

      await scrollTo(tester, 'Chế độ phê duyệt thành viên mới');
      expect(find.text('Duyệt thành viên'), findsOneWidget);
    });

    testWidgets(
      'Phê duyệt tắt, không còn yêu cầu chờ → ẩn "Duyệt thành viên"',
      (tester) async {
        await pumpView(
          tester,
          settings: RoomSettings.defaults.copyWith(
            requireMemberApproval: false,
          ),
        );

        await scrollTo(tester, 'Chế độ phê duyệt thành viên mới');
        expect(find.text('Duyệt thành viên'), findsNothing);
      },
    );

    // FR-014: tắt công tắc không tự duyệt ai, yêu cầu còn lại vẫn xử lý được.
    testWidgets(
      'Phê duyệt tắt nhưng còn yêu cầu chờ → vẫn hiện "Duyệt thành viên" kèm số',
      (tester) async {
        when(() => repository.listJoinRequests(_roomId)).thenAnswer(
          (_) async => [
            RoomJoinRequest(
              userId: 'u_x',
              username: 'x',
              displayName: 'X',
              accountActive: true,
              requestedAt: DateTime(2026, 9, 25),
            ),
          ],
        );
        await pumpView(
          tester,
          settings: RoomSettings.defaults.copyWith(
            requireMemberApproval: false,
          ),
        );

        await scrollTo(tester, 'Chế độ phê duyệt thành viên mới');
        expect(find.text('Duyệt thành viên'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
      },
    );
  });

  group('Giải tán nhóm', () {
    const dissolveLabel = 'Giải tán nhóm';

    testWidgets('Trưởng nhóm → thấy nút giải tán ở cuối màn', (tester) async {
      await pumpView(tester, amIOwner: true);

      await scrollTo(tester, dissolveLabel);
      expect(find.text(dissolveLabel), findsOneWidget);
    });

    testWidgets(
      'Phó nhóm (quản trị viên nhưng không phải trưởng) → không có nút giải tán',
      (tester) async {
        await pumpView(tester, amIOwner: false);

        // Cuộn hết màn hình rồi mới kết luận là không có.
        await scrollTo(tester, 'Trưởng & phó nhóm');
        expect(find.text(dissolveLabel), findsNothing);
      },
    );

    testWidgets(
      'Chọn "Không" trong hộp thoại xác nhận → không giải tán gì cả',
      (tester) async {
        await pumpView(tester, amIOwner: true);
        await scrollTo(tester, dissolveLabel);

        await tester.tap(find.text(dissolveLabel));
        await tester.pumpAndSettle();
        // Hộp thoại nói rõ hậu quả trước khi người dùng quyết định.
        expect(find.textContaining('KHÔNG THỂ khôi phục'), findsOneWidget);

        await tester.tap(find.text('Không'));
        await tester.pumpAndSettle();

        verifyNever(() => repository.dissolveRoom(any()));
      },
    );

    testWidgets('Xác nhận giải tán → gọi backend rồi rời khỏi màn nhóm', (
      tester,
    ) async {
      when(() => repository.dissolveRoom(_roomId)).thenAnswer((_) async {});
      await pumpView(tester, amIOwner: true);
      await scrollTo(tester, dissolveLabel);

      // Mở hộp thoại rồi bấm nút xác nhận (nút trong hộp thoại, không phải nút
      // vừa bấm — cả hai cùng nhãn nên lấy widget cuối cùng dựng ra).
      await tester.tap(find.text(dissolveLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(dissolveLabel).last);
      await tester.pumpAndSettle();

      verify(() => repository.dissolveRoom(_roomId)).called(1);
      expect(find.text('danh-sách-hội-thoại-stub'), findsOneWidget);

      // Toast "Đã giải tán nhóm" tự tắt sau 2 giây — chờ hết để không còn timer
      // treo lúc test kết thúc.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });
  });
}
