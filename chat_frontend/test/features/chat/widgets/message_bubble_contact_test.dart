import 'package:chat_frontend/data/models/contact_ref.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_contact.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  const charlie = ContactRef(
    userId: 'u_charlie',
    username: 'charlie',
    displayName: 'Charlie',
  );

  testWidgets('Render đầy đủ avatar + displayName + @username + button', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        MessageBubbleContact(
          contact: charlie,
          isMine: false,
          myUserId: 'u_alice',
          onOpenChat: (_) {},
        ),
      ),
    );
    expect(find.text('Charlie'), findsOneWidget);
    expect(find.text('@charlie'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
  });

  testWidgets('Tap "Chat" gọi onOpenChat với đúng userId', (tester) async {
    String? captured;
    await tester.pumpWidget(
      wrap(
        MessageBubbleContact(
          contact: charlie,
          isMine: false,
          myUserId: 'u_alice',
          onOpenChat: (id) => captured = id,
        ),
      ),
    );
    await tester.tap(find.text('Chat'));
    await tester.pump();
    expect(captured, 'u_charlie');
  });

  testWidgets('Card chính mình (contact.userId == myUserId) → snackbar, '
      'không fire callback', (tester) async {
    String? captured;
    await tester.pumpWidget(
      wrap(
        MessageBubbleContact(
          contact: charlie,
          isMine: false,
          myUserId: 'u_charlie', // myUserId trùng contact.userId
          onOpenChat: (id) => captured = id,
        ),
      ),
    );
    await tester.tap(find.text('Chat'));
    await tester.pump();
    expect(captured, isNull);
    expect(find.text('Đây là chính bạn'), findsOneWidget);
    // Let the toast dismiss timer finish
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('onOpenChat=null → nút Chat disable (InkWell.onTap null)', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MessageBubbleContact(
          contact: charlie,
          isMine: false,
          myUserId: 'u_alice',
          onOpenChat: null,
        ),
      ),
    );
    final inkWell = tester.widget<InkWell>(
      find.ancestor(of: find.text('Chat'), matching: find.byType(InkWell)),
    );
    expect(inkWell.onTap, isNull);
  });
}
