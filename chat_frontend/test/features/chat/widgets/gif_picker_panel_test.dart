import 'package:chat_frontend/data/gif_repository.dart';
import 'package:chat_frontend/data/models/gif_item.dart';
import 'package:chat_frontend/features/chat/widgets/gif_picker_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _MockGifRepository extends Mock implements GifRepository {}

GifItem _gif(String slug) => GifItem(
  slug: slug,
  title: slug,
  previewUrl: 'https://example.test/$slug.gif',
  previewWidth: 220,
  previewHeight: 165,
);

void main() {
  late _MockGifRepository repository;

  setUp(() {
    repository = _MockGifRepository();
  });

  Future<void> pumpPanel(
    WidgetTester tester, {
    ValueChanged<GifItem>? onPickGif,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [gifRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: SizedBox(
              height: 400,
              child: GifPickerPanel(onPickGif: onPickGif ?? (_) {}),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  group('Mở tab GIF', () {
    testWidgets('Mở lần đầu → hiện GIF thịnh hành, chưa gọi tìm kiếm', (
      tester,
    ) async {
      when(() => repository.trending(page: any(named: 'page'))).thenAnswer(
        (_) async => GifPage(items: [_gif('a')], page: 1, hasNext: false),
      );

      await pumpPanel(tester);
      await tester.pump();

      verify(() => repository.trending(page: 1)).called(1);
      verifyNever(() => repository.search(any(), page: any(named: 'page')));
    });

    testWidgets('Kho GIF lỗi → hiện thông báo kèm nút thử lại', (tester) async {
      when(
        () => repository.trending(page: any(named: 'page')),
      ).thenThrow(Exception('mạng hỏng'));

      await pumpPanel(tester);
      await tester.pump();

      expect(find.text('Không tải được GIF, thử lại nhé'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
    });

    testWidgets('Không có kết quả nào → báo rỗng thay vì lưới trắng', (
      tester,
    ) async {
      when(
        () => repository.trending(page: any(named: 'page')),
      ).thenAnswer((_) async => GifPage.empty);

      await pumpPanel(tester);
      await tester.pump();

      expect(find.text('Chưa có GIF nào'), findsOneWidget);
    });

    testWidgets('Luôn ghi nguồn KLIPY như điều kiện dùng API yêu cầu', (
      tester,
    ) async {
      when(
        () => repository.trending(page: any(named: 'page')),
      ).thenAnswer((_) async => GifPage.empty);

      await pumpPanel(tester);
      await tester.pump();

      expect(find.text('GIF bởi KLIPY'), findsOneWidget);
    });
  });

  group('Tìm kiếm', () {
    testWidgets('Gõ từ khoá → chờ hết debounce mới gọi tìm kiếm một lần', (
      tester,
    ) async {
      when(
        () => repository.trending(page: any(named: 'page')),
      ).thenAnswer((_) async => GifPage.empty);
      when(() => repository.search(any(), page: any(named: 'page'))).thenAnswer(
        (_) async => GifPage(items: [_gif('meo')], page: 1, hasNext: false),
      );

      await pumpPanel(tester);
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'mèo');
      // Chưa hết debounce: gõ tiếp không được tạo thêm request.
      await tester.pump(const Duration(milliseconds: 100));
      verifyNever(() => repository.search(any(), page: any(named: 'page')));

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      verify(() => repository.search('mèo', page: 1)).called(1);
    });

    testWidgets('Tìm không ra → báo rõ là không có kết quả phù hợp', (
      tester,
    ) async {
      when(
        () => repository.trending(page: any(named: 'page')),
      ).thenAnswer((_) async => GifPage.empty);
      when(
        () => repository.search(any(), page: any(named: 'page')),
      ).thenAnswer((_) async => GifPage.empty);

      await pumpPanel(tester);
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'xyzzy');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.text('Không tìm thấy GIF phù hợp'), findsOneWidget);
    });
  });

  group('Chọn GIF', () {
    testWidgets('Chạm một ô → báo slug lên trên để màn chat gửi đi', (
      tester,
    ) async {
      when(() => repository.trending(page: any(named: 'page'))).thenAnswer(
        (_) async =>
            GifPage(items: [_gif('hello-hi-662')], page: 1, hasNext: false),
      );
      final picked = <String>[];

      await pumpPanel(tester, onPickGif: (gif) => picked.add(gif.slug));
      await tester.pump();

      await tester.tap(find.byType(InkWell).first);
      await tester.pump();

      expect(picked, ['hello-hi-662']);
    });
  });
}
