import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_presence.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/presence_repository.dart';
import 'package:chat_frontend/features/chat/emoji/chomp_emoticon.dart';
import 'package:chat_frontend/features/chat/state/user_presence_state.dart';
import 'package:chat_frontend/features/chat/widgets/conversation_tile.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubPresenceRepository implements PresenceRepository {
  @override
  Future<PresenceSnapshot> fetchPresence(List<String> userIds) async =>
      PresenceSnapshot(
        presenceByUserId: const <String, UserPresence>{},
        serverTime: DateTime.now().toUtc(),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('ConversationTile — dòng xem trước tin cuối', () {
    Future<void> pumpTileWithLastMessage(
      WidgetTester tester, {
      required String lastMessageText,
      bool senderIsMe = false,
    }) async {
      final conversation = ConversationSummary(
        conversationId: 'c_1',
        peer: const UserSummary(id: 'u_an', username: 'an', displayName: 'An'),
        lastMessage: LastMessagePreview(
          id: 'm_1',
          text: lastMessageText,
          ts: 1751932800000,
          senderIsMe: senderIsMe,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userPresenceProvider.overrideWith(
              (ref) => UserPresenceNotifier(
                repository: _StubPresenceRepository(),
                listenToAppLifecycle: false,
              ),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: ConversationTile(
                conversation: conversation,
                pinned: false,
                selected: false,
                onTap: () {},
                onTogglePin: () {},
                onMarkRead: () {},
                onMarkUnread: () {},
                onToggleMoveToKhac: () {},
                onMute: (_) {},
                onDelete: () {},
                onHide: () {},
                onClearHistory: () {},
                onAssignTag: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('Tin cuối có `:v` → vẽ biểu tượng như trong bong bóng chat', (
      tester,
    ) async {
      await pumpTileWithLastMessage(tester, lastMessageText: 'haha :v');

      expect(find.byType(ChompEmoticon), findsOneWidget);
      // Chữ `:v` duy nhất còn lại là lớp chữ trong suốt bên trong biểu tượng
      // (để bôi đen copy ra `:v`) — dòng xem trước không còn lộ chữ `:v`.
      final previewLine = tester.widget<RichText>(
        find.textContaining('haha', findRichText: true),
      );
      expect(previewLine.text.toPlainText(), isNot(contains(':v')));
    });

    testWidgets('Tin cuối của mình chỉ có `:v` → "Bạn: " + biểu tượng', (
      tester,
    ) async {
      await pumpTileWithLastMessage(
        tester,
        lastMessageText: ':v',
        senderIsMe: true,
      );

      expect(find.byType(ChompEmoticon), findsOneWidget);
      expect(find.textContaining('Bạn:', findRichText: true), findsOneWidget);
    });

    testWidgets('`abc:v` dính liền chữ → giữ nguyên chữ, không vẽ biểu tượng', (
      tester,
    ) async {
      await pumpTileWithLastMessage(tester, lastMessageText: 'abc:v');

      expect(find.byType(ChompEmoticon), findsNothing);
      expect(find.textContaining('abc:v', findRichText: true), findsOneWidget);
    });
  });
}
