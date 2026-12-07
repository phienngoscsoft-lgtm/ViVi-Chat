import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/features/chat/info/conversation_info_state.dart';
import 'package:chat_frontend/features/chat/info/widgets/clear_chat_history_tile.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _conversationId = 'c_1';
const _clearedToast = 'Đã xóa lịch sử trò chuyện';
const _failedToastPrefix = 'Không thể xóa lịch sử trò chuyện';

/// Server giả: giữ số ảnh của hội thoại, xoá lịch sử thành công thì về 0.
class _FakeConversationRepository implements ConversationRepository {
  bool failClearHistory = false;
  int serverMediaCount = 3;
  int conversationListSyncs = 0;

  @override
  Future<void> clearConversationHistory({
    required String conversationId,
    required String chatCacheId,
  }) async {
    if (failClearHistory) throw Exception('mạng lỗi');
    serverMediaCount = 0;
  }

  @override
  Future<ConversationInfo?> getCachedConversationInfo(
    String conversationId,
  ) async => null;

  @override
  Future<ConversationInfo> getConversationInfo(String conversationId) async =>
      ConversationInfo(
        conversationId: conversationId,
        type: 'room',
        isPinned: false,
        mediaCount: serverMediaCount,
        fileCount: 0,
        linkCount: 0,
      );

  // Đường build + persist của conversationsProvider.
  @override
  List<ConversationSummary> getCachedConversationsSync() => const [];

  @override
  Future<List<ConversationSummary>> syncConversationsDirect() async {
    conversationListSyncs++;
    return const [];
  }

  @override
  Future<void> saveConversations(List<ConversationSummary> items) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// Panel tối giản: dòng số đếm ảnh (đọc từ cùng provider panel thật dùng) +
/// hàng "Xóa lịch sử trò chuyện".
Widget _panel(ProviderContainer container) => UncontrolledProviderScope(
  container: container,
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(
      body: Column(
        children: [
          Consumer(
            builder: (context, ref, _) {
              final info = ref.watch(conversationInfoProvider(_conversationId));
              return Text('Ảnh/Video: ${info.valueOrNull?.mediaCount ?? '-'}');
            },
          ),
          const ClearChatHistoryTile(
            conversationId: _conversationId,
            chatCacheId: _conversationId,
          ),
        ],
      ),
    ),
  ),
);

({_FakeConversationRepository repo, ProviderContainer container}) _arrange() {
  final repo = _FakeConversationRepository();
  final container = ProviderContainer(
    overrides: [conversationRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);
  return (repo: repo, container: container);
}

Future<void> _confirmClearHistory(WidgetTester tester) async {
  await tester.tap(find.byType(ClearChatHistoryTile));
  await tester.pumpAndSettle();
  await tester.tap(find.text('XÓA LỊCH SỬ'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// AppToast tự ẩn sau 2s bằng `Future.delayed`, và conversationsProvider có
/// debounce 500ms khi persist — chạy hết để test không rơi vào
/// "A Timer is still pending".
Future<void> _drainPendingTimers(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  group('ClearChatHistoryTile — server xoá thành công', () {
    testWidgets('Số đếm ảnh trên panel về 0 ngay, không chờ realtime', (
      tester,
    ) async {
      // given — panel đang hiện 3 ảnh
      final (:repo, :container) = _arrange();
      await tester.pumpWidget(_panel(container));
      await tester.pumpAndSettle();
      expect(find.text('Ảnh/Video: 3'), findsOneWidget);

      // when
      await _confirmClearHistory(tester);
      await tester.pumpAndSettle();

      // then
      expect(repo.serverMediaCount, 0);
      expect(find.text('Ảnh/Video: 0'), findsOneWidget);
      await _drainPendingTimers(tester);
    });

    testWidgets('Báo "Đã xóa lịch sử trò chuyện"', (tester) async {
      final (repo: _, :container) = _arrange();
      await tester.pumpWidget(_panel(container));
      await tester.pumpAndSettle();

      await _confirmClearHistory(tester);

      expect(find.text(_clearedToast), findsOneWidget);
      await _drainPendingTimers(tester);
    });
  });

  group('ClearChatHistoryTile — server lỗi', () {
    testWidgets('Báo không xoá được, KHÔNG báo đã xoá', (tester) async {
      // given
      final (:repo, :container) = _arrange();
      repo.failClearHistory = true;
      await tester.pumpWidget(_panel(container));
      await tester.pumpAndSettle();

      // when
      await _confirmClearHistory(tester);

      // then
      expect(find.textContaining(_failedToastPrefix), findsOneWidget);
      expect(
        find.text(_clearedToast),
        findsNothing,
        reason: 'báo thành công khi server chưa xoá là nói dối người dùng',
      );
      await _drainPendingTimers(tester);
    });

    testWidgets(
      'Đồng bộ lại danh sách hội thoại để preview vừa xoá lạc quan hiện lại',
      (tester) async {
        // given — danh sách hội thoại đã dựng xong
        final (:repo, :container) = _arrange();
        repo.failClearHistory = true;
        container.read(conversationsProvider);
        await tester.pumpWidget(_panel(container));
        await tester.pumpAndSettle();
        final syncsBefore = repo.conversationListSyncs;

        // when
        await _confirmClearHistory(tester);
        await tester.pumpAndSettle();

        // then
        expect(repo.conversationListSyncs, syncsBefore + 1);
        await _drainPendingTimers(tester);
      },
    );

    testWidgets('Số đếm ảnh trên panel giữ nguyên', (tester) async {
      final (:repo, :container) = _arrange();
      repo.failClearHistory = true;
      await tester.pumpWidget(_panel(container));
      await tester.pumpAndSettle();

      await _confirmClearHistory(tester);
      await tester.pumpAndSettle();

      expect(find.text('Ảnh/Video: 3'), findsOneWidget);
      await _drainPendingTimers(tester);
    });
  });
}
