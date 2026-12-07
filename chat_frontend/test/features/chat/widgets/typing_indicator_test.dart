import 'package:chat_frontend/features/chat/widgets/typing_indicator.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpIndicator(
    WidgetTester tester, {
    required Iterable<String> userIds,
    String Function(String)? displayNameOf,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: TypingIndicator(userIds: userIds, displayNameOf: displayNameOf),
        ),
      ),
    );
    // Pump 1 frame thêm để animation controller start (không assert dot
    // animation cụ thể — chỉ cần render không throw).
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('Empty set → SizedBox.shrink, không text', (tester) async {
    await pumpIndicator(tester, userIds: const <String>{});

    expect(find.byType(SizedBox), findsWidgets);
    expect(find.textContaining('đang soạn tin'), findsNothing);
  });

  testWidgets('1 user → hiển thị "<name> đang soạn tin..." với displayNameOf', (
    tester,
  ) async {
    await pumpIndicator(
      tester,
      userIds: const {'u_alice'},
      displayNameOf: (id) => id == 'u_alice' ? 'Alice' : id,
    );

    expect(find.text('Alice đang soạn tin...'), findsOneWidget);
  });

  testWidgets('1 user, không có displayNameOf → fallback userId', (
    tester,
  ) async {
    await pumpIndicator(tester, userIds: const {'u_bob'});

    expect(find.text('u_bob đang soạn tin...'), findsOneWidget);
  });

  testWidgets('Nhiều user → "<count> người đang soạn tin..."', (tester) async {
    await pumpIndicator(tester, userIds: const {'u1', 'u2', 'u3'});

    expect(find.text('3 người đang soạn tin...'), findsOneWidget);
  });

  // Indicator luôn được gắn sẵn trong màn chat, kể cả khi không ai gõ. Hoạt ảnh
  // chạy lúc đó bắt cả màn vẽ lại ~60 khung/giây khi đứng yên — đo trên Vsmart
  // Live: 184 khung trong 3 giây không làm gì, tốn pin và làm máy ấm.
  group('Hoạt ảnh chỉ chạy khi có người đang gõ', () {
    bool isAnimating() => SchedulerBinding.instance.transientCallbackCount > 0;

    testWidgets('Không ai gõ → không xin vẽ khung hình nào', (tester) async {
      await pumpIndicator(tester, userIds: const <String>{});

      expect(isAnimating(), isFalse);
    });

    testWidgets('Có người bắt đầu gõ → 3 chấm chạy', (tester) async {
      await pumpIndicator(tester, userIds: const <String>{});

      await pumpIndicator(tester, userIds: const {'u_alice'});

      expect(isAnimating(), isTrue);
    });

    testWidgets('Người đó ngừng gõ → hoạt ảnh dừng hẳn', (tester) async {
      await pumpIndicator(tester, userIds: const {'u_alice'});

      await pumpIndicator(tester, userIds: const <String>{});

      expect(isAnimating(), isFalse);
    });
  });
}
