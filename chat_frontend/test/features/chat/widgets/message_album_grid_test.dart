import 'package:cached_network_image/cached_network_image.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/album_layout.dart';
import 'package:chat_frontend/features/chat/message_album.dart';
import 'package:chat_frontend/features/chat/widgets/message_album_grid.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_image.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_picker.dart';
import 'package:chat_frontend/features/chat/widgets/reactions_badge.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Cụm ảnh cho nhiều ảnh gửi liền nhau (kiểu Zalo): xếp theo dáng ảnh, nhiều ảnh
/// dọc thì thành lưới ô vuông 4 ảnh một hàng.
void main() {
  /// Mặc định là ảnh ngang 4:3; truyền [width]/[height] khi cần tỉ lệ khác.
  Attachment attachmentOf(int index, {int width = 800, int height = 600}) =>
      Attachment(
        id: 'att_$index',
        url: 'https://cdn.test/$index.png',
        mime: 'image/png',
        size: 1024,
        width: width,
        height: height,
      );

  List<AlbumImageCell> cells(int count, {void Function(String id)? onTap}) => [
    for (int i = 0; i < count; i++)
      AlbumImageCell(
        messageId: 'm$i',
        attachment: attachmentOf(i),
        onTap: onTap == null ? null : () => onTap('m$i'),
      ),
  ];

  /// Ảnh chụp màn hình điện thoại — từ 4 ảnh trở lên thì xếp ô vuông.
  List<AlbumImageCell> portraitCells(int count) => [
    for (int i = 0; i < count; i++)
      AlbumImageCell(
        messageId: 'm$i',
        attachment: attachmentOf(i, width: 1080, height: 2340),
      ),
  ];

  /// Ô có bật thả cảm xúc — [onReact] nhận (messageId, emoji).
  List<AlbumImageCell> reactableCells(
    int count, {
    required void Function(String id, String emoji) onReact,
  }) => [
    for (int i = 0; i < count; i++)
      AlbumImageCell(
        messageId: 'm$i',
        attachment: attachmentOf(i),
        onReactionSelect: (emoji) => onReact('m$i', emoji),
      ),
  ];

  // Cụm xếp dọc có thể cao hơn màn hình test — trong app nó nằm trong danh
  // sách tin cuộn được, nên ở đây cũng bọc trong vùng cuộn.
  Widget wrap(List<AlbumImageCell> albumCells) => ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Center(child: MessageAlbumGrid(cells: albumCells)),
        ),
      ),
    ),
  );

  /// Kéo ảnh thứ [index] vào tầm nhìn — cụm xếp dọc thường dài hơn màn hình
  /// test, chạm vào ô đang nằm ngoài viewport thì không trúng gì cả.
  Future<void> revealTile(WidgetTester tester, int index) async {
    await tester.ensureVisible(find.byType(MessageBubbleImage).at(index));
    await tester.pump();
  }

  group('Số ô hiển thị', () {
    testWidgets('4 ảnh → vẽ đủ 4 ô, không có nhãn "+N"', (tester) async {
      await tester.pumpWidget(wrap(cells(4)));

      expect(find.byType(MessageBubbleImage), findsNWidgets(4));
      expect(find.textContaining('+'), findsNothing);
    });

    testWidgets(
      'Quá $kAlbumMaxVisibleImages ảnh → chỉ vẽ tối đa từng ấy ô, ô cuối hiện số ảnh còn lại',
      (tester) async {
        await tester.pumpWidget(wrap(cells(kAlbumMaxVisibleImages + 4)));

        expect(
          find.byType(MessageBubbleImage),
          findsNWidgets(kAlbumMaxVisibleImages),
        );
        expect(find.text('+4'), findsOneWidget);
      },
    );
  });

  group('Bố cục cụm', () {
    // Quy tắc xếp hàng có test thuần riêng (album_layout_test.dart); ở đây chỉ
    // kiểm tra widget dựng đúng theo bố cục đó.
    const maxWidth = MessageAlbumGrid.kAlbumMaxWidth;

    Widget wrapInWidth(double width, List<AlbumImageCell> albumCells) =>
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Center(
                  child: SizedBox(
                    width: width,
                    child: MessageAlbumGrid(cells: albumCells),
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('Hai ảnh → nằm cạnh nhau trên một hàng', (tester) async {
      await tester.pumpWidget(wrap(cells(2)));

      final first = tester.getRect(find.byType(MessageBubbleImage).at(0));
      final second = tester.getRect(find.byType(MessageBubbleImage).at(1));

      expect(second.top, closeTo(first.top, 0.01));
      expect(second.left, closeTo(first.right + kAlbumTileGap, 0.01));
      expect(
        first.width + kAlbumTileGap + second.width,
        closeTo(maxWidth, 0.01),
        reason: 'Hàng lấp kín bề ngang cụm',
      );
    });

    testWidgets('12 ảnh dọc → 3 hàng, mỗi hàng 4 ô vuông', (tester) async {
      await tester.pumpWidget(wrap(portraitCells(12)));

      final imagesPerRow = <double, int>{};
      for (int i = 0; i < 12; i++) {
        final tile = tester.getRect(find.byType(MessageBubbleImage).at(i));
        expect(tile.width, closeTo(tile.height, 0.01));
        imagesPerRow.update(tile.top, (count) => count + 1, ifAbsent: () => 1);
      }

      expect(imagesPerRow.values, [4, 4, 4]);
    });

    testWidgets('Ảnh ngang đứng cạnh ảnh dọc → cao bằng nhau, giữ tỉ lệ gốc', (
      tester,
    ) async {
      final mixed = [
        AlbumImageCell(messageId: 'm0', attachment: attachmentOf(0)),
        AlbumImageCell(
          messageId: 'm1',
          attachment: attachmentOf(1, width: 1080, height: 2340),
        ),
      ];

      await tester.pumpWidget(wrap(mixed));

      final landscape = tester.getRect(find.byType(MessageBubbleImage).at(0));
      final portrait = tester.getRect(find.byType(MessageBubbleImage).at(1));
      expect(portrait.top, landscape.top);
      expect(portrait.height, closeTo(landscape.height, 0.01));
      expect(landscape.width / landscape.height, closeTo(800 / 600, 0.01));
      expect(portrait.width / portrait.height, closeTo(1080 / 2340, 0.01));
    });

    testWidgets('Khung hẹp hơn bề ngang tối đa (mobile) → cụm co theo khung', (
      tester,
    ) async {
      const narrowWidth = 260.0; // hẹp hơn kAlbumMaxWidth
      await tester.pumpWidget(wrapInWidth(narrowWidth, cells(2)));

      final first = tester.getRect(find.byType(MessageBubbleImage).at(0));
      final second = tester.getRect(find.byType(MessageBubbleImage).at(1));
      expect(
        first.width + kAlbumTileGap + second.width,
        closeTo(narrowWidth, 0.01),
      );
    });

    testWidgets('Khung rộng hơn → cụm vẫn dừng ở bề ngang tối đa', (
      tester,
    ) async {
      await tester.pumpWidget(wrapInWidth(600, cells(2)));

      final first = tester.getRect(find.byType(MessageBubbleImage).at(0));
      final second = tester.getRect(find.byType(MessageBubbleImage).at(1));
      expect(
        first.width + kAlbumTileGap + second.width,
        closeTo(maxWidth, 0.01),
      );
    });

    testWidgets('Giải mã ảnh chỉ ghim bề ngang → tỉ lệ không bị bóp méo', (
      tester,
    ) async {
      // Truyền cả memCacheWidth lẫn memCacheHeight là ép ảnh vào đúng khung
      // đó bất kể tỉ lệ gốc: ảnh méo ngay từ lúc decode.
      await tester.pumpWidget(wrap(cells(2)));

      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage).first,
      );
      expect(image.memCacheWidth, isNotNull);
      expect(image.memCacheHeight, isNull);
    });

    testWidgets('Ảnh bị cắt hai bên → giải mã rộng hơn ô để không bị mờ', (
      tester,
    ) async {
      // Ảnh dài như dải băng bị ép về chiều cao tối thiểu nên cắt hai đầu.
      final strips = [
        for (int i = 0; i < 2; i++)
          AlbumImageCell(
            messageId: 'm$i',
            attachment: attachmentOf(i, width: 4000, height: 200),
          ),
      ];
      await tester.pumpWidget(wrap(strips));

      final tile = tester.getSize(find.byType(MessageBubbleImage).first);
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage).first,
      );
      final decodedHeight =
          image.memCacheWidth! / (4000 / 200) / tester.view.devicePixelRatio;
      expect(decodedHeight, closeTo(tile.height, 1));
    });

    testWidgets('Ảnh phủ kín ô, không chừa viền', (tester) async {
      await tester.pumpWidget(wrap(cells(4)));

      final tile = tester.getSize(find.byType(MessageBubbleImage).first);
      final image = tester.getSize(find.byType(CachedNetworkImage).first);
      expect(image, tile);
    });

    testWidgets('Tin của mình: hàng cuối thiếu ảnh nép sát mép phải của cụm', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: Center(
                child: MessageAlbumGrid(
                  cells: portraitCells(5),
                  alignRowsToEnd: true,
                ),
              ),
            ),
          ),
        ),
      );

      final endOfFirstRow = tester.getRect(
        find.byType(MessageBubbleImage).at(3),
      );
      final lastImage = tester.getRect(find.byType(MessageBubbleImage).at(4));
      expect(lastImage.top, greaterThan(endOfFirstRow.top));
      expect(lastImage.right, closeTo(endOfFirstRow.right, 0.01));
    });

    testWidgets('Tin của người khác: hàng cuối thiếu ảnh nép sát mép trái', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(portraitCells(5)));

      final firstImage = tester.getRect(find.byType(MessageBubbleImage).at(0));
      final lastImage = tester.getRect(find.byType(MessageBubbleImage).at(4));
      expect(lastImage.top, greaterThan(firstImage.top));
      expect(lastImage.left, closeTo(firstImage.left, 0.01));
    });

    testWidgets('Ô hẹp có nhiều loại cảm xúc → cụm cảm xúc không tràn khỏi ô', (
      tester,
    ) async {
      final reacted = [
        for (int i = 0; i < 4; i++)
          AlbumImageCell(
            messageId: 'm$i',
            attachment: attachmentOf(i, width: 1080, height: 2340),
            reactionEmojis: const ['👍', '❤️', '😂'],
            reactionCount: 128,
          ),
      ];

      await tester.pumpWidget(wrapInWidth(220, reacted));

      final tile = tester.getRect(find.byType(MessageBubbleImage).first);
      final badge = tester.getRect(find.byType(ReactionsBadge).first);
      expect(tester.takeException(), isNull);
      expect(badge.left, greaterThanOrEqualTo(tile.left));
      expect(badge.right, lessThanOrEqualTo(tile.right));
    });

    testWidgets('Ước lượng chiều cao khớp chiều cao vẽ thật', (tester) async {
      // Khung chat dựng cú nhảy cuộn từ ước lượng này; lệch là nhảy trượt.
      final album = [...cells(3), ...portraitCells(5)];
      await tester.pumpWidget(wrap(album));

      final estimated = MessageAlbumGrid.estimatedHeightFor([
        for (final cell in album) cell.attachment,
      ]);
      final actual = tester.getSize(find.byType(MessageAlbumGrid)).height;
      expect(estimated, closeTo(actual, 0.01));
    });
  });

  group('Chạm vào một ô', () {
    testWidgets('Gọi callback của ĐÚNG ảnh được chạm, không phải cả cụm', (
      tester,
    ) async {
      final tapped = <String>[];
      await tester.pumpWidget(wrap(cells(4, onTap: tapped.add)));

      await revealTile(tester, 2);
      await tester.tap(find.byType(MessageBubbleImage).at(2));

      expect(tapped, ['m2']);
    });
  });

  testWidgets('Rê chuột vào một ảnh → chỉ ảnh đó xám đi, rời ra thì hết', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(cells(3)));
    List<double> tintOpacities() => tester
        .widgetList<AnimatedOpacity>(
          find.byKey(const ValueKey('album_tile_hover_tint')),
        )
        .map((tint) => tint.opacity)
        .toList();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    expect(tintOpacities(), [0, 0, 0]);

    await mouse.moveTo(tester.getCenter(find.byType(MessageBubbleImage).at(1)));
    await tester.pump();
    await tester.pump();
    expect(tintOpacities(), [0, 1, 0]);

    await mouse.moveTo(const Offset(1, 599));
    await tester.pump();
    await tester.pump();
    expect(tintOpacities(), [0, 0, 0]);
  });

  group('Thả cảm xúc bằng chuột (desktop)', () {
    /// Ảnh trong ô có placeholder chạy vòng lặp nên `pumpAndSettle` không bao
    /// giờ dừng — bơm tay đủ dài để nuốt trọn nhịp trễ ẩn picker (120ms).
    Future<void> settleHover(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }

    /// Rê chuột vào giữa một ô ảnh và giữ nguyên ở đó.
    Future<TestGesture> hoverTile(WidgetTester tester, int index) async {
      await revealTile(tester, index);
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(
        tester.getCenter(find.byType(MessageBubbleImage).at(index)),
      );
      await settleHover(tester);
      return gesture;
    }

    testWidgets('Chưa rê chuột → không có nút 👍 nào trên lưới', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(reactableCells(4, onReact: (_, _) {})));

      expect(find.byType(ReactionQuickLikeButton), findsNothing);
    });

    testWidgets('Rê chuột vào một ô → chỉ ô đó lộ nút 👍', (tester) async {
      await tester.pumpWidget(wrap(reactableCells(4, onReact: (_, _) {})));

      await hoverTile(tester, 2);

      expect(find.byType(ReactionQuickLikeButton), findsOneWidget);
    });

    testWidgets('Chạm nút 👍 → thả cảm xúc cho ĐÚNG ảnh đang rê chuột', (
      tester,
    ) async {
      final reactions = <String>[];
      await tester.pumpWidget(
        wrap(
          reactableCells(
            4,
            onReact: (id, emoji) => reactions.add('$id:$emoji'),
          ),
        ),
      );

      await hoverTile(tester, 2);
      await tester.tap(find.byType(ReactionQuickLikeButton));

      expect(reactions, ['m2:$kQuickReactionEmoji']);
    });

    testWidgets(
      'Rê tiếp vào nút 👍 → mở picker 6 emoji, chọn được emoji khác',
      (tester) async {
        final reactions = <String>[];
        await tester.pumpWidget(
          wrap(
            reactableCells(
              4,
              onReact: (id, emoji) => reactions.add('$id:$emoji'),
            ),
          ),
        );

        final gesture = await hoverTile(tester, 1);
        await gesture.moveTo(
          tester.getCenter(find.byType(ReactionQuickLikeButton)),
        );
        await settleHover(tester);

        expect(find.byType(ReactionPicker), findsOneWidget);

        await tester.tap(find.text('❤️'));
        await settleHover(tester);

        expect(reactions, ['m1:❤️']);
        expect(
          find.byType(ReactionPicker),
          findsNothing,
          reason: 'Chọn xong thì picker phải đóng lại',
        );
      },
    );

    testWidgets(
      'Ô không cho thả cảm xúc (đang chọn nhiều tin) → không có nút',
      (tester) async {
        await tester.pumpWidget(wrap(cells(4)));

        await hoverTile(tester, 0);

        expect(find.byType(ReactionQuickLikeButton), findsNothing);
      },
    );
  });
}
