import 'package:chat_frontend/features/chat/widgets/message_context_menu.dart';
import 'package:chat_frontend/features/chat/widgets/poll_context_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 026 — menu ngữ cảnh của thẻ bình chọn.
///
/// Menu này dùng chung hình học [MessageMenuLayout] với menu tin nhắn: một góc
/// menu dính đúng con trỏ, và toạ độ quy về root overlay. Trước đó menu dùng
/// `showMenu` với overlay local nên bị lệch đúng bằng bề rộng các pane bên
/// trái — lỗi đó được khoá lại bằng nhóm test "Neo vào điểm click".
void main() {
  /// Mở menu từ một màn có nút, trả về hành động người dùng chọn.
  Future<PollMenuAction?> openMenu(
    WidgetTester tester, {
    required Offset tapAt,
    bool isPinned = false,
    bool canVote = true,
    bool canClose = false,
    bool isShared = false,
  }) async {
    PollMenuAction? picked;
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Builder(
            builder: (context) => GestureDetector(
              onTap: () async {
                opened = true;
                picked = await showPollContextMenu(
                  context,
                  globalPosition: tapAt,
                  isPinned: isPinned,
                  canVote: canVote,
                  canClose: canClose,
                  isShared: isShared,
                );
              },
              child: const SizedBox.expand(
                child: ColoredBox(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(SizedBox).first);
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    return picked;
  }

  group('Danh sách mục', () {
    testWidgets('Mặc định đúng bốn mục như ảnh tham chiếu', (tester) async {
      await openMenu(tester, tapAt: const Offset(200, 200));

      expect(find.text('Bình chọn'), findsOneWidget);
      expect(find.text('Xem chi tiết'), findsOneWidget);
      expect(find.text('Ghim bình chọn'), findsOneWidget);
      expect(find.text('Chia sẻ vào nhóm'), findsOneWidget);
      expect(find.text('Kết thúc bình chọn'), findsNothing);
    });

    // Thẻ chia sẻ chỉ trỏ về bình chọn gốc: bỏ phiếu và xem danh sách người
    // bình chọn đều phải về hội thoại chứa nó (server cũng ẩn voterIds).
    testWidgets(
      'Thẻ chia sẻ → "Xem bình chọn" thay cho bỏ phiếu / xem chi tiết',
      (tester) async {
        await openMenu(tester, tapAt: const Offset(200, 200), isShared: true);

        expect(find.text('Xem bình chọn'), findsOneWidget);
        expect(find.text('Bình chọn'), findsNothing);
        expect(find.text('Xem chi tiết'), findsNothing);
        // Ghim và chia sẻ tiếp vẫn là thao tác trên TIN trong hội thoại này.
        expect(find.text('Ghim bình chọn'), findsOneWidget);
        expect(find.text('Chia sẻ vào nhóm'), findsOneWidget);
      },
    );

    testWidgets('Đã ghim → nhãn đổi thành "Bỏ ghim bình chọn"', (tester) async {
      await openMenu(tester, tapAt: const Offset(200, 200), isPinned: true);

      expect(find.text('Bỏ ghim bình chọn'), findsOneWidget);
      expect(find.text('Ghim bình chọn'), findsNothing);
    });

    testWidgets('Người tạo bình chọn chưa đóng → có mục kết thúc', (
      tester,
    ) async {
      await openMenu(tester, tapAt: const Offset(200, 200), canClose: true);

      expect(find.text('Kết thúc bình chọn'), findsOneWidget);
    });

    testWidgets('Bình chọn đã đóng → mục "Bình chọn" vô hiệu hoá', (
      tester,
    ) async {
      await openMenu(tester, tapAt: const Offset(200, 200), canVote: false);

      final item = tester.widget<InkWell>(
        find
            .ancestor(
              of: find.text('Bình chọn'),
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(item.onTap, isNull);
    });
  });

  group('Chọn hành động', () {
    testWidgets('Chạm "Xem chi tiết" trả về đúng hành động', (tester) async {
      PollMenuAction? picked;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    picked = await showPollContextMenu(
                      context,
                      globalPosition: const Offset(200, 200),
                      isPinned: false,
                      canVote: true,
                    );
                  },
                  child: const Text('mở'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem chi tiết'));
      await tester.pumpAndSettle();

      expect(picked, PollMenuAction.viewDetail);
    });
  });

  group('Menu bánh răng trong hộp thoại bình chọn', () {
    /// Hành động người dùng chọn ở lần mở menu gần nhất — gán khi menu đóng.
    PollMenuAction? picked;

    setUp(() => picked = null);

    /// Mở `showPollSettingsMenu` từ một nút giữa màn hình.
    Future<void> openSettings(
      WidgetTester tester, {
      bool isPinned = false,
      bool canTogglePin = true,
      bool canShare = true,
      bool canClose = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    picked = await showPollSettingsMenu(
                      context,
                      globalPosition: const Offset(200, 400),
                      isPinned: isPinned,
                      canTogglePin: canTogglePin,
                      canShare: canShare,
                      canClose: canClose,
                    );
                  },
                  child: const Text('bánh răng'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('bánh răng'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Đủ quyền → Bỏ ghim, Chia sẻ, Kết thúc; không có mục điều hướng',
      (tester) async {
        await openSettings(tester, isPinned: true, canClose: true);

        expect(find.text('Bỏ ghim bình chọn'), findsOneWidget);
        expect(find.text('Chia sẻ vào nhóm'), findsOneWidget);
        expect(find.text('Kết thúc bình chọn'), findsOneWidget);
        // Người dùng đang ở trong hộp thoại rồi nên không lặp lại hai mục này.
        expect(find.text('Bình chọn'), findsNothing);
        expect(find.text('Xem chi tiết'), findsNothing);
      },
    );

    testWidgets(
      'Bảng tin (không ghim mới, không chia sẻ) → chỉ còn mục kết thúc',
      (tester) async {
        await openSettings(
          tester,
          canTogglePin: false,
          canShare: false,
          canClose: true,
        );

        expect(find.text('Kết thúc bình chọn'), findsOneWidget);
        expect(find.text('Ghim bình chọn'), findsNothing);
        expect(find.text('Chia sẻ vào nhóm'), findsNothing);
      },
    );

    testWidgets('Chạm "Kết thúc bình chọn" trả về đúng hành động', (
      tester,
    ) async {
      await openSettings(tester, canClose: true);

      await tester.tap(find.text('Kết thúc bình chọn'));
      await tester.pumpAndSettle();

      expect(picked, PollMenuAction.closePoll);
    });
  });

  group('Neo vào điểm click', () {
    // Bấm gần mép phải: menu phải bung sang TRÁI để không tràn khỏi màn.
    testWidgets('Sát mép phải → menu bung sang trái, nằm trong màn hình', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await openMenu(tester, tapAt: const Offset(1150, 400));

      final box = tester.getRect(find.text('Xem chi tiết'));
      expect(
        box.right,
        lessThanOrEqualTo(1200),
        reason: 'menu không được tràn khỏi mép phải màn hình',
      );
    });

    // Bấm gần mép dưới: menu phải lật lên trên.
    testWidgets('Sát mép dưới → menu lật lên, không tràn khỏi đáy', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await openMenu(tester, tapAt: const Offset(400, 780));

      final box = tester.getRect(find.text('Chia sẻ vào nhóm'));
      expect(
        box.bottom,
        lessThanOrEqualTo(800),
        reason: 'menu không được tràn khỏi đáy màn hình',
      );
    });
  });
}
