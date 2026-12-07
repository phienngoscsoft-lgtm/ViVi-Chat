import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/message_album_grid.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_image.dart';
import 'package:chat_frontend/features/chat/widgets/reactions_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Bong bóng của một cụm ảnh: khung ngoài (giờ, tên người gửi, "Đã gửi") giữ
/// nguyên như mọi tin khác, chỉ phần thân đổi thành lưới ảnh.
void main() {
  const attachment = Attachment(
    url: 'https://cdn.test/1.png',
    mime: 'image/png',
    size: 1024,
    width: 800,
    height: 600,
  );

  /// [reactedIndex] là ô ảnh đang có người thả cảm xúc (-1 = chưa ai thả).
  Widget wrap({required int imageCount, int reactedIndex = -1}) =>
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            // Cụm ảnh xếp dọc cao hơn màn hình test — trong app nó nằm trong
            // danh sách tin cuộn được.
            body: SingleChildScrollView(
              child: MessageBubble(
                text: '',
                timestamp: DateTime(2026, 8, 5, 9, 41),
                isMe: false,
                isClusterHead: true,
                isClusterTail: true,
                isLastFromMe: false,
                contentType: 'image',
                senderHeaderName: 'Chú Thường',
                albumCells: [
                  for (int i = 0; i < imageCount; i++)
                    AlbumImageCell(
                      messageId: 'm$i',
                      attachment: attachment,
                      reactionEmojis: i == reactedIndex
                          ? const ['👍']
                          : const [],
                      reactionCount: i == reactedIndex ? 1 : 0,
                    ),
                ],
              ),
            ),
          ),
        ),
      );

  testWidgets('Bubble có albumCells → dựng lưới ảnh, không phải ảnh đơn', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(imageCount: 3));

    expect(find.byType(MessageAlbumGrid), findsOneWidget);
    expect(find.byType(MessageBubbleImage), findsNWidgets(3));
  });

  testWidgets('Cụm ảnh vẫn hiện giờ gửi ở cuối cụm như bong bóng thường', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(imageCount: 3));

    expect(find.text('09:41'), findsOneWidget);
  });

  testWidgets(
    'Không có nút thả tim ở góc cụm — thả cảm xúc phải nhắm vào một ảnh cụ thể',
    (tester) async {
      // Layout hẹp (mobile) là nơi nút tim xuất hiện với tin đính kèm.
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(imageCount: 3));

      expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
    },
  );

  testWidgets(
    'Thả cảm xúc vào ảnh CUỐI cụm → badge chỉ vẽ một lần, trên đúng ô đó',
    (tester) async {
      // Ảnh cuối là tin đại diện của cả cụm (giờ, trạng thái) nên đây là chỗ
      // dễ nhân đôi badge nhất: một cái trên ô lưới, một cái ở mép cụm.
      await tester.pumpWidget(wrap(imageCount: 3, reactedIndex: 2));

      expect(find.byType(ReactionsBadge), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MessageAlbumGrid),
          matching: find.byType(ReactionsBadge),
        ),
        findsOneWidget,
        reason: 'Badge phải nằm trong lưới, trên đúng ô ảnh được thả',
      );
    },
  );

  testWidgets('Cụm ảnh không có cụm reaction ở tầng cụm khi chưa ai thả', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(imageCount: 3));

    expect(find.byType(ReactionsBadge), findsNothing);
    expect(find.byType(ReactionQuickLikeButton), findsNothing);
  });
}
