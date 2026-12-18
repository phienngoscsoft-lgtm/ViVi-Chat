import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/chat/widgets/pinned_message_banner.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Băng ghim đầu khung chat gộp hai nguồn: tin nhắn đã ghim (feature 025) và
/// ghi chú đã ghim (feature 027).
void main() {
  const note = PinnedItem.note(id: 'note_1', text: 'Mật khẩu wifi: 12345678');
  const message = PinnedItem.message(
    id: 'm_1',
    senderLabel: 'Thành viên',
    text: 'Họp lúc 3h chiều',
  );
  const poll = PinnedItem.poll(id: 'm_2', text: 'Tối nay ăn gì ?');
  const appointment = PinnedItem.appointment(id: 'm_3', text: 'Họp thời gian');

  /// Dựng băng ghim và ghi lại mục được chạm / bỏ ghim.
  Future<_Taps> pumpBanner(
    WidgetTester tester, {
    required List<PinnedItem> items,
    bool expanded = false,
  }) async {
    final taps = _Taps();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('vi'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PinnedMessageBanner(
            items: items,
            expanded: expanded,
            onToggleExpanded: () {},
            onTapItem: (item) => taps.tapped = item,
            onUnpin: (item) => taps.unpinned = item,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return taps;
  }

  /// Màu của biểu tượng đứng đầu hàng ghim.
  Color leadingIconColor(WidgetTester tester, IconData icon) =>
      tester.widget<Icon>(find.byIcon(icon)).color!;

  group('Ghi chú đã ghim trong băng ghim', () {
    testWidgets(
      'Hiện nhãn "Ghi chú" + biểu tượng cam riêng, không phải "Tin nhắn"',
      (tester) async {
        await pumpBanner(tester, items: [note]);

        expect(find.text('Ghi chú'), findsOneWidget);
        expect(find.text('Tin nhắn'), findsNothing);
        expect(find.byIcon(Icons.description_outlined), findsOneWidget);
        expect(
          leadingIconColor(tester, Icons.description_outlined),
          const Color(0xFFEA6A2A),
        );
        // Ghi chú không hiện "Tên: …" — nhãn loại đã nói rõ đó là ghi chú.
        expect(find.text('Mật khẩu wifi: 12345678'), findsOneWidget);
      },
    );

    testWidgets('Chạm vào ghi chú → trả về đúng mục kèm loại ghi chú', (
      tester,
    ) async {
      final taps = await pumpBanner(tester, items: [note]);

      await tester.tap(find.textContaining('Mật khẩu wifi'));
      await tester.pump();

      expect(taps.tapped?.kind, PinnedItemKind.note);
      expect(taps.tapped?.id, 'note_1');
    });

    testWidgets(
      'Bỏ ghim từ menu "…" → trả về mục ghi chú, không phải tin nhắn',
      (tester) async {
        final taps = await pumpBanner(
          tester,
          items: [note, message],
          expanded: true,
        );

        await tester.tap(find.byIcon(Icons.more_horiz).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bỏ ghim'));
        await tester.pumpAndSettle();

        expect(taps.unpinned?.kind, PinnedItemKind.note);
        expect(taps.unpinned?.id, 'note_1');
      },
    );
  });

  group('Bình chọn đã ghim trong băng ghim', () {
    testWidgets('Hiện nhãn "Bình chọn" + biểu tượng cột xanh lá và câu hỏi', (
      tester,
    ) async {
      await pumpBanner(tester, items: [poll]);

      expect(find.text('Bình chọn'), findsOneWidget);
      expect(find.byIcon(Icons.bar_chart_rounded), findsOneWidget);
      expect(
        leadingIconColor(tester, Icons.bar_chart_rounded),
        const Color(0xFF16A34A),
      );
      expect(find.text('Tối nay ăn gì ?'), findsOneWidget);
    });

    testWidgets('Chạm → trả về mục loại bình chọn (id là id tin nhắn poll)', (
      tester,
    ) async {
      final taps = await pumpBanner(tester, items: [poll]);

      await tester.tap(find.text('Tối nay ăn gì ?'));
      await tester.pump();

      expect(taps.tapped?.kind, PinnedItemKind.poll);
      expect(taps.tapped?.id, 'm_2');
    });
  });

  group('Nhắc hẹn đã ghim trong băng ghim', () {
    testWidgets('Hiện nhãn "Nhắc hẹn" + biểu tượng chuông đỏ, không phải icon '
        'tin nhắn thường', (tester) async {
      await pumpBanner(tester, items: [appointment]);

      expect(find.text('Nhắc hẹn'), findsOneWidget);
      expect(find.text('Tin nhắn'), findsNothing);
      expect(find.byIcon(Icons.chat_bubble_outline), findsNothing);
      expect(find.byIcon(Icons.alarm_rounded), findsOneWidget);
      expect(
        leadingIconColor(tester, Icons.alarm_rounded),
        const Color(0xFFD93025),
      );
      expect(find.text('Họp thời gian'), findsOneWidget);
    });

    testWidgets('Chạm → trả về mục loại nhắc hẹn (id là id tin nhắn hẹn)', (
      tester,
    ) async {
      final taps = await pumpBanner(tester, items: [appointment]);

      await tester.tap(find.text('Họp thời gian'));
      await tester.pump();

      expect(taps.tapped?.kind, PinnedItemKind.appointment);
      expect(taps.tapped?.id, 'm_3');
    });
  });

  testWidgets('Băng ghim nhắc hẹn không tràn ở màn hẹp 320x568', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpBanner(tester, items: [appointment, note], expanded: true);

    expect(tester.takeException(), isNull);
    expect(find.text('Nhắc hẹn'), findsOneWidget);
  });

  group('Tin nhắn đã ghim', () {
    testWidgets('Giữ nhãn "Tin nhắn" + biểu tượng bong bóng chat màu chính', (
      tester,
    ) async {
      await pumpBanner(tester, items: [message]);

      expect(find.text('Tin nhắn'), findsOneWidget);
      expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
      expect(
        leadingIconColor(tester, Icons.chat_bubble_outline),
        AppColors.brandBlue,
      );
      // Tin nhắn vẫn giữ tiền tố tên người gửi.
      expect(find.text('Thành viên: Họp lúc 3h chiều'), findsOneWidget);
    });

    testWidgets('Chạm → trả về mục loại tin nhắn để parent nhảy tới tin gốc', (
      tester,
    ) async {
      final taps = await pumpBanner(tester, items: [message]);

      await tester.tap(find.textContaining('Họp lúc 3h chiều'));
      await tester.pump();

      expect(taps.tapped?.kind, PinnedItemKind.message);
      expect(taps.tapped?.id, 'm_1');
    });
  });

  testWidgets('Danh sách mở rộng liệt kê cả ghi chú lẫn tin nhắn', (
    tester,
  ) async {
    await pumpBanner(tester, items: [note, message], expanded: true);

    expect(find.text('Ghi chú'), findsOneWidget);
    expect(find.text('Tin nhắn'), findsOneWidget);
    expect(find.text('Danh sách ghim (2)'), findsOneWidget);
  });

  group('Băng ghim trong khung chat thấp (bàn phím đang bật)', () {
    const contentKey = Key('message_area');
    final manyPins = [
      for (var i = 0; i < 8; i++)
        PinnedItem.message(id: 'm_$i', senderLabel: 'A', text: 'Ghim số $i'),
    ];

    /// Dựng băng ghim + vùng tin nhắn trong một vùng cao [areaHeight] — tương
    /// đương phần còn lại của khung chat điện thoại khi bàn phím chiếm chỗ.
    Future<void> pumpInArea(
      WidgetTester tester, {
      required double areaHeight,
      required bool expanded,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: areaHeight,
                child: PinnedBannerLayout(
                  banner: PinnedMessageBanner(
                    items: manyPins,
                    expanded: expanded,
                    onToggleExpanded: () {},
                    onTapItem: (_) {},
                    onUnpin: (_) {},
                  ),
                  child: const ColoredBox(key: contentKey, color: Colors.grey),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Mở rộng 8 ghim trong vùng 200px → không tràn, băng ≤ 60%, vùng tin vẫn còn chỗ',
      (tester) async {
        await pumpInArea(tester, areaHeight: 200, expanded: true);

        expect(tester.takeException(), isNull);
        final bannerHeight = tester
            .getSize(find.byType(PinnedMessageBanner))
            .height;
        expect(
          bannerHeight,
          lessThanOrEqualTo(200 * PinnedBannerLayout.maxBannerHeightFraction),
        );
        expect(
          tester.getSize(find.byKey(contentKey)).height,
          closeTo(200 - bannerHeight, 0.01),
          reason: 'Vùng tin nhắn nhận trọn phần băng ghim không dùng',
        );
      },
    );

    testWidgets('Mở rộng bị chặn → cuộn được tới ghim cuối cùng', (
      tester,
    ) async {
      await pumpInArea(tester, areaHeight: 200, expanded: true);

      await tester.dragUntilVisible(
        find.text('A: Ghim số 7'),
        find.byType(SingleChildScrollView),
        const Offset(0, -40),
      );

      expect(find.text('A: Ghim số 7').hitTestable(), findsOneWidget);
    });

    testWidgets('Thu gọn trong vùng thấp hơn cả dòng ghim → không tràn', (
      tester,
    ) async {
      await pumpInArea(tester, areaHeight: 80, expanded: false);

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Thu gọn trong vùng đủ cao → băng giữ đúng chiều cao tự nhiên',
      (tester) async {
        await pumpInArea(tester, areaHeight: 600, expanded: false);

        final bannerHeight = tester
            .getSize(find.byType(PinnedMessageBanner))
            .height;
        expect(
          tester.getSize(find.byKey(contentKey)).height,
          closeTo(600 - bannerHeight, 0.01),
        );
        expect(
          bannerHeight,
          lessThan(600 * PinnedBannerLayout.maxBannerHeightFraction),
          reason: 'Thu gọn chỉ là một dòng, không bị kéo giãn tới mức trần',
        );
      },
    );
  });
}

class _Taps {
  PinnedItem? tapped;
  PinnedItem? unpinned;
}
