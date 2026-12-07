import 'package:chat_frontend/data/models/note.dart';
import 'package:chat_frontend/features/chat/info/note_view_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 027 — hộp thoại xem ghi chú, mở từ băng ghim đầu khung chat hoặc từ
/// thẻ ghi chú trong Bảng tin.
void main() {
  Note noteOf({String content = 'HAHAHAH', bool edited = false}) => Note(
    id: 'note_1',
    conversationId: 'c_1',
    creatorId: 'u_author',
    creatorDisplayName: 'Ngô Văn Phiên',
    content: content,
    createdAt: DateTime.now()
        .copyWith(hour: 8, minute: 21)
        .millisecondsSinceEpoch,
    updatedAt: 0,
    edited: edited,
    pinned: true,
  );

  /// Mở hộp thoại và giữ lại hành động nó trả về.
  Future<_Opened> openViewer(
    WidgetTester tester, {
    required Note note,
    bool canEdit = true,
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
                opened.action = await showNoteViewer(
                  context,
                  note: note,
                  canEdit: canEdit,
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

  testWidgets('Hiện tiêu đề, dòng "Tạo bởi … - giờ" và nội dung ghi chú', (
    tester,
  ) async {
    await openViewer(tester, note: noteOf());

    expect(find.text('Ghi chú'), findsOneWidget);
    expect(find.text('Tạo bởi Ngô Văn Phiên - 08:21 Hôm nay'), findsOneWidget);
    expect(find.text('HAHAHAH'), findsOneWidget);
    expect(find.text('Đóng'), findsOneWidget);
    expect(find.text('Sửa'), findsOneWidget);
  });

  testWidgets('Ghi chú đã chỉnh sửa → dòng thông tin có thêm nhãn', (
    tester,
  ) async {
    await openViewer(tester, note: noteOf(edited: true));

    expect(
      find.text('Tạo bởi Ngô Văn Phiên - 08:21 Hôm nay · đã chỉnh sửa'),
      findsOneWidget,
    );
  });

  testWidgets('Chạm "Đóng" → đóng hộp thoại, không trả hành động nào', (
    tester,
  ) async {
    final opened = await openViewer(tester, note: noteOf());

    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    expect(opened.closed, isTrue);
    expect(opened.action, isNull);
  });

  testWidgets('Chạm "Sửa" → trả NoteViewAction.edit cho caller mở soạn thảo', (
    tester,
  ) async {
    final opened = await openViewer(tester, note: noteOf());

    await tester.tap(find.text('Sửa'));
    await tester.pumpAndSettle();

    expect(opened.action, NoteViewAction.edit);
  });

  testWidgets('Không phải tác giả → ẩn nút "Sửa", vẫn đọc và sao chép được', (
    tester,
  ) async {
    await openViewer(tester, note: noteOf(), canEdit: false);

    expect(find.text('Sửa'), findsNothing);
    expect(find.text('Đóng'), findsOneWidget);
    expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
  });

  testWidgets('Chạm nút sao chép → nội dung ghi chú vào clipboard', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await openViewer(tester, note: noteOf(content: 'Mật khẩu wifi: 12345678'));

    await tester.tap(find.byIcon(Icons.copy_rounded));
    await tester.pumpAndSettle();

    expect(copied, 'Mật khẩu wifi: 12345678');

    // Toast "Đã sao chép" tự tắt sau 2s — chờ hết để không còn timer treo.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}

class _Opened {
  NoteViewAction? action;
  bool closed = false;
}
