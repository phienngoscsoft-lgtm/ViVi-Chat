// Feature 029 — Nguồn sự thật cho cấu hình nhóm.
//
// Ba hành vi quyết định chất lượng màn "Quản lý nhóm": nạp đúng giá trị từ
// server, cập nhật khi có sự kiện realtime, và KHÔNG siết quyền chỉ vì lỗi mạng.
import 'dart:async';

import 'package:chat_frontend/data/models/room_settings.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/room/room_settings_provider.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _FakeRoomRepository extends Mock implements RoomRepository {}

class _FakeCentrifugoService extends Mock implements CentrifugoService {}

const _roomId = 'c_room029';

void main() {
  // mocktail cần một giá trị mẫu cho kiểu không-nullable trước khi `any()` dùng
  // được với nó.
  setUpAll(() => registerFallbackValue(RoomSettings.defaults));

  late _FakeRoomRepository repository;
  late _FakeCentrifugoService centrifugo;
  late StreamController<ChatEvent> events;

  setUp(() {
    repository = _FakeRoomRepository();
    centrifugo = _FakeCentrifugoService();
    events = StreamController<ChatEvent>.broadcast();
    when(
      () => centrifugo.subscribeChannel(any()),
    ).thenAnswer((_) => events.stream);
  });

  tearDown(() => events.close());

  ProviderContainer buildContainer() {
    final container = ProviderContainer(
      overrides: [
        roomRepositoryProvider.overrideWithValue(repository),
        centrifugoServiceProvider.overrideWithValue(centrifugo),
        currentAccountIdProvider.overrideWithValue('u_me'),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('Nạp lần đầu → thay bộ mặc định bằng giá trị thật từ server', () async {
    // given
    const stored = RoomSettings(
      allowMemberEditProfile: true,
      allowMemberPin: false,
      allowMemberCreateNote: true,
      allowMemberCreatePoll: false,
      allowMemberSendMessage: false,
      highlightAdminMessages: false,
      allowNewMemberReadHistory: false,
      requireMemberApproval: false,
    );
    when(
      () => repository.getRoomSettings(_roomId),
    ).thenAnswer((_) async => stored);
    final container = buildContainer();

    // when — giá trị đầu tiên là mặc định để giao diện không nhấp nháy
    expect(
      container.read(roomSettingsProvider(_roomId)),
      RoomSettings.defaults,
    );
    await Future<void>.delayed(Duration.zero);

    // then
    expect(container.read(roomSettingsProvider(_roomId)), stored);
  });

  test(
    'Sự kiện realtime room.settings.updated → áp nguyên khối cấu hình mới',
    () async {
      when(
        () => repository.getRoomSettings(_roomId),
      ).thenAnswer((_) async => RoomSettings.defaults);
      final container = buildContainer();
      container.read(roomSettingsProvider(_roomId));
      await Future<void>.delayed(Duration.zero);

      // when — trưởng nhóm ở thiết bị khác khoá nhóm
      events.add(
        RoomSettingsUpdatedEvent(
          conversationId: _roomId,
          settings: RoomSettings.defaults.copyWith(
            allowMemberSendMessage: false,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      // then
      expect(
        container.read(roomSettingsProvider(_roomId)).allowMemberSendMessage,
        isFalse,
      );
    },
  );

  test(
    'Sự kiện của nhóm KHÁC → không đụng tới cấu hình của nhóm này',
    () async {
      when(
        () => repository.getRoomSettings(_roomId),
      ).thenAnswer((_) async => RoomSettings.defaults);
      final container = buildContainer();
      container.read(roomSettingsProvider(_roomId));
      await Future<void>.delayed(Duration.zero);

      events.add(
        RoomSettingsUpdatedEvent(
          conversationId: 'c_nhomkhac',
          settings: RoomSettings.defaults.copyWith(
            allowMemberSendMessage: false,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(roomSettingsProvider(_roomId)).allowMemberSendMessage,
        isTrue,
      );
    },
  );

  group('Kết nối realtime gián đoạn', () {
    final editableByMembers = RoomSettings.defaults.copyWith(
      allowMemberEditProfile: true,
    );

    test(
      'Kết nối lại mà KHÔNG bù được sự kiện đã lỡ → hỏi lại server',
      () async {
        // given — lúc mở nhóm, thành viên còn được đổi tên & ảnh nhóm
        when(
          () => repository.getRoomSettings(_roomId),
        ).thenAnswer((_) async => editableByMembers);
        final container = buildContainer();
        container.read(roomSettingsProvider(_roomId));
        await Future<void>.delayed(Duration.zero);

        // when — trưởng nhóm tắt cờ trong lúc máy này mất mạng quá lâu
        when(
          () => repository.getRoomSettings(_roomId),
        ).thenAnswer((_) async => RoomSettings.defaults);
        events.add(
          const ChatSubscriptionRecoveredEvent(
            channel: 'chat:room:$_roomId',
            recovered: false,
          ),
        );
        await Future<void>.delayed(Duration.zero);

        // then
        expect(
          container.read(roomSettingsProvider(_roomId)).allowMemberEditProfile,
          isFalse,
        );
      },
    );

    test('Kết nối lại và bù đủ sự kiện đã lỡ → không gọi lại server', () async {
      when(
        () => repository.getRoomSettings(_roomId),
      ).thenAnswer((_) async => RoomSettings.defaults);
      final container = buildContainer();
      container.read(roomSettingsProvider(_roomId));
      await Future<void>.delayed(Duration.zero);

      events.add(
        const ChatSubscriptionRecoveredEvent(
          channel: 'chat:room:$_roomId',
          recovered: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      verify(() => repository.getRoomSettings(_roomId)).called(1);
    });
  });

  group('Đổi tài khoản trên cùng phiên chạy app', () {
    test(
      'Đăng nhập tài khoản khác → nạp lại và nghe trên kết nối realtime mới',
      () async {
        // given — mỗi tài khoản một CentrifugoService riêng, như ở app thật
        final account = StateProvider<String?>((_) => 'u_admin');
        final previousEvents = StreamController<ChatEvent>.broadcast();
        addTearDown(previousEvents.close);
        final previousService = _FakeCentrifugoService();
        when(
          () => previousService.subscribeChannel(any()),
        ).thenAnswer((_) => previousEvents.stream);
        when(() => repository.getRoomSettings(_roomId)).thenAnswer(
          (_) async =>
              RoomSettings.defaults.copyWith(allowMemberEditProfile: true),
        );
        final container = ProviderContainer(
          overrides: [
            roomRepositoryProvider.overrideWithValue(repository),
            currentAccountIdProvider.overrideWith((ref) => ref.watch(account)),
            centrifugoServiceProvider.overrideWith(
              (ref) => ref.watch(currentAccountIdProvider) == 'u_admin'
                  ? previousService
                  : centrifugo,
            ),
          ],
        );
        addTearDown(container.dispose);
        final subscription = container.listen(
          roomSettingsProvider(_roomId),
          (previous, next) {},
        );
        addTearDown(subscription.close);
        await Future<void>.delayed(Duration.zero);

        // when — đăng xuất rồi vào bằng tài khoản thành viên
        container.read(account.notifier).state = 'u_member';
        await Future<void>.delayed(Duration.zero);
        events.add(
          RoomSettingsUpdatedEvent(
            conversationId: _roomId,
            settings: RoomSettings.defaults,
          ),
        );
        await Future<void>.delayed(Duration.zero);

        // then — sự kiện trên kết nối của tài khoản mới phải tới được
        expect(
          container.read(roomSettingsProvider(_roomId)).allowMemberEditProfile,
          isFalse,
        );
        verify(() => centrifugo.subscribeChannel('chat:room:$_roomId'));
      },
    );

    test('Chưa đăng nhập → không nạp, không subscribe kênh nhóm', () async {
      final container = ProviderContainer(
        overrides: [
          roomRepositoryProvider.overrideWithValue(repository),
          centrifugoServiceProvider.overrideWithValue(centrifugo),
          currentAccountIdProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final settings = container.read(roomSettingsProvider(_roomId));
      await Future<void>.delayed(Duration.zero);

      expect(settings, RoomSettings.defaults);
      verifyNever(() => repository.getRoomSettings(any()));
      verifyNever(() => centrifugo.subscribeChannel(any()));
    });
  });

  test('Lỗi mạng khi nạp → giữ bộ mặc định, không tự khoá nhóm', () async {
    when(
      () => repository.getRoomSettings(_roomId),
    ).thenThrow(Exception('mất mạng'));
    final container = buildContainer();

    container.read(roomSettingsProvider(_roomId));
    await Future<void>.delayed(Duration.zero);

    expect(
      container.read(roomSettingsProvider(_roomId)),
      RoomSettings.defaults,
    );
  });

  test('Ghi thất bại → trả về giá trị cũ và ném lại lỗi cho lớp gọi', () async {
    when(
      () => repository.getRoomSettings(_roomId),
    ).thenAnswer((_) async => RoomSettings.defaults);
    when(
      () => repository.updateRoomSettings(_roomId, any()),
    ).thenThrow(Exception('server từ chối'));
    final container = buildContainer();
    final notifier = container.read(roomSettingsProvider(_roomId).notifier);
    await Future<void>.delayed(Duration.zero);

    await expectLater(
      notifier.save(RoomSettings.defaults.copyWith(allowMemberPin: false)),
      throwsException,
    );

    expect(
      container.read(roomSettingsProvider(_roomId)).allowMemberPin,
      isTrue,
      reason: 'gạt hụt không được để lại trạng thái sai trên giao diện',
    );
  });

  test('Ghi thành công → giữ giá trị server trả về', () async {
    const saved = RoomSettings(
      allowMemberEditProfile: false,
      allowMemberPin: false,
      allowMemberCreateNote: true,
      allowMemberCreatePoll: true,
      allowMemberSendMessage: true,
      highlightAdminMessages: true,
      allowNewMemberReadHistory: true,
      requireMemberApproval: true,
    );
    when(
      () => repository.getRoomSettings(_roomId),
    ).thenAnswer((_) async => RoomSettings.defaults);
    when(
      () => repository.updateRoomSettings(_roomId, any()),
    ).thenAnswer((_) async => saved);
    final container = buildContainer();
    final notifier = container.read(roomSettingsProvider(_roomId).notifier);
    await Future<void>.delayed(Duration.zero);

    await notifier.save(saved);

    expect(container.read(roomSettingsProvider(_roomId)), saved);
  });
}
