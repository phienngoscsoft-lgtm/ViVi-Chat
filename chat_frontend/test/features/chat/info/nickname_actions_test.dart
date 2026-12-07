// Tên gợi nhớ là toàn cục theo người xem (`user_nicknames` khoá theo cặp người,
// không theo hội thoại), nên server áp nó vào MỌI hội thoại có mặt người đó.
// Hai lỗi đã gặp, test này khoá cả hai:
//   1. quên nạp lại danh sách thành viên → khung chat giữ tên cũ trong khi cột
//      danh sách hội thoại đã đổi;
//   2. chỉ nạp lại đúng hội thoại đang mở → đặt tên gợi nhớ ở cuộc trò chuyện
//      riêng thì các NHÓM chung vẫn hiện tên cũ.

import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/info/conversation_info_state.dart';
import 'package:chat_frontend/features/chat/info/nickname_actions.dart';
import 'package:chat_frontend/features/chat/room/room_state.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Nơi người dùng bấm đổi tên gợi nhớ (cuộc trò chuyện riêng).
const _dmId = 'c_dm';

/// Một nhóm chung khác — không phải hội thoại đang thao tác.
const _otherRoomId = 'c_room_khac';
const _targetId = 'u_peer';

class _FakeAuthStorage implements AuthStorage {
  @override
  Future<String?> readUserId() async => 'u_me';
  @override
  String? get currentUserId => 'u_me';

  @override
  bool get isSessionLoaded => true;

  @override
  String? get currentToken => 'tok_test';

  @override
  Future<void> ensureSessionLoaded() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

class _RecordingRepository implements ConversationRepository, RoomRepository {
  final Map<String, int> memberListLoads = {};
  int infoLoads = 0;
  int conversationFetches = 0;
  String? savedNickname;

  @override
  Future<void> updateNickname(
    String conversationId,
    String targetUserId,
    String? nickname,
  ) async {
    savedNickname = nickname;
  }

  @override
  Future<List<RoomMember>> listRoomMembers(String roomId) async {
    memberListLoads[roomId] = (memberListLoads[roomId] ?? 0) + 1;
    return [
      RoomMember(
        userId: _targetId,
        username: _targetId,
        displayName: savedNickname ?? 'Tên thật',
        avatar: null,
        role: 'member',
        joinedAt: DateTime(2026, 8, 9),
      ),
    ];
  }

  @override
  Future<ConversationInfo> getConversationInfo(String conversationId) async {
    infoLoads++;
    return ConversationInfo(
      conversationId: conversationId,
      type: 'room',
      name: 'Nhóm dự án',
      isPinned: false,
      mediaCount: 0,
      fileCount: 0,
      linkCount: 0,
    );
  }

  /// Cache đĩa luôn có sẵn và luôn mang TÊN CŨ — giống hệt máy thật sau khi
  /// người dùng vừa đổi tên gợi nhớ.
  @override
  List<ConversationSummary> getCachedConversationsSync() => [
    _summary('Tên cũ'),
  ];

  /// Bật lên để mô phỏng máy chủ chết / mất mạng ngay sau khi lưu tên.
  bool failSync = false;

  @override
  Future<List<ConversationSummary>> syncConversationsDirect() async {
    conversationFetches++;
    if (failSync) throw Exception('server không trả lời');
    return [_summary(savedNickname ?? 'Tên cũ')];
  }

  ConversationSummary _summary(String peerName) => ConversationSummary(
    conversationId: _dmId,
    peer: UserSummary(
      id: _targetId,
      username: _targetId,
      displayName: peerName,
    ),
    lastMessage: const LastMessagePreview(
      id: 'm1',
      text: 'xin chào',
      ts: 1,
      senderIsMe: false,
    ),
  );

  @override
  Future<Map<String, int>> getUnreadSync() async => const {};

  @override
  Future<void> saveConversations(List<ConversationSummary> items) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

void main() {
  testWidgets(
    'Đổi tên gợi nhớ ở cuộc trò chuyện riêng → nhóm chung cũng nạp lại danh sách thành viên',
    (tester) async {
      // given — khung chat đã tải danh sách thành viên một lần
      final repo = _RecordingRepository();
      late WidgetRef capturedRef;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStorageProvider.overrideWithValue(_FakeAuthStorage()),
            currentAccountIdProvider.overrideWithValue('u_me'),
            conversationRepositoryProvider.overrideWithValue(repo),
            roomRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                ref.watch(roomMembersProvider(_otherRoomId));
                ref.watch(conversationInfoProvider(_dmId));
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(repo.memberListLoads[_otherRoomId], 1);

      // when
      await updateNicknameAndRefresh(
        capturedRef,
        conversationId: _dmId,
        targetUserId: _targetId,
        nickname: 'Sếp',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // then — nguồn tên của khung chat được nạp lại
      expect(
        repo.memberListLoads[_otherRoomId],
        greaterThan(1),
        reason: 'biệt danh là toàn cục — nhóm chung cũng phải nạp lại tên',
      );
      expect(repo.savedNickname, 'Sếp');
    },
  );

  testWidgets(
    'Nhóm đang ĐÓNG lúc đổi tên gợi nhớ → mở lại vẫn tải tên mới, không dùng cache giữ suốt phiên',
    (tester) async {
      // given — mở nhóm một lần rồi đóng. `roomMembersProvider` giữ cache suốt
      // phiên (keepAlive) nên đây chính là lúc tên cũ hay sống sót.
      final repo = _RecordingRepository();
      late WidgetRef panelRef;
      Widget app({required bool roomOpen}) => ProviderScope(
        overrides: [
          authStorageProvider.overrideWithValue(_FakeAuthStorage()),
          currentAccountIdProvider.overrideWithValue('u_me'),
          conversationRepositoryProvider.overrideWithValue(repo),
          roomRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Consumer(
            builder: (context, ref, _) {
              // Panel thông tin của cuộc trò chuyện riêng — nơi bấm đổi tên.
              panelRef = ref;
              if (roomOpen) ref.watch(roomMembersProvider(_otherRoomId));
              return const SizedBox();
            },
          ),
        ),
      );

      await tester.pumpWidget(app(roomOpen: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(repo.memberListLoads[_otherRoomId], 1);

      // when — đóng nhóm, rồi đổi tên gợi nhớ trong cuộc trò chuyện riêng
      await tester.pumpWidget(app(roomOpen: false));
      await tester.pump();
      await updateNicknameAndRefresh(
        panelRef,
        conversationId: _dmId,
        targetUserId: _targetId,
        nickname: 'Sếp',
      );
      await tester.pump();

      // then — mở lại nhóm phải hỏi server lần nữa
      await tester.pumpWidget(app(roomOpen: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        repo.memberListLoads[_otherRoomId],
        greaterThan(1),
        reason:
            'mở lại nhóm mà vẫn dùng cache cũ thì phải tải lại app mới thấy tên mới',
      );
    },
  );

  testWidgets(
    'Đổi tên gợi nhớ → danh sách đổi tên ngay, không chờ máy chủ trả lời',
    (tester) async {
      // given — danh sách đang hiển thị từ cache đĩa (tên cũ)
      final repo = _RecordingRepository();
      late WidgetRef panelRef;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStorageProvider.overrideWithValue(_FakeAuthStorage()),
            currentAccountIdProvider.overrideWithValue('u_me'),
            conversationRepositoryProvider.overrideWithValue(repo),
            roomRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Consumer(
              builder: (context, ref, _) {
                panelRef = ref;
                final list = ref.watch(conversationsProvider).valueOrNull;
                return Text(
                  list?.single.peer?.displayName ?? '',
                  textDirection: TextDirection.ltr,
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // when
      await updateNicknameAndRefresh(
        panelRef,
        conversationId: _dmId,
        targetUserId: _targetId,
        nickname: 'Bố',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // then — tên mới phải hiện ra, không kẹt ở bản cache
      expect(find.text('Bố'), findsOneWidget);
      expect(repo.conversationFetches, greaterThan(0));
    },
  );

  testWidgets(
    'Đồng bộ với máy chủ hụt → danh sách VẪN đổi tên nhờ sửa tại chỗ',
    (tester) async {
      // given — danh sách đang hiển thị tên cũ, và máy chủ sẽ không trả lời
      final repo = _RecordingRepository()..failSync = true;
      late WidgetRef panelRef;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStorageProvider.overrideWithValue(_FakeAuthStorage()),
            currentAccountIdProvider.overrideWithValue('u_me'),
            conversationRepositoryProvider.overrideWithValue(repo),
            roomRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Consumer(
              builder: (context, ref, _) {
                panelRef = ref;
                final list = ref.watch(conversationsProvider).valueOrNull;
                return Text(
                  list?.single.peer?.displayName ?? '',
                  textDirection: TextDirection.ltr,
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // when
      await updateNicknameAndRefresh(
        panelRef,
        conversationId: _dmId,
        targetUserId: _targetId,
        nickname: 'Bố',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // then — đây chính là tình huống đã gặp: server chết ngay sau khi lưu tên
      expect(find.text('Bố'), findsOneWidget);
    },
  );
}
