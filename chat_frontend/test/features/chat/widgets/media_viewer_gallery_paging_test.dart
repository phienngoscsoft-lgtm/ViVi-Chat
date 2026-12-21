import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Danh sách ảnh của trình xem phải là TOÀN BỘ ảnh của hội thoại, không chỉ
/// những ảnh tình cờ nằm trong phần lịch sử khung chat đang giữ. Khung chat
/// đưa vào một danh sách mồi (hiện ngay) rồi trình xem tự bồi thêm bằng kho
/// phương tiện qua `loadPage`.
void main() {
  MediaGalleryItem itemOf(String id, String sender, DateTime ts) =>
      MediaGalleryItem(
        messageId: id,
        senderId: sender,
        senderName: sender,
        attachment: Attachment(
          url: 'https://cdn.test/$id.png',
          mime: 'image/png',
          size: 1024,
        ),
        ts: ts,
      );

  final newest = itemOf('m3', 'Cường', DateTime(2026, 8, 9, 21, 30));
  final middle = itemOf('m2', 'Bích', DateTime(2026, 8, 8, 10, 15));
  final oldest = itemOf('m1', 'An', DateTime(2026, 8, 1, 8, 5));

  /// Mở viewer trên màn hình rộng (sidebar chỉ hiện ở layout rộng).
  Future<void> openViewer(
    WidgetTester tester, {
    required List<MediaGalleryItem> seed,
    MediaGalleryPageLoader? loadPage,
  }) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => MediaViewer.openGallery(
                  context,
                  items: seed,
                  initialIndex: 0,
                  headerTitle: 'Công ty ABC',
                  loadPage: loadPage,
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
  }

  testWidgets(
    'Ảnh của hội thoại không có trong danh sách mồi vẫn xem được sau khi nạp kho',
    (tester) async {
      // given — khung chat chỉ đang giữ ảnh mới nhất
      await openViewer(
        tester,
        seed: [newest],
        loadPage: (before) async =>
            MediaGalleryPage(items: [newest, middle, oldest]),
      );

      // when — lùi về ảnh cũ hơn (mũi tên trái)
      await tester.tap(find.byIcon(AppIcons.previous));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // then — ảnh chỉ có trong kho vẫn mở được
      expect(find.text('Bích'), findsOneWidget);
    },
  );

  testWidgets('Nạp thêm ảnh mới hơn không làm nhảy khỏi ảnh đang xem', (
    tester,
  ) async {
    // given — mở đúng ảnh cũ nhất, kho trả về thêm 2 ảnh MỚI hơn nó
    await openViewer(
      tester,
      seed: [oldest],
      loadPage: (before) async =>
          MediaGalleryPage(items: [newest, middle, oldest]),
    );

    // then — vẫn đứng ở ảnh cũ nhất dù nó bị đẩy xuống cuối danh sách
    expect(find.text('An'), findsOneWidget);
    expect(find.text('Cường'), findsNothing);
  });

  testWidgets(
    'Xem gần hết trang → tự xin trang cũ hơn bằng con trỏ nextBefore',
    (tester) async {
      final requestedCursors = <DateTime?>[];

      await openViewer(
        tester,
        seed: [newest],
        loadPage: (before) async {
          requestedCursors.add(before);
          if (before == null) {
            return MediaGalleryPage(
              items: [newest, middle],
              nextBefore: middle.ts,
            );
          }
          return MediaGalleryPage(items: [oldest]);
        },
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(
        requestedCursors,
        [null, middle.ts],
        reason: 'Trang sau phải xin bằng con trỏ thời gian của trang trước',
      );
      expect(find.text('Cường'), findsOneWidget, reason: 'Vẫn ở ảnh đang xem');
    },
  );

  testWidgets('Kho lỗi mạng → vẫn xem được những ảnh lấy từ lịch sử', (
    tester,
  ) async {
    await openViewer(
      tester,
      seed: [newest, middle],
      loadPage: (before) async => throw Exception('mất mạng'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Cường'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Không truyền loadPage → giữ nguyên danh sách được đưa vào', (
    tester,
  ) async {
    await openViewer(tester, seed: [newest, middle]);

    await tester.tap(find.byIcon(AppIcons.previous));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Bích'), findsOneWidget);
  });
}
