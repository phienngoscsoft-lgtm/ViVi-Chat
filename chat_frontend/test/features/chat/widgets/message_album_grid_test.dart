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

/// Cụm ảnh cho nhiều ảnh gửi liền nhau (kiểu Zalo): ảnh cùng dáng đứng chung
/// một hàng, ảnh lệch dáng hoặc quá khổ chiếm trọn một hàng; mọi ô giữ đúng tỉ
/// lệ gốc.
///
/// ```
///   ┌──────┬───────┐
///   │  1   │   2   │   ← hai ảnh ngang cùng dáng
///   ├──────┴───────┤
///   │              │
///   │      3       │   ← ảnh dọc lệch dáng → hàng riêng
///   │              │
///   ├──────────────┤
///   │      +4      │   ← ảnh cuối gánh phần dư khi quá 9 ảnh
///   └──────────────┘
/// ```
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
        await tester.pumpWidget(wrap(cells(13)));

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

    testWidgets('Hai ảnh cùng dáng → nằm cạnh nhau trên một hàng', (
      tester,
    ) async {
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

    testWidgets('Ảnh lệch dáng → xuống hàng riêng ngay dưới ảnh trước', (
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

      final first = tester.getRect(find.byType(MessageBubbleImage).at(0));
      final second = tester.getRect(find.byType(MessageBubbleImage).at(1));

      expect(second.top, closeTo(first.bottom + kAlbumTileGap, 0.01));
      expect(second.left, closeTo(first.left, 0.01));
    });

    testWidgets('Ô giữ đúng tỉ lệ ảnh gốc, không bị cắt hay kéo giãn', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(cells(2)));

      final tile = tester.getSize(find.byType(MessageBubbleImage).first);
      expect(tile.width / tile.height, closeTo(800 / 600, 0.01));
    });

    testWidgets(
      'Ảnh chụp màn hình dọc đứng một mình → hẹp lại cho vừa trần cao',
      (tester) async {
        // Kẹp chiều cao rồi cắt hai đầu thì ảnh nhìn như bị phóng to méo mó.
        final tall = [
          AlbumImageCell(
            messageId: 'm0',
            attachment: attachmentOf(0, width: 1080, height: 2340),
          ),
        ];

        await tester.pumpWidget(wrap(tall));

        final tile = tester.getSize(find.byType(MessageBubbleImage).first);
        expect(tile.height, closeTo(maxWidth * 1.6, 0.01));
        expect(tile.width, lessThan(maxWidth));
        expect(tile.width / tile.height, closeTo(1080 / 2340, 0.01));
      },
    );

    testWidgets('Khung hẹp hơn bề ngang tối đa (mobile) → cụm co theo khung', (
      tester,
    ) async {
      const narrowWidth = 260.0; // hẹp hơn kAlbumMaxWidth = 320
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

    testWidgets('Ảnh phủ kín ô, không chừa viền', (tester) async {
      await tester.pumpWidget(wrap(cells(4)));

      final tile = tester.getSize(find.byType(MessageBubbleImage).first);
      final image = tester.getSize(find.byType(CachedNetworkImage).first);
      expect(image, tile);
    });

    testWidgets(
      'Tin của mình: hàng hẹp (ảnh dọc quá khổ) nép sát mép phải của cụm',
      (tester) async {
        // given — một ảnh ngang lấp kín hàng, một ảnh dọc quá khổ bị hạ chiều
        // cao nên hàng của nó hẹp hơn cả cụm.
        final album = [
          AlbumImageCell(messageId: 'm0', attachment: attachmentOf(0)),
          AlbumImageCell(
            messageId: 'm1',
            attachment: attachmentOf(1, width: 1179, height: 2556),
          ),
        ];

        // when — cụm thuộc bong bóng của chính mình (căn phải)
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('vi'),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Center(
                    child: SizedBox(
                      width: maxWidth,
                      child: MessageAlbumGrid(
                        cells: album,
                        alignRowsToEnd: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        // then — mép phải hai hàng thẳng nhau, hàng dọc vẫn hẹp hơn
        final wideRow = tester.getRect(find.byType(MessageBubbleImage).at(0));
        final tallRow = tester.getRect(find.byType(MessageBubbleImage).at(1));
        expect(tallRow.width, lessThan(wideRow.width));
        expect(
          tallRow.right,
          closeTo(wideRow.right, 0.01),
          reason: 'Tin của mình căn phải nên hàng hẹp phải sát mép phải',
        );
      },
    );

    testWidgets('Tin của người khác: hàng hẹp vẫn nép sát mép trái của cụm', (
      tester,
    ) async {
      final album = [
        AlbumImageCell(messageId: 'm0', attachment: attachmentOf(0)),
        AlbumImageCell(
          messageId: 'm1',
          attachment: attachmentOf(1, width: 1179, height: 2556),
        ),
      ];

      await tester.pumpWidget(wrapInWidth(maxWidth, album));

      final wideRow = tester.getRect(find.byType(MessageBubbleImage).at(0));
      final tallRow = tester.getRect(find.byType(MessageBubbleImage).at(1));
      expect(tallRow.width, lessThan(wideRow.width));
      expect(tallRow.left, closeTo(wideRow.left, 0.01));
    });

    testWidgets('Ước lượng chiều cao khớp chiều cao vẽ thật', (tester) async {
      // Khung chat dựng cú nhảy cuộn từ ước lượng này; lệch là nhảy trượt.
      final album = cells(3);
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
