import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/info/widgets/info_quick_actions.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fake repository đếm số lần gọi API pin/mute — dùng để chứng minh nút bị làm
/// mờ KHÔNG phát request (nếu phát thì backend trả 403 vì hội thoại chưa có).
class _FakeConversationRepository implements ConversationRepository {
  int pinCalls = 0;
  int muteCalls = 0;

  @override
  Future<void> pinConversation(String conversationId, bool pinned) async {
    pinCalls++;
  }

  @override
  Future<void> muteConversation(
    String conversationId,
    int? durationMinutes,
  ) async {
    muteCalls++;
  }

  // Đường build + persist của conversationsProvider — no-op để notifier dựng
  // và cập nhật optimistic được mà không cần local DB.
  @override
  List<ConversationSummary> getCachedConversationsSync() => const [];

  @override
  Future<List<ConversationSummary>> syncConversationsDirect() async => const [];

  @override
  Future<void> saveConversations(List<ConversationSummary> items) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// [conversationId] quyết định hội thoại đã tồn tại phía server hay chưa:
/// "c_…" = đã có; "u_a_u_b" (dm-key tổng hợp) = DM chưa từng nhắn tin.
ConversationInfo _dmInfo({required String conversationId}) => ConversationInfo(
  conversationId: conversationId,
  type: 'dm',
  peer: const UserSummary(
    id: 'u_peer',
    username: 'peer',
    displayName: 'Ngô Quốc Đạt',
  ),
  isPinned: false,
  mediaCount: 0,
  fileCount: 0,
  linkCount: 0,
);

Widget _wrap(ConversationInfo info, _FakeConversationRepository repo) {
  return ProviderScope(
    overrides: [conversationRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(body: InfoQuickActions(info: info)),
    ),
  );
}

const _needFirstMessage = 'Hãy gửi tin nhắn đầu tiên để dùng tính năng này';

/// AppToast tự ẩn sau 2s bằng `Future.delayed`, và conversationsProvider có
/// debounce 500ms khi persist — chạy hết để test không rơi vào
/// "A Timer is still pending".
Future<void> _drainPendingTimers(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  group('InfoQuickActions — DM chưa có hội thoại phía server', () {
    testWidgets('Bấm "Ghim hội thoại" → hiện hướng dẫn, không gọi API pin', (
      tester,
    ) async {
      // given — mở chat từ danh thiếp: id là dm-key tổng hợp, chưa có
      // conversation nên không có hàng conversation_members để ghi pinned_at
      final repo = _FakeConversationRepository();
      await tester.pumpWidget(
        _wrap(_dmInfo(conversationId: 'u_me_u_peer'), repo),
      );

      // when
      await tester.tap(find.byIcon(Icons.push_pin_outlined));
      await tester.pump();

      // then
      expect(find.text(_needFirstMessage), findsOneWidget);
      expect(repo.pinCalls, 0, reason: 'không được phát PUT /pin → tránh 403');
      await _drainPendingTimers(tester);
    });

    testWidgets(
      'Bấm "Tắt thông báo" → hiện hướng dẫn, không mở sheet chọn thời lượng',
      (tester) async {
        final repo = _FakeConversationRepository();
        await tester.pumpWidget(
          _wrap(_dmInfo(conversationId: 'u_me_u_peer'), repo),
        );

        await tester.tap(find.byIcon(Icons.notifications_none_outlined));
        await tester.pumpAndSettle();

        expect(find.text(_needFirstMessage), findsOneWidget);
        expect(repo.muteCalls, 0);
        await _drainPendingTimers(tester);
      },
    );

    testWidgets('Nhãn 2 nút bị làm mờ, "Tạo nhóm" giữ nguyên', (tester) async {
      await tester.pumpWidget(
        _wrap(
          _dmInfo(conversationId: 'u_me_u_peer'),
          _FakeConversationRepository(),
        ),
      );

      Color labelColor(String label) =>
          tester.widget<Text>(find.text(label)).style!.color!;

      // Ghim / Tắt thông báo mờ (textSecondary) — Tạo nhóm vẫn textPrimary.
      expect(labelColor('Ghim hội thoại'), isNot(labelColor('Tạo nhóm')));
      expect(labelColor('Tắt thông báo'), isNot(labelColor('Tạo nhóm')));
    });
  });

  group('InfoQuickActions — DM đã có hội thoại', () {
    testWidgets('Bấm "Ghim hội thoại" → gọi API pin bình thường', (
      tester,
    ) async {
      final repo = _FakeConversationRepository();
      await tester.pumpWidget(
        _wrap(_dmInfo(conversationId: 'c_01HCONV'), repo),
      );

      await tester.tap(find.byIcon(Icons.push_pin_outlined));
      await tester.pump();

      expect(repo.pinCalls, 1);
      expect(find.text(_needFirstMessage), findsNothing);
      await _drainPendingTimers(tester);
    });
  });
}
