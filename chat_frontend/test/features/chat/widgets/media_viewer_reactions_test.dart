import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/state/chat_interactions_state.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_picker.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_quick_action.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_users_sheet.dart';
import 'package:chat_frontend/features/chat/widgets/reactions_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Xem ảnh fullscreen vẫn phải thả được cảm xúc — và thả ở đây với thả dưới
/// bong bóng tin là CÙNG một tin nhắn, cùng một nhóm cảm xúc.
class _MockMessageRepository extends Mock implements MessageRepository {}

class _MockBookmarkRepository extends Mock implements BookmarkRepository {}

void main() {
  const channel = 'chat:dm:me_peer';
  const myId = 'me';
  const messageId = 'm1';

  late _MockMessageRepository messageRepo;

  setUp(() {
    messageRepo = _MockMessageRepository();
    when(() => messageRepo.setReaction(any(), any())).thenAnswer(
      (_) async => const [
        MessageReaction(userId: myId, emoji: kQuickReactionEmoji, ts: 1),
      ],
    );
  });

  final item = MediaGalleryItem(
    messageId: messageId,
    senderId: 'peer',
    senderName: 'Chú Thường',
    attachment: const Attachment(
      url: 'https://cdn.test/1.png',
      mime: 'image/png',
      size: 1024,
    ),
    ts: DateTime(2026, 8, 5, 9, 41),
  );

  /// Mở viewer và trả về container để test đọc / ghi state cảm xúc.
  Future<ProviderContainer> openViewer(
    WidgetTester tester, {
    MediaViewerReactions? reactions,
    List<ReactionUser> users = const [],
  }) async {
    final container = ProviderContainer(
      overrides: [
        messageRepositoryProvider.overrideWithValue(messageRepo),
        bookmarkRepositoryProvider.overrideWithValue(_MockBookmarkRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => MediaViewer.openGallery(
                  context,
                  items: [item, item],
                  initialIndex: 0,
                  reactions:
                      reactions ??
                      MediaViewerReactions(
                        channel: channel,
                        myUserId: myId,
                        usersOf: (_) => users,
                      ),
                ),
                child: const Text('mở ảnh'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở ảnh'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return container;
  }

  testWidgets('Viewer có nút thả cảm xúc ngay trên thanh công cụ', (
    tester,
  ) async {
    await openViewer(tester);

    expect(find.byType(ReactionQuickAction), findsOneWidget);
  });

  testWidgets('Chạm nút → thả tim cho đúng tin của ảnh đang xem', (
    tester,
  ) async {
    final container = await openViewer(tester);

    await tester.tap(find.byType(ReactionQuickLikeButton));
    await tester.pump();

    verify(
      () => messageRepo.setReaction(messageId, kQuickReactionEmoji),
    ).called(1);
    expect(
      container
          .read(chatInteractionsProvider(channel))
          .reactionOf(messageId, myId),
      kQuickReactionEmoji,
      reason: 'Thả trong viewer phải ghi vào cùng state với bong bóng tin',
    );
  });

  testWidgets('Nhấn giữ nút → mở picker 6 emoji, chọn được emoji khác', (
    tester,
  ) async {
    await openViewer(tester);

    await tester.longPress(find.byType(ReactionQuickLikeButton));
    await tester.pump();
    expect(find.byType(ReactionPicker), findsOneWidget);

    await tester.tap(find.text('❤️'));
    await tester.pump();

    verify(() => messageRepo.setReaction(messageId, '❤️')).called(1);
  });

  testWidgets('Cảm xúc sẵn có của tin hiện thành badge trong viewer', (
    tester,
  ) async {
    final container = await openViewer(tester);
    container
        .read(chatInteractionsProvider(channel).notifier)
        .applyServerReaction(messageId: messageId, userId: 'peer', emoji: '❤️');
    await tester.pump();

    expect(find.byType(ReactionsBadge), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('Mở từ nơi không có ngữ cảnh hội thoại → viewer chỉ để xem', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          messageRepositoryProvider.overrideWithValue(messageRepo),
          bookmarkRepositoryProvider.overrideWithValue(
            _MockBookmarkRepository(),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => MediaViewer.openGallery(
                  context,
                  items: [item, item],
                  initialIndex: 0,
                ),
                child: const Text('mở ảnh'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở ảnh'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(ReactionQuickAction), findsNothing);
  });

  group('Điện thoại màn hẹp (360×800)', () {
    Future<void> useNarrowPhone(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets(
      'Giờ gửi nằm trên một dòng, không bị ép thành mỗi ký tự một dòng',
      (tester) async {
        await useNarrowPhone(tester);
        await openViewer(tester);

        final time = find.text('09:41 05/08/2026');
        expect(time, findsOneWidget);
        final timeHeight = tester.getSize(time).height;
        expect(timeHeight, lessThan(24), reason: 'Chỉ được chiếm một dòng');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Nhấn giữ 👍 → picker nằm gọn trong màn hình', (tester) async {
      await useNarrowPhone(tester);
      await openViewer(tester);

      await tester.longPress(find.byType(ReactionQuickLikeButton));
      await tester.pump();

      final pickerRect = tester.getRect(find.byType(ReactionPicker));
      expect(pickerRect.left, greaterThanOrEqualTo(0));
      expect(pickerRect.right, lessThanOrEqualTo(360));
    });

    testWidgets('Nút 👍 nằm giữa màn hẹp → picker không tràn mép trái/phải', (
      tester,
    ) async {
      await useNarrowPhone(tester);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Align(
              alignment: const Alignment(-0.1, 0),
              child: ReactionQuickAction(onSelect: (_) {}),
            ),
          ),
        ),
      );

      await tester.longPress(find.byType(ReactionQuickLikeButton));
      await tester.pump();

      final pickerRect = tester.getRect(find.byType(ReactionPicker));
      expect(pickerRect.left, greaterThanOrEqualTo(0));
      expect(pickerRect.right, lessThanOrEqualTo(360));
    });
  });
}
