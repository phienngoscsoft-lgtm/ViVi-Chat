import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/features/chat/my_documents/my_documents_intro_card.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 030 (FR-022, FR-023) — Thẻ giới thiệu kho cá nhân.
void main() {
  const storeId = 'c_store_01';

  Widget wrap(List<ConversationSummary> conversations) {
    return ProviderScope(
      overrides: [
        conversationsProvider.overrideWith(
          () => _StubConversations(conversations),
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(body: MyDocumentsIntroCard(conversationId: storeId)),
      ),
    );
  }

  testWidgets('Kho chưa ghim → hiện thẻ giới thiệu kèm nút ghim', (
    tester,
  ) async {
    await tester.pumpWidget(wrap([_store(isPinned: false)]));
    await tester.pump();

    expect(find.text('Không gian lưu trữ của riêng bạn'), findsOneWidget);
    expect(find.text('Ghim My Documents'), findsOneWidget);
  });

  // FR-023: thẻ vẫn hiển thị khi kho đã có nội dung — tần suất mở kho thấp nên
  // mỗi lần vào lại là một lần nhắc công dụng.
  testWidgets('Kho đã ghim → vẫn hiện thẻ, nhưng ẩn nút ghim', (tester) async {
    await tester.pumpWidget(wrap([_store(isPinned: true)]));
    await tester.pump();

    expect(find.text('Không gian lưu trữ của riêng bạn'), findsOneWidget);
    expect(find.text('Ghim My Documents'), findsNothing);
  });

  testWidgets('Kho chưa có trong danh sách → vẫn hiện nút ghim', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const []));
    await tester.pump();

    expect(find.text('Ghim My Documents'), findsOneWidget);
  });
}

ConversationSummary _store({required bool isPinned}) => ConversationSummary(
  conversationId: 'c_store_01',
  type: 'self',
  lastMessage: const LastMessagePreview(
    id: '',
    text: '',
    contentType: 'text',
    ts: 0,
    senderIsMe: true,
  ),
  isPinned: isPinned,
);

class _StubConversations extends ConversationsNotifier {
  _StubConversations(this._items);

  final List<ConversationSummary> _items;

  @override
  Future<List<ConversationSummary>> build() async => _items;
}
