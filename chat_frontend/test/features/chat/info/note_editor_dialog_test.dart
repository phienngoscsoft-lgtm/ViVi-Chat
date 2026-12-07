import 'package:chat_frontend/features/chat/info/note_editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 027 — hộp thoại soạn ghi chú (khuôn Zalo: nội dung + ô tick ghim).
void main() {
  /// Mở hộp thoại và giữ lại kết quả nó trả về.
  Future<_Opened> openEditor(
    WidgetTester tester, {
    String? initialContent,
    bool initialPinned = false,
  }) async {
    final opened = _Opened();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                opened.result = await showNoteEditor(
                  context,
                  initialContent: initialContent,
                  initialPinned: initialPinned,
                );
                opened.closed = true;
              },
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    return opened;
  }

  group('Tạo ghi chú', () {
    testWidgets('Hiện đủ tiêu đề, nhãn nội dung, gợi ý nhập và ô tick ghim', (
      tester,
    ) async {
      await openEditor(tester);

      expect(find.text('Tạo ghi chú'), findsWidgets);
      expect(find.text('Nội dung'), findsOneWidget);
      expect(find.text('Nhập nội dung hoặc dán liên kết'), findsOneWidget);
      expect(find.text('Ghim ghi chú hội thoại'), findsOneWidget);
      expect(find.text('Hủy'), findsOneWidget);
    });

    testWidgets('Ô nội dung trống → nút tạo bị vô hiệu hoá', (tester) async {
      await openEditor(tester);

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('Nhập nội dung → nút tạo bật, trả về nội dung đã cắt khoảng '
        'trắng và pinned=false', (tester) async {
      final opened = await openEditor(tester);

      await tester.enterText(find.byType(TextField), '  Nhớ mang laptop  ');
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();

      expect(opened.closed, isTrue);
      expect(opened.result?.content, 'Nhớ mang laptop');
      expect(opened.result?.pinned, isFalse);
    });

    testWidgets('Tick "Ghim ghi chú hội thoại" → trả về pinned=true', (
      tester,
    ) async {
      final opened = await openEditor(tester);

      await tester.enterText(find.byType(TextField), 'Ghim cái này');
      await tester.tap(find.text('Ghim ghi chú hội thoại'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();

      expect(opened.result?.pinned, isTrue);
    });

    testWidgets('Chạm Huỷ → trả về null, không tạo gì', (tester) async {
      final opened = await openEditor(tester);

      await tester.enterText(find.byType(TextField), 'Bỏ giữa chừng');
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();

      expect(opened.closed, isTrue);
      expect(opened.result, isNull);
    });
  });

  group('Sửa ghi chú', () {
    testWidgets('Mở với nội dung sẵn có → tiêu đề đổi, ô nhập điền sẵn', (
      tester,
    ) async {
      await openEditor(tester, initialContent: 'Bản đầu');

      expect(find.text('Sửa ghi chú'), findsOneWidget);
      expect(find.text('Lưu ghi chú'), findsOneWidget);
      expect(find.text('Bản đầu'), findsOneWidget);
    });

    testWidgets(
      'Ghi chú đang ghim → ô tick bật sẵn, bỏ tick trả pinned=false',
      (tester) async {
        final opened = await openEditor(
          tester,
          initialContent: 'Đang ghim',
          initialPinned: true,
        );

        expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);

        await tester.tap(find.text('Ghim ghi chú hội thoại'));
        await tester.pump();
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();

        expect(opened.result?.pinned, isFalse);
        expect(opened.result?.content, 'Đang ghim');
      },
    );
  });
}

/// Giữ kết quả `showNoteEditor` trả về để test đọc lại sau khi hộp thoại đóng.
class _Opened {
  NoteDraft? result;
  bool closed = false;
}
