import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/gif_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements ApiClient {}

/// Tab GIF gọi backend chứ không gọi thẳng kho GIF ngoài — test này khoá lại
/// đường dẫn và cách đọc phản hồi.
void main() {
  late _MockApiClient api;
  late GifRepository repo;

  setUp(() {
    api = _MockApiClient();
    repo = GifRepository(api);
  });

  group('Duyệt và tìm', () {
    test('trending gọi đúng path kèm số trang và parse danh sách', () async {
      when(() => api.get(any())).thenAnswer(
        (_) async => {
          'items': [
            {
              'slug': 'hello-hi-662',
              'title': 'Hello',
              'previewUrl': 'https://static.klipy.test/sm.gif',
              'previewWidth': 220,
              'previewHeight': 165,
            },
          ],
          'page': 2,
          'hasNext': true,
        },
      );

      final page = await repo.trending(page: 2);

      verify(() => api.get('/api/gifs/trending?page=2')).called(1);
      expect(page.items.single.slug, 'hello-hi-662');
      expect(page.hasNext, isTrue);
      expect(
        page.items.single.aspectRatio,
        closeTo(220 / 165, 0.001),
        reason: 'lưới cần tỉ lệ thật để không bóp méo ảnh',
      );
    });

    test('search encode từ khoá có dấu vào query string', () async {
      when(
        () => api.get(any()),
      ).thenAnswer((_) async => {'items': [], 'page': 1, 'hasNext': false});

      await repo.search('mèo cười');

      verify(
        () => api.get('/api/gifs/search?q=m%C3%A8o+c%C6%B0%E1%BB%9Di&page=1'),
      ).called(1);
    });

    test(
      'thiếu kích thước xem trước → coi như ảnh vuông, không chia cho 0',
      () async {
        when(() => api.get(any())).thenAnswer(
          (_) async => {
            'items': [
              {'slug': 'a', 'previewUrl': 'https://static.klipy.test/a.gif'},
            ],
            'page': 1,
            'hasNext': false,
          },
        );

        final page = await repo.trending();

        expect(page.items.single.aspectRatio, 1);
        expect(page.items.single.title, '');
      },
    );
  });

  group('Chọn GIF để gửi', () {
    test(
      'importGif POST theo slug và trả attachment đã nằm trong kho hệ thống',
      () async {
        when(() => api.post(any())).thenAnswer(
          (_) async => {
            'id': 'att_1',
            'url': 'https://storage.test/att_1.gif',
            'mime': 'image/gif',
            'size': 314884,
            'name': 'hello-hi-662.gif',
            'width': 220,
            'height': 220,
          },
        );

        final attachment = await repo.importGif('hello-hi-662');

        verify(() => api.post('/api/gifs/hello-hi-662/import')).called(1);
        expect(attachment.id, 'att_1');
        expect(attachment.mime, 'image/gif');
      },
    );

    test('slug có ký tự đặc biệt → encode vào path, không vỡ URL', () async {
      when(() => api.post(any())).thenAnswer(
        (_) async => {
          'id': 'att_2',
          'url': 'https://storage.test/att_2.gif',
          'mime': 'image/gif',
          'size': 1,
        },
      );

      await repo.importGif('a b/c');

      verify(() => api.post('/api/gifs/a%20b%2Fc/import')).called(1);
    });
  });

  group('Tính năng chưa được bật', () {
    test(
      'backend trả enabled=false → chỉ hỏi một lần rồi nhớ trong phiên',
      () async {
        when(
          () => api.get('/api/gifs/config'),
        ).thenAnswer((_) async => {'enabled': false});

        expect(await repo.isEnabled(), isFalse);
        expect(await repo.isEnabled(), isFalse);

        verify(() => api.get('/api/gifs/config')).called(1);
      },
    );

    test('gọi config lỗi → coi như tắt, không ném ra ngoài UI', () async {
      when(
        () => api.get('/api/gifs/config'),
      ).thenThrow(ApiException(503, 'GIF_DISABLED', 'chưa cấu hình'));

      expect(await repo.isEnabled(), isFalse);
    });
  });
}
