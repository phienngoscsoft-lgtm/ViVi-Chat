import 'package:chat_frontend/features/chat/widgets/reaction_picker.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_burst.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_quick_action.dart';
import 'package:chat_frontend/features/chat/widgets/reactions_badge.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hiệu ứng pháo hoa khi thả cảm xúc (kiểu Zalo).
void main() {
  const origin = Rect.fromLTWH(100, 100, 24, 24);

  /// Dựng một màn trống, trả context để gọi hàm bắn pháo hoa trực tiếp.
  Future<BuildContext> pumpHost(
    WidgetTester tester, {
    bool disableAnimations = false,
  }) async {
    late BuildContext hostContext;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: disableAnimations),
          child: Builder(
            builder: (context) {
              hostContext = context;
              return const Scaffold();
            },
          ),
        ),
      ),
    );
    return hostContext;
  }

  group('showReactionBurst', () {
    testWidgets('Bắn pháo hoa → hiện trên overlay rồi tự gỡ khi chạy xong', (
      tester,
    ) async {
      // given
      final context = await pumpHost(tester);

      // when
      showReactionBurst(context, globalCenter: origin.center, emoji: '👍');
      await tester.pump();

      // then
      expect(find.byType(ReactionBurst), findsOneWidget);
      await tester.pumpAndSettle();
      expect(
        find.byType(ReactionBurst),
        findsNothing,
        reason: 'entry overlay phải tự gỡ, không để rác chồng lên màn chat',
      );
    });

    testWidgets('Người dùng bật "giảm chuyển động" → không bắn', (
      tester,
    ) async {
      final context = await pumpHost(tester, disableAnimations: true);

      showReactionBurst(context, globalCenter: origin.center, emoji: '👍');
      await tester.pump();

      expect(find.byType(ReactionBurst), findsNothing);
    });

    testWidgets('Hiệu ứng không chặn thao tác chạm vào bên dưới', (
      tester,
    ) async {
      final context = await pumpHost(tester);

      showReactionBurst(context, globalCenter: origin.center, emoji: '❤️');
      await tester.pump();

      expect(
        find.ancestor(
          of: find.byType(ReactionBurst),
          matching: find.byType(IgnorePointer),
        ),
        findsWidgets,
      );
    });
  });

  group('celebrateReactionIfAdded', () {
    testWidgets('Thả cảm xúc khi chưa thả gì → bắn pháo hoa', (tester) async {
      final context = await pumpHost(tester);

      celebrateReactionIfAdded(
        context,
        pickedEmoji: '👍',
        currentEmoji: null,
        origin: origin,
      );
      await tester.pump();

      expect(find.byType(ReactionBurst), findsOneWidget);
    });

    testWidgets('Đổi sang emoji khác → vẫn bắn pháo hoa', (tester) async {
      final context = await pumpHost(tester);

      celebrateReactionIfAdded(
        context,
        pickedEmoji: '❤️',
        currentEmoji: '👍',
        origin: origin,
      );
      await tester.pump();

      expect(find.byType(ReactionBurst), findsOneWidget);
    });

    testWidgets('Chạm lại đúng emoji đang thả (= gỡ) → không bắn', (
      tester,
    ) async {
      final context = await pumpHost(tester);

      celebrateReactionIfAdded(
        context,
        pickedEmoji: '👍',
        currentEmoji: '👍',
        origin: origin,
      );
      await tester.pump();

      expect(find.byType(ReactionBurst), findsNothing);
    });

    testWidgets('Không đo được vị trí nút → bỏ qua, không lỗi', (tester) async {
      final context = await pumpHost(tester);

      celebrateReactionIfAdded(
        context,
        pickedEmoji: '👍',
        currentEmoji: null,
        origin: null,
      );
      await tester.pump();

      expect(find.byType(ReactionBurst), findsNothing);
    });
  });

  group('ReactionQuickAction (ô ảnh album / trình xem ảnh)', () {
    Widget wrapQuickAction({
      required String? mySelectedEmoji,
      required ValueChanged<String> onSelect,
    }) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: ReactionQuickAction(
            mySelectedEmoji: mySelectedEmoji,
            onSelect: onSelect,
          ),
        ),
      ),
    );

    testWidgets('Chạm 👍 khi chưa thả → thả 👍 và bắn pháo hoa', (
      tester,
    ) async {
      // given
      String? selected;
      await tester.pumpWidget(
        wrapQuickAction(mySelectedEmoji: null, onSelect: (e) => selected = e),
      );

      // when
      await tester.tap(find.byType(ReactionQuickLikeButton));
      await tester.pump();

      // then
      expect(selected, kQuickReactionEmoji);
      expect(find.byType(ReactionBurst), findsOneWidget);
    });

    testWidgets('Chạm lại emoji đang thả (gỡ) → không bắn pháo hoa', (
      tester,
    ) async {
      String? selected;
      await tester.pumpWidget(
        wrapQuickAction(mySelectedEmoji: '❤️', onSelect: (e) => selected = e),
      );

      await tester.tap(find.byType(ReactionQuickLikeButton));
      await tester.pump();

      expect(selected, '❤️');
      expect(find.byType(ReactionBurst), findsNothing);
    });
  });

  group('MessageBubble — nút ❤️ thả nhanh trên mobile', () {
    testWidgets('Chạm ❤️ trên tin ảnh → thả ❤️ và pháo hoa nổ tại nút', (
      tester,
    ) async {
      // given
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      String? selected;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: MessageBubble(
                text: '',
                timestamp: DateTime(2026, 12, 18, 9, 41),
                isMe: true,
                isClusterHead: true,
                isClusterTail: true,
                isLastFromMe: false,
                contentType: 'image',
                attachment: const Attachment(
                  url: 'https://cdn.test/photo.png',
                  mime: 'image/png',
                  size: 1024,
                  width: 800,
                  height: 600,
                ),
                onReactionSelect: (emoji) => selected = emoji,
              ),
            ),
          ),
        ),
      );
      final heartButton = find.byIcon(Icons.favorite_border_rounded);
      final heartCenter = tester.getCenter(heartButton);

      // when
      await tester.tap(heartButton);
      await tester.pump();

      // then
      expect(selected, '❤️');
      expect(find.byType(ReactionBurst), findsOneWidget);
      expect(
        tester.getCenter(find.byType(ReactionBurst)),
        heartCenter,
        reason: 'pháo hoa phải nổ đúng từ nút vừa bấm',
      );
    });
  });
}
