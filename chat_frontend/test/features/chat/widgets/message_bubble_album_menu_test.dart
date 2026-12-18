import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/widgets/bubble_anchor.dart';
import 'package:chat_frontend/features/chat/widgets/message_album_grid.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Menu tương tác mở từ một ô trong cụm ảnh phải nhắm ĐÚNG ảnh được chạm.
///
/// Khung ngoài của cụm cũng mở được menu (dùng ảnh cuối làm đại diện), nên đây
/// là chỗ dễ đi nhầm nhất: bấm ô đầu mà hành động lại rơi vào ảnh cuối.
void main() {
  const attachment = Attachment(
    url: 'https://cdn.test/1.png',
    mime: 'image/png',
    size: 1024,
    width: 800,
    height: 600,
  );

  late List<String> menuOpenedFor;
  late List<String> repliedTo;
  late List<String> forwarded;

  final cellKeys = <String, GlobalKey>{};

  Widget wrap({int imageCount = 3}) => ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        // Cụm ảnh xếp dọc cao hơn màn hình test — trong app nó nằm trong danh
        // sách tin cuộn được.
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
                  // Khung chat cấp GlobalKey cho từng ô (để nhảy tới ảnh);
                  // menu cũng dựa vào key này để biết ô nào nằm dưới con trỏ.
                  cellKey: cellKeys.putIfAbsent('m$i', () => GlobalKey()),
                  onLongPressAt: (_) => menuOpenedFor.add('m$i'),
                  onReply: () => repliedTo.add('m$i'),
                  onForward: () => forwarded.add('m$i'),
                ),
            ],
            // Khung ngoài lấy ảnh cuối làm đại diện, đúng như chat_screen.
            onLongPressAt: (BubbleAnchor _) =>
                menuOpenedFor.add('m${imageCount - 1}'),
            // Thanh hover chỉ hiện với tin đã gửi xong và trả lời được.
            status: MessageStatus.sent,
            onReply: () => repliedTo.add('m${imageCount - 1}'),
            onForward: () => forwarded.add('m${imageCount - 1}'),
          ),
        ),
      ),
    ),
  );

  setUp(() {
    menuOpenedFor = <String>[];
    repliedTo = <String>[];
    forwarded = <String>[];
    cellKeys.clear();
  });

  /// Cụm ảnh xếp dọc cao hơn màn hình test mặc định (600px), mà thanh hover
  /// của cụm lại bám mép bong bóng — nới màn hình để mọi thứ nằm trong tầm
  /// chạm, thay vì phải cuộn giữa lúc đang rê chuột.
  void useTallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  /// Kéo ảnh thứ [index] vào tầm nhìn trước khi chạm.
  Future<void> revealTile(WidgetTester tester, int index) async {
    await tester.ensureVisible(find.byType(MessageBubbleImage).at(index));
    await tester.pump();
  }

  /// Rê chuột lên ô ảnh [index] và chờ thanh hover của cụm hiện ra.
  Future<void> hoverTile(WidgetTester tester, int index) async {
    await revealTile(tester, index);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(
      tester.getCenter(find.byType(MessageBubbleImage).at(index)),
    );
    // Thanh hover hiện sau một nhịp trễ chống nhấp nháy; `pumpAndSettle` không
    // dùng được vì ảnh trong test đứng ở placeholder xoay vô hạn.
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('Chuột phải vào ô ảnh ĐẦU cụm → menu mở cho đúng ảnh đó', (
    tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(wrap());
    await revealTile(tester, 0);

    final firstTile = find.byType(MessageBubbleImage).first;
    final gesture = await tester.startGesture(
      tester.getCenter(firstTile),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pump();

    expect(menuOpenedFor, ['m0']);
  });

  testWidgets('Nhấn giữ ô ảnh GIỮA cụm → menu mở cho đúng ảnh đó', (
    tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(wrap());
    await revealTile(tester, 1);

    await tester.longPress(find.byType(MessageBubbleImage).at(1));
    await tester.pump();

    expect(menuOpenedFor, ['m1']);
  });

  testWidgets('Chuột phải vào khe giữa hai ô → menu của ô chứa điểm bấm', (
    tester,
  ) async {
    // Khe 2px giữa các ảnh không thuộc ô nào: sự kiện rơi xuống khung ngoài
    // cụm, nơi trước đây luôn lấy ảnh cuối làm đại diện.
    useTallScreen(tester);
    await tester.pumpWidget(wrap());
    await revealTile(tester, 0);

    final firstTile = tester.getRect(find.byType(MessageBubbleImage).first);
    final gesture = await tester.startGesture(
      // Ngay dưới ảnh đầu, trong khe ngăn cách.
      firstTile.bottomCenter + const Offset(0, 1),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pump();

    expect(menuOpenedFor, [
      'm0',
    ], reason: 'Khe sát ô đầu → ảnh gần điểm bấm nhất là ô đầu');
  });

  testWidgets(
    'Rê chuột lên ô ảnh ĐẦU rồi bấm "…" trên thanh hover → menu của ảnh đó',
    (tester) async {
      // Thanh hover nằm ngoài lưới nên lúc bấm, con trỏ đã rời ô ảnh: menu phải
      // nhớ ảnh vừa được trỏ, nếu không nó âm thầm nhắm ảnh cuối cụm.
      useTallScreen(tester);
      await tester.pumpWidget(wrap());
      await hoverTile(tester, 0);

      await tester.tap(find.byIcon(AppIcons.more), warnIfMissed: false);
      await tester.pump();

      expect(menuOpenedFor, ['m0']);
    },
  );

  testWidgets('Nút "Trả lời" trên thanh hover cũng nhắm ảnh đang trỏ', (
    tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(wrap());
    await hoverTile(tester, 1);

    await tester.tap(find.byIcon(AppIcons.reply), warnIfMissed: false);
    await tester.pump();

    expect(repliedTo, ['m1']);
  });
}
