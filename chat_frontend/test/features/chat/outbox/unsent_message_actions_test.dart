import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/outbox/unsent_message_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

ChatMessage _message(MessageStatus status) => ChatMessage(
  id: 'c_1',
  clientMessageId: 'c_1',
  from: 'u_me',
  to: 'u_peer',
  text: 'xin chào',
  ts: 1,
  status: status,
);

Future<void> _openSheet(
  WidgetTester tester, {
  required ChatMessage message,
  String? reason,
  VoidCallback? onRetry,
  VoidCallback? onDiscard,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showUnsentMessageActions(
              context,
              message: message,
              reason: reason,
              onRetry: onRetry ?? () {},
              onDiscard: onDiscard ?? () {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('showUnsentMessageActions', () {
    testWidgets('Tin gửi lỗi: hiện lý do, Gửi lại và Xoá (FR-014)', (
      tester,
    ) async {
      var retried = false;
      await _openSheet(
        tester,
        message: _message(MessageStatus.failed),
        reason: 'Bạn không còn là thành viên nhóm',
        onRetry: () => retried = true,
      );

      expect(find.text('Bạn không còn là thành viên nhóm'), findsOneWidget);
      expect(find.text('Xoá'), findsOneWidget);

      await tester.tap(find.text('Gửi lại'));
      await tester.pumpAndSettle();

      expect(retried, isTrue);
      expect(find.text('Gửi lại'), findsNothing, reason: 'sheet đã đóng');
    });

    testWidgets('Tin đang gửi: chỉ có Huỷ gửi (FR-017)', (tester) async {
      var discarded = false;
      await _openSheet(
        tester,
        message: _message(MessageStatus.sending),
        onDiscard: () => discarded = true,
      );

      expect(find.text('Gửi lại'), findsNothing);

      await tester.tap(find.text('Huỷ gửi'));
      await tester.pumpAndSettle();

      expect(discarded, isTrue);
    });
  });
}
