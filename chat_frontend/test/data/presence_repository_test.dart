import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/presence_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements ApiClient {}

void main() {
  late _MockApiClient api;
  late PresenceRepository repository;

  setUp(() {
    api = _MockApiClient();
    repository = PresenceRepository(api);
  });

  Map<String, dynamic> responseFor(
    List<String> userIds, {
    bool online = false,
  }) {
    return {
      'items': [
        for (final id in userIds)
          {'userId': id, 'online': online, 'lastActiveAt': null},
      ],
      'serverTime': '2026-09-22T09:15:30Z',
    };
  }

  group('PresenceRepository — đọc trạng thái hoạt động (feature 036)', () {
    test(
      'Người đang online → parse đúng cờ, mốc thời gian và giờ máy chủ',
      () async {
        when(() => api.get(any())).thenAnswer(
          (_) async => {
            'items': [
              {
                'userId': 'u_an',
                'online': true,
                'lastActiveAt': '2026-09-22T09:15:22Z',
              },
            ],
            'serverTime': '2026-09-22T09:15:30Z',
          },
        );

        final snapshot = await repository.fetchPresence(['u_an']);

        expect(snapshot.presenceByUserId['u_an']!.online, isTrue);
        expect(
          snapshot.presenceByUserId['u_an']!.lastActiveAt,
          DateTime.utc(2026, 9, 22, 9, 15, 22),
        );
        expect(
          snapshot.serverTime,
          DateTime.utc(2026, 9, 22, 9, 15, 30),
          reason: 'giờ máy chủ dùng để bù lệch đồng hồ thiết bị (FR-010)',
        );
      },
    );

    test('lastActiveAt null → giữ null, không dựng mốc giả', () async {
      // FR-009: không có dữ liệu thì phải nói là không có
      when(() => api.get(any())).thenAnswer((_) async => responseFor(['u_la']));

      final snapshot = await repository.fetchPresence(['u_la']);

      expect(snapshot.presenceByUserId['u_la']!.lastActiveAt, isNull);
      expect(snapshot.presenceByUserId['u_la']!.online, isFalse);
    });

    test('Danh sách rỗng → không gọi mạng lần nào', () async {
      final snapshot = await repository.fetchPresence([]);

      verifyNever(() => api.get(any()));
      expect(snapshot.presenceByUserId, isEmpty);
    });

    test('Vượt trần id mỗi yêu cầu → chia lô và gộp kết quả', () async {
      // Backend trả 400 khi vượt trần, nên phải chia ở client thay vì để lỗi lọt ra
      final manyIds = List.generate(
        PresenceRepository.maxUserIdsPerRequest + 5,
        (i) => 'u_$i',
      );
      when(() => api.get(any())).thenAnswer((invocation) async {
        final path = invocation.positionalArguments.first as String;
        return responseFor(path.split('userIds=').last.split(','));
      });

      final snapshot = await repository.fetchPresence(manyIds);

      verify(() => api.get(any())).called(2);
      expect(snapshot.presenceByUserId.length, manyIds.length);
    });
  });
}
