import 'dart:typed_data';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/personal_sticker_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements ApiClient {}

/// Feature 039 — khoá đường dẫn API và cách đọc phản hồi của "Sticker của tôi".
void main() {
  late _MockApiClient api;
  late PersonalStickerRepository repo;

  const quotaJson = {
    'maxActive': 100,
    'activeCount': 1,
    'dailyLimit': 30,
    'usedToday': 2,
  };
  const stickerJson = {
    'id': 'ps_01',
    'url': 'https://chat.test/chat-attachments/sticker/personal/abc.png',
    'mime': 'image/png',
    'width': 512,
    'height': 384,
    'personal': true,
  };

  setUp(() {
    api = _MockApiClient();
    repo = PersonalStickerRepository(api);
  });

  test('listMine đọc danh sách sticker cá nhân và hạn mức', () async {
    when(() => api.get(any())).thenAnswer(
      (_) async => {
        'items': [stickerJson],
        'quota': quotaJson,
      },
    );

    final collection = await repo.listMine();

    verify(() => api.get('/api/stickers/mine')).called(1);
    expect(collection.items.single.id, 'ps_01');
    expect(collection.items.single.personal, isTrue);
    expect(collection.quota.usedToday, 2);
    expect(collection.quota.isFull, isFalse);
  });

  test(
    'create gửi multipart field "file" và đọc alreadyInCollection',
    () async {
      when(
        () => api.postMultipart(any(), any(), filename: any(named: 'filename')),
      ).thenAnswer(
        (_) async => {
          'sticker': stickerJson,
          'alreadyInCollection': true,
          'quota': quotaJson,
        },
      );

      final result = await repo.create(
        Uint8List.fromList([1, 2, 3]),
        fileName: 'sticker.png',
      );

      verify(
        () => api.postMultipart('/api/stickers/mine', [
          1,
          2,
          3,
        ], filename: 'sticker.png'),
      ).called(1);
      expect(result.alreadyInCollection, isTrue);
      expect(result.sticker.width, 512);
    },
  );

  test('saveFromMessage gửi messageId tới from-message', () async {
    when(() => api.post(any(), body: any(named: 'body'))).thenAnswer(
      (_) async => {
        'sticker': stickerJson,
        'alreadyInCollection': false,
        'quota': quotaJson,
      },
    );

    await repo.saveFromMessage('m_42');

    verify(
      () => api.post(
        '/api/stickers/mine/from-message',
        body: {'messageId': 'm_42'},
      ),
    ).called(1);
  });

  test('delete gọi DELETE đúng id', () async {
    when(() => api.delete(any())).thenAnswer((_) async => null);

    await repo.delete('ps_01');

    verify(() => api.delete('/api/stickers/mine/ps_01')).called(1);
  });

  test('Hạn mức: đủ trần và hết lượt được nhận diện', () async {
    when(() => api.get(any())).thenAnswer(
      (_) async => {
        'items': [],
        'quota': {
          'maxActive': 100,
          'activeCount': 100,
          'dailyLimit': 30,
          'usedToday': 30,
        },
      },
    );

    final quota = (await repo.listMine()).quota;

    expect(quota.isFull, isTrue);
    expect(quota.isDailyLimitReached, isTrue);
  });
}
