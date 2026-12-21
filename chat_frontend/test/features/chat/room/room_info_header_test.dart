// Feature 029 (FR-009) — Lối vào đổi tên & ảnh nhóm ở đầu panel Thông tin.
//
// Khách báo: nhóm đã bật "Thay đổi tên & ảnh đại diện của nhóm" mà thành viên
// thường vẫn không có mục đổi ảnh. Backend cho phép từ lâu; giao diện thì chỉ
// hỏi "có phải quản trị viên không" và không hề đọc cờ. Test ở đây khoá đúng
// quy tắc: quản trị viên luôn thấy, thành viên thường thấy khi và chỉ khi cờ bật.
import 'dart:async';

import 'package:chat_frontend/data/models/avatar.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/data/models/room_settings.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/room/widgets/room_avatar_modal.dart';
import 'package:chat_frontend/features/chat/room/widgets/group_avatar.dart';
import 'package:chat_frontend/features/chat/room/widgets/room_info_header.dart';
import 'package:chat_frontend/features/chat/widgets/avatar_with_presence.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/features/profile/widgets/viewable_profile_image.dart';
import 'package:mocktail/mocktail.dart';

class _FakeRoomRepository extends Mock implements RoomRepository {}

class _FakeCentrifugoService extends Mock implements CentrifugoService {}

const _roomId = 'c_room029';
const _changePhotoTooltip = 'Đổi ảnh nhóm';
const _renameTooltip = 'Đổi tên nhóm';

final _memberMayEditProfile = RoomSettings.defaults.copyWith(
  allowMemberEditProfile: true,
);

ConversationInfo _roomInfo({required bool amIAdmin, Avatar? avatar}) =>
    ConversationInfo(
      conversationId: _roomId,
      type: 'room',
      name: 'Kế toán dịch vụ',
      avatar: avatar,
      myRole: amIAdmin ? 'admin' : 'member',
      isPinned: false,
      mediaCount: 0,
      fileCount: 0,
      linkCount: 0,
    );

void main() {
  late _FakeRoomRepository repository;
  late _FakeCentrifugoService centrifugo;
  late StreamController<ChatEvent> roomEvents;

  setUp(() {
    repository = _FakeRoomRepository();
    centrifugo = _FakeCentrifugoService();
    roomEvents = StreamController<ChatEvent>.broadcast();
    when(
      () => centrifugo.subscribeChannel(any()),
    ).thenAnswer((_) => roomEvents.stream);
  });

  tearDown(() => roomEvents.close());

  Future<void> pumpHeader(
    WidgetTester tester, {
    required bool amIAdmin,
    required RoomSettings settings,
    Avatar? avatar,
  }) async {
    when(
      () => repository.getRoomSettings(_roomId),
    ).thenAnswer((_) async => settings);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomRepositoryProvider.overrideWithValue(repository),
          centrifugoServiceProvider.overrideWithValue(centrifugo),
          currentAccountIdProvider.overrideWithValue('u_me'),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: RoomInfoHeader(
              info: _roomInfo(amIAdmin: amIAdmin, avatar: avatar),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Ai thấy lối vào đổi tên & ảnh nhóm', () {
    testWidgets('Quản trị viên, cờ tắt → vẫn thấy nút đổi ảnh và đổi tên', (
      tester,
    ) async {
      await pumpHeader(tester, amIAdmin: true, settings: RoomSettings.defaults);

      expect(find.byTooltip(_changePhotoTooltip), findsOneWidget);
      expect(find.byTooltip(_renameTooltip), findsOneWidget);
    });

    testWidgets('Thành viên thường, cờ bật → thấy nút đổi ảnh và đổi tên', (
      tester,
    ) async {
      await pumpHeader(
        tester,
        amIAdmin: false,
        settings: _memberMayEditProfile,
      );

      expect(find.byTooltip(_changePhotoTooltip), findsOneWidget);
      expect(find.byTooltip(_renameTooltip), findsOneWidget);
    });

    testWidgets('Thành viên thường, cờ tắt → không thấy nút nào', (
      tester,
    ) async {
      await pumpHeader(
        tester,
        amIAdmin: false,
        settings: RoomSettings.defaults,
      );

      expect(find.byTooltip(_changePhotoTooltip), findsNothing);
      expect(find.byTooltip(_renameTooltip), findsNothing);
    });

    testWidgets(
      'Trưởng nhóm bật cờ lúc thành viên đang mở panel → nút hiện ngay',
      (tester) async {
        // given — thành viên đang xem panel của nhóm chưa mở quyền
        await pumpHeader(
          tester,
          amIAdmin: false,
          settings: RoomSettings.defaults,
        );
        expect(find.byTooltip(_changePhotoTooltip), findsNothing);

        // when — sự kiện realtime báo cấu hình nhóm vừa đổi
        roomEvents.add(
          RoomSettingsUpdatedEvent(
            conversationId: _roomId,
            settings: _memberMayEditProfile,
          ),
        );
        await tester.pumpAndSettle();

        // then
        expect(find.byTooltip(_changePhotoTooltip), findsOneWidget);
        expect(find.byTooltip(_renameTooltip), findsOneWidget);
      },
    );
  });

  group('Thành viên thường đổi ảnh nhóm', () {
    testWidgets('Bấm nút máy ảnh → mở hộp thoại đổi ảnh nhóm', (tester) async {
      // given — thông tin nhóm chưa về, đủ để hộp thoại dựng lên ở trạng thái
      // đang tải mà không cần giả cả luồng chọn ảnh
      when(
        () => repository.getRoom(_roomId),
      ).thenAnswer((_) => Completer<Room>().future);
      await pumpHeader(
        tester,
        amIAdmin: false,
        settings: _memberMayEditProfile,
      );

      // when
      await tester.tap(find.byTooltip(_changePhotoTooltip));
      await tester.pump();

      // then
      expect(find.byType(RoomAvatarModal), findsOneWidget);
    });
  });

  group('Bấm ảnh đại diện nhóm → xem to', () {
    testWidgets('Nhóm đã đặt ảnh → bấm ảnh mở trình xem ảnh', (tester) async {
      await pumpHeader(
        tester,
        amIAdmin: false,
        settings: RoomSettings.defaults,
        avatar: Avatar.singleUrl(
          'http://localhost:9000/avatars/room/k/512.png',
        ),
      );

      // Kiểu Viber: cả khối ảnh lớn đầu bảng là vùng bấm để xem to.
      await tester.tap(find.byType(ViewableProfileImage));
      // Trình xem là một route mới: một nhịp để đẩy route, một nhịp để dựng.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(MediaViewer), findsOneWidget);
    });

    testWidgets(
      'Nhóm chưa đặt ảnh (ảnh ghép từ thành viên) → bấm không mở gì',
      (tester) async {
        await pumpHeader(
          tester,
          amIAdmin: false,
          settings: RoomSettings.defaults,
        );

        await tester.tap(find.byType(GroupAvatar));
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.byType(MediaViewer), findsNothing);
      },
    );
  });
}
