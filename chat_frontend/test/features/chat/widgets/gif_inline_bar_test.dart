import 'package:chat_frontend/data/gif_repository.dart';
import 'package:chat_frontend/data/models/gif_item.dart';
import 'package:chat_frontend/features/chat/widgets/gif_inline_bar.dart';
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

  /// Dựng dải GIF với [query] cố định; đổi từ khoá bằng cách gọi [rebuild].
  Future<Future<void> Function(String)> pumpBar(
    WidgetTester tester, {
    String query = '',
    ValueChanged<GifItem>? onPickGif,
    ValueChanged<String>? onPickKeyword,
  }) async {
    Widget build(String q) => ProviderScope(
      overrides: [gifRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: GifInlineBar(
              query: q,
              onPickGif: onPickGif ?? (_) {},
              onPickKeyword: onPickKeyword ?? (_) {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(build(query));
    await tester.pump();
    return (String next) async => tester.pumpWidget(build(next));
  }

  group('Mở dải GIF', () {
    testWidgets('Chưa gõ từ khoá → hiện GIF thịnh hành, không gọi tìm kiếm', (
      tester,
    ) async {
      when(() => repository.trending(page: any(named: 'page'))).thenAnswer(
        (_) async => GifPage(items: [_gif('a')], page: 1, hasNext: false),
      );

      await pumpBar(tester);
      await tester.pump();

      verify(() => repository.trending(page: 1)).called(1);
      verifyNever(() => repository.search(any(), page: any(named: 'page')));
    });

    testWidgets('Luôn ghi nguồn KLIPY theo điều khoản của kho GIF', (
      tester,
    ) async {
      when(
        () => repository.trending(page: any(named: 'page')),
      ).thenAnswer((_) async => GifPage.empty);

      await pumpBar(tester);
      await tester.pump();

      expect(find.text('GIF bởi KLIPY'), findsOneWidget);
    });

    testWidgets('Kho GIF lỗi → báo lỗi kèm nút thử lại', (tester) async {
      when(
        () => repository.trending(page: any(named: 'page')),
      ).thenThrow(Exception('mạng hỏng'));

      await pumpBar(tester);
      await tester.pump();

      expect(find.text('Không tải được GIF, thử lại nhé'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
    });
  });

  group('Đổi từ khoá', () {
    testWidgets('Gõ thêm chữ → chờ hết debounce mới gọi tìm kiếm một lần', (
      tester,
    ) async {
      when(
        () => repository.trending(page: any(named: 'page')),
      ).thenAnswer((_) async => GifPage.empty);
      when(() => repository.search(any(), page: any(named: 'page'))).thenAnswer(
        (_) async => GifPage(items: [_gif('meo')], page: 1, hasNext: false),
      );

      final rebuild = await pumpBar(tester);
      await tester.pump();

      await rebuild('mè');
      await rebuild('mèo');
      // Chưa hết debounce: hai lần gõ không được tạo hai request.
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

      final rebuild = await pumpBar(tester);
      await rebuild('xyzzy');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.text('Không tìm thấy GIF phù hợp'), findsOneWidget);
    });
  });

  group('Chọn nội dung', () {
    testWidgets('Chạm một GIF → báo slug lên trên để màn chat gửi đi', (
      tester,
    ) async {
      when(() => repository.trending(page: any(named: 'page'))).thenAnswer(
        (_) async =>
            GifPage(items: [_gif('hello-hi-662')], page: 1, hasNext: false),
      );
      final picked = <String>[];

      await pumpBar(tester, onPickGif: (gif) => picked.add(gif.slug));
      await tester.pump();

      await tester.tap(find.byType(InkWell).first);
      await tester.pump();

      expect(picked, ['hello-hi-662']);
    });

    testWidgets(
      'Chạm từ khoá gợi ý → trả từ khoá cho composer ghi vào ô soạn',
      (tester) async {
        when(
          () => repository.trending(page: any(named: 'page')),
        ).thenAnswer((_) async => GifPage.empty);
        final keywords = <String>[];

        await pumpBar(tester, onPickKeyword: keywords.add);
        await tester.pump();

        await tester.tap(find.text('HIHI'));
        await tester.pump();

        // Hiển thị viết hoa nhưng truy vấn gửi đi giữ nguyên dạng thường.
        expect(keywords, ['hihi']);
      },
    );
  });
}
