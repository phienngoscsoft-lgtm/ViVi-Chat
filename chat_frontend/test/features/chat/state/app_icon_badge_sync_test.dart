// Số tin chưa đọc trên icon app / dock / taskbar phải đi theo tổng trong app —
// kể cả lúc cửa sổ đang ẩn và Flutter không vẽ frame nào.

import 'dart:async';

import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/state/app_icon_badge_sync.dart';
import 'package:chat_frontend/features/chat/state/conversation_ui_state.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/features/profile/profile_state.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/notification_service.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ghi lại từng lần đặt số thay vì gọi xuống plugin native.
class _RecordingNotificationService implements NotificationService {
  final List<int> badgeCounts = [];

  @override
  Future<void> updateAppBadge(int count) async {
    badgeCounts.add(count);
  }

  @override
  Future<void> cancelNotification(String chatId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

class _FakeConversationRepository implements ConversationRepository {
  _FakeConversationRepository(this._serverList);

  final Future<List<ConversationSummary>> _serverList;

  // Cache trống để danh sách đi qua trạng thái "đang nạp" như lần mở app đầu.
  @override
  List<ConversationSummary> getCachedConversationsSync() => const [];

  @override
  Future<List<ConversationSummary>> syncConversationsDirect() => _serverList;

  // Máy chủ không báo gì khác: số chưa đọc của từng hội thoại giữ nguyên.
  @override
  Future<Map<String, int>> getUnreadSync() async => const {};

  @override
  Future<void> saveConversations(List<ConversationSummary> items) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

const String _bobId = 'u_bob';

ConversationSummary _dmWithBob({required int unreadCount}) =>
    ConversationSummary(
      conversationId: 'c_bob',
      peer: const UserSummary(id: _bobId, username: 'bob', displayName: 'Bob'),
      lastMessage: const LastMessagePreview(
        id: 'm_1',
        text: 'xin chào',
        ts: 1,
        senderIsMe: false,
      ),
      unreadCount: unreadCount,
    );

/// Đứng thay widget gốc của app: chỉ giữ cho bộ đồng bộ sống.
class _BadgeSyncHost extends ConsumerWidget {
  const _BadgeSyncHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appIconBadgeSyncProvider);
    return const SizedBox.shrink();
  }
}

void main() {
  late _RecordingNotificationService notificationService;

  setUp(() {
    notificationService = _RecordingNotificationService();
    SharedPreferences.setMockInitialValues({});
  });

  Future<ProviderContainer> pumpSignedInApp(
    WidgetTester tester, {
    required Future<List<ConversationSummary>> serverList,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          myUserIdProvider.overrideWith((ref) async => 'u_me'),
          currentAccountIdProvider.overrideWithValue('u_me'),
          sessionServicesAllowedProvider.overrideWith((ref) => true),
          conversationRepositoryProvider.overrideWithValue(
            _FakeConversationRepository(serverList),
          ),
          notificationServiceProvider.overrideWithValue(notificationService),
        ],
        child: const _BadgeSyncHost(),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(_BadgeSyncHost)),
    );
  }

  /// Đưa app vào trạng thái cửa sổ bị ẩn: Flutter ngừng vẽ frame.
  void hideWindow(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    expect(
      SchedulerBinding.instance.framesEnabled,
      isFalse,
      reason: 'Tiền đề của test: cửa sổ ẩn thì không còn frame nào được vẽ',
    );
  }

  void sendToBackgroundAndBack(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  group('Đã đăng nhập', () {
    testWidgets('Danh sách nạp xong → đặt số bằng tổng tin chưa đọc', (
      tester,
    ) async {
      await pumpSignedInApp(
        tester,
        serverList: Future.value([_dmWithBob(unreadCount: 2)]),
      );

      expect(notificationService.badgeCounts, [2]);
    });

    testWidgets(
      'Cửa sổ đang ẩn (không vẽ frame) mà có tin mới → số vẫn tăng theo',
      (tester) async {
        // given — đang hiện 2, rồi cửa sổ bị thu nhỏ / ẩn xuống khay
        final container = await pumpSignedInApp(
          tester,
          serverList: Future.value([_dmWithBob(unreadCount: 2)]),
        );
        hideWindow(tester);

        // when — tin mới tới qua realtime; KHÔNG pump frame nào
        container
            .read(conversationUiProvider.notifier)
            .incrementUnread(_bobId, initialCount: 2);
        await tester.idle();

        // then
        expect(notificationService.badgeCounts.last, 3);
      },
    );

    testWidgets('Cửa sổ đang ẩn mà hội thoại được đọc ở máy khác → số về 0', (
      tester,
    ) async {
      final container = await pumpSignedInApp(
        tester,
        serverList: Future.value([_dmWithBob(unreadCount: 2)]),
      );
      hideWindow(tester);

      container.read(conversationUiProvider.notifier).markReadLocally(_bobId);
      await tester.idle();

      expect(notificationService.badgeCounts.last, 0);
    });

    testWidgets(
      'Danh sách còn đang nạp → KHÔNG đụng vào số đang có trên icon',
      (tester) async {
        // given — push đã đặt số lên icon khi app còn tắt; app vừa mở, chưa có
        // dữ liệu để biết tổng thật
        final serverList = Completer<List<ConversationSummary>>();
        await pumpSignedInApp(tester, serverList: serverList.future);

        expect(
          notificationService.badgeCounts,
          isEmpty,
          reason: 'Tổng lúc chưa nạp là 0 giả — đặt lên sẽ xoá mất số đúng',
        );

        // when — máy chủ trả danh sách
        serverList.complete([_dmWithBob(unreadCount: 4)]);
        await tester.pump();

        // then
        expect(notificationService.badgeCounts, [4]);
      },
    );

    testWidgets('Trạng thái đổi nhưng tổng giữ nguyên → không đặt lại số', (
      tester,
    ) async {
      final container = await pumpSignedInApp(
        tester,
        serverList: Future.value([_dmWithBob(unreadCount: 2)]),
      );

      // Đổi tab không làm đổi tổng chưa đọc.
      container
          .read(conversationUiProvider.notifier)
          .setTab(ConversationTab.khac);
      await tester.idle();

      expect(notificationService.badgeCounts, [2]);
    });

    testWidgets(
      'App quay lại tiền cảnh rồi đồng bộ lại danh sách → đặt lại số dù tổng không đổi (push có thể đã đổi số lúc app ở nền)',
      (tester) async {
        // given — đang hiện 2; app xuống nền rồi quay lại
        final container = await pumpSignedInApp(
          tester,
          serverList: Future.value([_dmWithBob(unreadCount: 2)]),
        );
        sendToBackgroundAndBack(tester);
        await tester.idle();

        // when — lượt đối chiếu với máy chủ sau khi quay lại, tổng vẫn là 2
        await container.read(conversationsProvider.notifier).syncUnreadCounts();
        await tester.idle();

        // then
        expect(notificationService.badgeCounts, [2, 2]);
      },
    );

    testWidgets(
      'App quay lại tiền cảnh nhưng chưa đồng bộ lại được → KHÔNG đè số cũ của app lên số push vừa đặt',
      (tester) async {
        await pumpSignedInApp(
          tester,
          serverList: Future.value([_dmWithBob(unreadCount: 2)]),
        );

        sendToBackgroundAndBack(tester);
        await tester.idle();

        expect(notificationService.badgeCounts, [2]);
      },
    );
  });

  group('Không có phiên đăng nhập', () {
    Future<void> pumpSignedOutApp(
      WidgetTester tester, {
      required Future<String?> storedUserId,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            myUserIdProvider.overrideWith((ref) => storedUserId),
            sessionServicesAllowedProvider.overrideWith((ref) => false),
            notificationServiceProvider.overrideWithValue(notificationService),
          ],
          child: const _BadgeSyncHost(),
        ),
      );
      await tester.pump();
    }

    testWidgets('Đã đăng xuất → gỡ số của tài khoản cũ', (tester) async {
      await pumpSignedOutApp(tester, storedUserId: Future.value(null));

      expect(notificationService.badgeCounts, [0]);
    });

    testWidgets('Còn đang đọc phiên lúc khởi động → chưa đụng vào số', (
      tester,
    ) async {
      await pumpSignedOutApp(tester, storedUserId: Completer<String?>().future);

      expect(notificationService.badgeCounts, isEmpty);
    });
  });
}
