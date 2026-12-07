import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/chat/widgets/dismiss_keyboard_area.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  // Màn hình test mặc định: 800×600 logical. Giả lập bàn phím cao 300 logical
  // → mép trên bàn phím nằm ở y = 300.
  const keyboardHeight = 300.0;
  const keyboardTop = 600.0 - keyboardHeight;

  /// Bật bàn phím giả lập ở tầng View (Scaffold sẽ co body để tránh nó).
  void showFakeKeyboard(WidgetTester tester) {
    final devicePixelRatio = tester.view.devicePixelRatio;
    tester.view.viewInsets = FakeViewPadding(
      bottom: keyboardHeight * devicePixelRatio,
    );
    addTearDown(tester.view.reset);
  }

  /// Dựng màn hình rút gọn giống chat: vùng nội dung bọc [DismissKeyboardArea]
  /// + ô nhập ở dưới đang giữ focus.
  Future<FocusNode> pumpChatLikeScreen(
    WidgetTester tester, {
    required Widget content,
    bool withKeyboard = true,
    double Function()? openPanelHeight,
    VoidCallback? onDismissPanel,
  }) async {
    if (withKeyboard) {
      showFakeKeyboard(tester);
    }
    final composerFocus = FocusNode();
    addTearDown(composerFocus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: DismissKeyboardArea(
                  openPanelHeight: openPanelHeight,
                  onDismissPanel: onDismissPanel,
                  child: content,
                ),
              ),
              TextField(focusNode: composerFocus),
            ],
          ),
        ),
      ),
    );
    composerFocus.requestFocus();
    await tester.pump();
    if (withKeyboard) {
      expect(composerFocus.hasFocus, isTrue, reason: 'bàn phím phải đang hiện');
    }
    return composerFocus;
  }

  /// Danh sách tin nhắn giả, đủ dài để cuộn được.
  Widget buildMessageList({ScrollController? controller}) => ListView.builder(
    controller: controller,
    reverse: true,
    itemCount: 60,
    itemBuilder: (_, i) => SizedBox(height: 60, child: Text('tin nhắn $i')),
  );

  /// Hội thoại vừa tạo, nội dung ngắn hơn màn hình nên không cuộn được.
  ///
  /// Dựng đúng cấu hình của màn chat thật ở hai điểm quyết định:
  /// - có [ScrollController] riêng, nên `primary` = false và Flutter KHÔNG tự
  ///   cấp [AlwaysScrollableScrollPhysics]; physics phải do màn chat khai báo,
  ///   thiếu nó thì danh sách ngắn không nhận kéo, không phát notification;
  /// - mỗi tin là một bong bóng có cử chỉ riêng (chạm mở ảnh, nhấn giữ mở
  ///   menu). Thiếu chi tiết này thì recognizer chạm của [DismissKeyboardArea]
  ///   là thành viên duy nhất của gesture arena nên thắng mặc định, và cú vuốt
  ///   bị tính nhầm thành chạm — che mất đúng lỗi cần kiểm.
  Widget buildShortMessageList(ScrollController controller) => ListView.builder(
    controller: controller,
    reverse: true,
    physics: const AlwaysScrollableScrollPhysics(),
    itemCount: 2,
    itemBuilder: (_, i) => GestureDetector(
      onTap: () {},
      onLongPress: () {},
      child: SizedBox(height: 60, child: Text('tin nhắn $i')),
    ),
  );

  /// Vuốt bằng một cú chạm liên tục, bắt đầu từ [from] và dịch [offset].
  Future<void> dragFrom(WidgetTester tester, Offset from, Offset offset) async {
    final gesture = await tester.startGesture(from);
    // Chia nhỏ để sinh nhiều ScrollUpdateNotification như thao tác thật.
    const stepCount = 10;
    for (var step = 0; step < stepCount; step++) {
      await gesture.moveBy(offset / stepCount.toDouble());
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  group('DismissKeyboardArea — vuốt xuống chạm bàn phím', () {
    testWidgets('Ngón tay xuống tới vùng bàn phím → ẩn bàn phím', (
      tester,
    ) async {
      // given — bắt đầu vuốt gần đỉnh danh sách
      final composerFocus = await pumpChatLikeScreen(
        tester,
        content: buildMessageList(),
      );

      // when — vuốt xuống vượt qua mép trên bàn phím (y = 300)
      await dragFrom(tester, const Offset(400, 100), const Offset(0, 250));

      // then
      expect(composerFocus.hasFocus, isFalse);
    });

    testWidgets(
      'Hội thoại mới chỉ vài tin (danh sách chưa đầy màn) → vẫn ẩn bàn phím',
      (tester) async {
        // given — nhóm vừa tạo, nội dung ngắn hơn viewport
        final listController = ScrollController();
        addTearDown(listController.dispose);
        final composerFocus = await pumpChatLikeScreen(
          tester,
          content: buildShortMessageList(listController),
        );

        // when — đặt ngón lên chính bong bóng tin nhắn rồi vuốt xuống vượt
        // qua mép trên bàn phím (y = 300)
        final bubbleCenter = tester.getCenter(find.text('tin nhắn 0'));
        await dragFrom(tester, bubbleCenter, const Offset(0, 250));

        // then
        expect(composerFocus.hasFocus, isFalse);
      },
    );

    testWidgets('Hội thoại chưa có tin nào (màn rỗng) → vẫn ẩn bàn phím', (
      tester,
    ) async {
      // given — nhóm vừa tạo: chỉ có thẻ chào mừng, không có danh sách nào.
      // Thẻ có link bấm được (như "Mời thêm bạn") nên recognizer chạm của
      // DismissKeyboardArea không còn thắng arena mặc định.
      final composerFocus = await pumpChatLikeScreen(
        tester,
        content: AlwaysDraggableFill(
          child: Center(
            child: GestureDetector(
              onTap: () {},
              child: const Text('Mời thêm bạn vào nhóm'),
            ),
          ),
        ),
      );

      // when — vuốt xuống từ giữa thẻ, vượt qua mép trên bàn phím (y = 300)
      final cardCenter = tester.getCenter(find.text('Mời thêm bạn vào nhóm'));
      await dragFrom(tester, cardCenter, const Offset(0, 250));

      // then
      expect(composerFocus.hasFocus, isFalse);
    });

    testWidgets('Ngón tay dừng TRƯỚC vùng bàn phím → GIỮ bàn phím', (
      tester,
    ) async {
      // given — người dùng chỉ liếc lại vài tin phía trên, vẫn đang gõ dở
      final composerFocus = await pumpChatLikeScreen(
        tester,
        content: buildMessageList(),
      );

      // when — vuốt xuống nhưng dừng ở y ≈ 250, chưa chạm mép bàn phím
      await dragFrom(tester, const Offset(400, 100), const Offset(0, 150));

      // then
      expect(composerFocus.hasFocus, isTrue);
      expect(
        250,
        lessThan(keyboardTop),
        reason:
            'điểm kết thúc phải nằm trên mép bàn phím thì test mới có nghĩa',
      );
    });

    testWidgets('Vuốt LÊN, kể cả quãng dài → GIỮ bàn phím', (tester) async {
      // given — đã cuộn lên giữa danh sách để còn chỗ vuốt ngược xuống đáy
      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      final composerFocus = await pumpChatLikeScreen(
        tester,
        content: buildMessageList(controller: scrollController),
      );
      scrollController.jumpTo(600);
      await tester.pumpAndSettle();

      // when — vuốt từ dưới lên
      await dragFrom(tester, const Offset(400, 250), const Offset(0, -200));

      // then
      expect(composerFocus.hasFocus, isTrue);
    });

    testWidgets('Cuộn tiếp do quán tính sau khi thả → GIỮ bàn phím', (
      tester,
    ) async {
      // given — chỉ thao tác còn chạm màn hình mới được coi là ý định của
      // người dùng; quán tính bay qua vùng bàn phím thì không tính
      final composerFocus = await pumpChatLikeScreen(
        tester,
        content: buildMessageList(),
      );

      // when — hất nhẹ rồi thả sớm, ngón tay chưa chạm vùng bàn phím
      await tester.fling(find.byType(ListView), const Offset(0, 100), 1200);
      await tester.pumpAndSettle();

      // then
      expect(composerFocus.hasFocus, isTrue);
    });

    testWidgets('Cuộn bằng code (nhảy tới tin ghim) → GIỮ bàn phím', (
      tester,
    ) async {
      // given
      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      final composerFocus = await pumpChatLikeScreen(
        tester,
        content: buildMessageList(controller: scrollController),
      );

      // when
      scrollController.jumpTo(600);
      await tester.pumpAndSettle();

      // then
      expect(composerFocus.hasFocus, isTrue);
    });

    testWidgets('Bàn phím đang đóng → vuốt xuống không gây tác dụng phụ', (
      tester,
    ) async {
      // given — không có bàn phím thì không có mốc nào để chạm tới
      final composerFocus = await pumpChatLikeScreen(
        tester,
        content: buildMessageList(),
        withKeyboard: false,
      );

      // when
      await dragFrom(tester, const Offset(400, 100), const Offset(0, 400));

      // then — không crash, focus không bị đụng tới ngoài ý muốn
      expect(composerFocus.hasFocus, isTrue);
    });
  });

  group('DismissKeyboardArea — chạm', () {
    testWidgets('Chạm vào vùng nội dung → ẩn bàn phím', (tester) async {
      // given
      final composerFocus = await pumpChatLikeScreen(
        tester,
        content: const SizedBox.expand(child: Text('danh sách tin nhắn')),
      );

      // when
      await tester.tap(find.text('danh sách tin nhắn'));
      await tester.pump();

      // then
      expect(composerFocus.hasFocus, isFalse);
    });

    testWidgets('Chạm vào widget con có onTap → con vẫn nhận tap', (
      tester,
    ) async {
      // given — bubble tin nhắn có hành động riêng (mở ảnh, mở link)
      var bubbleTapCount = 0;
      await pumpChatLikeScreen(
        tester,
        content: Center(
          child: GestureDetector(
            onTap: () => bubbleTapCount++,
            child: const SizedBox(
              width: 120,
              height: 40,
              child: Text('bubble'),
            ),
          ),
        ),
      );

      // when
      await tester.tap(find.text('bubble'));
      await tester.pump();

      // then — con thắng gesture arena; lớp ngoài không cướp tap
      expect(bubbleTapCount, 1);
    });

    testWidgets('Nhấn giữ widget con → long-press của con vẫn chạy', (
      tester,
    ) async {
      // given — long-press mở menu ngữ cảnh tin nhắn (ghim, thu hồi…)
      var longPressCount = 0;
      await pumpChatLikeScreen(
        tester,
        content: Center(
          child: GestureDetector(
            onLongPress: () => longPressCount++,
            child: const SizedBox(
              width: 120,
              height: 40,
              child: Text('bubble'),
            ),
          ),
        ),
      );

      // when
      await tester.longPress(find.text('bubble'));
      await tester.pump();

      // then
      expect(longPressCount, 1);
    });
  });

  group('DismissKeyboardArea — vuốt xuống chạm panel dưới ô soạn', () {
    // Lưới tiện ích cao 320 → mép trên panel nằm ở y = 280.
    const panelHeight = 320.0;
    const panelTop = 600.0 - panelHeight;

    testWidgets('Ngón tay xuống tới vùng lưới tiện ích → đóng lưới', (
      tester,
    ) async {
      // given — bàn phím đã thu, lưới tiện ích đang chiếm chỗ của nó
      var dismissCount = 0;
      await pumpChatLikeScreen(
        tester,
        content: buildMessageList(),
        withKeyboard: false,
        openPanelHeight: () => panelHeight,
        onDismissPanel: () => dismissCount++,
      );

      // when — vuốt từ vùng tin nhắn xuống quá mép trên lưới (y = 280)
      await dragFrom(tester, const Offset(400, 100), const Offset(0, 250));

      // then
      expect(dismissCount, greaterThan(0));
    });

    testWidgets('Ngón tay dừng TRƯỚC vùng lưới → giữ lưới', (tester) async {
      // given
      var dismissCount = 0;
      await pumpChatLikeScreen(
        tester,
        content: buildMessageList(),
        withKeyboard: false,
        openPanelHeight: () => panelHeight,
        onDismissPanel: () => dismissCount++,
      );

      // when — dừng ở y ≈ 250, chưa chạm mép lưới
      await dragFrom(tester, const Offset(400, 100), const Offset(0, 150));

      // then
      expect(dismissCount, 0);
      expect(
        250,
        lessThan(panelTop),
        reason: 'điểm kết thúc phải nằm trên mép lưới thì test mới có nghĩa',
      );
    });

    testWidgets('Không panel nào mở → vuốt xuống không gọi đóng', (
      tester,
    ) async {
      var dismissCount = 0;
      await pumpChatLikeScreen(
        tester,
        content: buildMessageList(),
        withKeyboard: false,
        openPanelHeight: () => 0,
        onDismissPanel: () => dismissCount++,
      );

      await dragFrom(tester, const Offset(400, 100), const Offset(0, 400));

      expect(dismissCount, 0);
    });

    testWidgets(
      'Bàn phím đang hiện → vuốt xuống ẩn bàn phím, không đụng panel',
      (tester) async {
        // given — hai mốc chồng nhau; bàn phím được ưu tiên vì nó đang che màn
        var dismissCount = 0;
        final composerFocus = await pumpChatLikeScreen(
          tester,
          content: buildMessageList(),
          openPanelHeight: () => panelHeight,
          onDismissPanel: () => dismissCount++,
        );

        await dragFrom(tester, const Offset(400, 100), const Offset(0, 250));

        expect(composerFocus.hasFocus, isFalse);
        expect(dismissCount, 0);
      },
    );
  });
}
