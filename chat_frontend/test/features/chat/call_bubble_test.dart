import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/call.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_call.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 017 — bubble lịch sử cuộc gọi render theo outcome (FR-007).
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  const completedCall = CallRef(
    callId: 'call_1',
    mediaType: 'audio',
    outcome: 'completed',
    durationSeconds: 272,
    initiatorId: 'u_alice',
  );

  const missedCall = CallRef(
    callId: 'call_2',
    mediaType: 'audio',
    outcome: 'missed',
    initiatorId: 'u_alice',
  );

  testWidgets('cuộc gọi hoàn thành → hiện nhãn server + icon phone thường', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MessageBubbleCall(
          call: completedCall,
          text: 'Cuộc gọi thoại · 4:32',
          isMine: true,
        ),
      ),
    );

    expect(find.text('Cuộc gọi thoại · 4:32'), findsOneWidget);
    expect(find.byIcon(Icons.phone), findsOneWidget);
    expect(find.byIcon(Icons.phone_missed), findsNothing);
  });

  testWidgets('cuộc gọi nhỡ với NGƯỜI NHẬN → icon phone_missed màu đỏ', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MessageBubbleCall(
          call: missedCall,
          text: 'Cuộc gọi thoại nhỡ',
          isMine: false, // mình là người bị gọi nhỡ
        ),
      ),
    );

    expect(find.text('Cuộc gọi thoại nhỡ'), findsOneWidget);
    final icon = tester.widget<Icon>(find.byIcon(Icons.phone_missed));
    expect(icon.color, Colors.red);
  });

  testWidgets('cuộc gọi nhỡ nhưng mình là NGƯỜI GỌI → không tô đỏ', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MessageBubbleCall(
          call: missedCall,
          text: 'Cuộc gọi thoại nhỡ',
          isMine: true, // mình gọi, bên kia không nghe
        ),
      ),
    );

    expect(find.byIcon(Icons.phone_missed), findsNothing);
    expect(find.byIcon(Icons.phone), findsOneWidget);
  });

  testWidgets('cuộc gọi video → icon videocam', (tester) async {
    await tester.pumpWidget(
      wrap(
        const MessageBubbleCall(
          call: CallRef(
            callId: 'call_3',
            mediaType: 'video',
            outcome: 'completed',
            durationSeconds: 60,
            initiatorId: 'u_alice',
          ),
          text: 'Cuộc gọi video · 1:00',
          isMine: true,
        ),
      ),
    );

    expect(find.byIcon(Icons.videocam), findsOneWidget);
  });

  testWidgets('có onCallBack → hiện "Gọi lại" và tap gọi callback', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      wrap(
        MessageBubbleCall(
          call: completedCall,
          text: 'Cuộc gọi thoại · 4:32',
          isMine: true,
          onCallBack: () => tapped = true,
        ),
      ),
    );

    expect(find.text('Gọi lại'), findsOneWidget);
    await tester.tap(find.text('Gọi lại'));
    expect(tapped, true);
  });
}
