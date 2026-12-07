import 'package:chat_frontend/data/models/user_presence.dart';
import 'package:chat_frontend/data/presence_repository.dart';
import 'package:chat_frontend/features/chat/state/user_presence_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockPresenceRepository extends Mock implements PresenceRepository {}

void main() {
  const an = 'u_an';
  const binh = 'u_binh';
  const chuKy = Duration(milliseconds: 40);

  late _MockPresenceRepository repository;
  late List<List<String>> yeuCauDaGui;

  setUp(() {
    repository = _MockPresenceRepository();
    yeuCauDaGui = [];
    when(() => repository.fetchPresence(any())).thenAnswer((invocation) async {
      final userIds = invocation.positionalArguments.first as List<String>;
      yeuCauDaGui.add(userIds);
      return PresenceSnapshot(
        presenceByUserId: {
          for (final id in userIds)
            id: UserPresence(
              online: true,
              lastActiveAt: DateTime.now().toUtc(),
            ),
        },
        serverTime: DateTime.now().toUtc(),
      );
    });
  });

  UserPresenceNotifier taoNotifier() => UserPresenceNotifier(
    repository: repository,
    refreshInterval: chuKy,
    // AppLifecycleListener cần binding thật; các test vòng đời tự gọi tay.
    listenToAppLifecycle: false,
  );

  group('Một nguồn phát duy nhất', () {
    test(
      'Nhiều người cùng được theo dõi → mỗi chu kỳ chỉ MỘT yêu cầu chứa tất cả',
      () async {
        // SC-006: màn hình 50 người chỉ sinh 1 yêu cầu, không phải 50
        final notifier = taoNotifier();
        notifier.watch(an);
        notifier.watch(binh);
        await Future<void>.delayed(chuKy * 2.5);
        notifier.dispose();

        expect(
          yeuCauDaGui.every((ids) => ids.toSet().containsAll({an, binh})),
          isTrue,
          reason: 'mọi yêu cầu phải hỏi gộp cả hai người',
        );
        expect(
          yeuCauDaGui.length,
          lessThanOrEqualTo(4),
          reason: 'số yêu cầu bám theo số chu kỳ, không bám theo số người',
        );
      },
    );

    test(
      'Người đầu tiên được theo dõi → hỏi ngay, không chờ hết chu kỳ',
      () async {
        final notifier = taoNotifier();
        notifier.watch(an);
        await Future<void>.delayed(Duration.zero);
        notifier.dispose();

        expect(yeuCauDaGui, isNotEmpty);
      },
    );
  });

  group('Đếm tham chiếu', () {
    test('Hai chỗ cùng theo dõi, một chỗ rời → vẫn còn theo dõi', () async {
      final notifier = taoNotifier();
      notifier.watch(an);
      notifier.watch(an);
      yeuCauDaGui.clear();

      notifier.unwatch(an);
      await Future<void>.delayed(chuKy * 1.5);
      notifier.dispose();

      expect(
        yeuCauDaGui.any((ids) => ids.contains(an)),
        isTrue,
        reason: 'chỗ còn lại vẫn đang cần trạng thái của người này',
      );
    });

    test('Chỗ cuối cùng rời đi → ngừng hỏi hẳn', () async {
      final notifier = taoNotifier();
      notifier.watch(an);
      await Future<void>.delayed(Duration.zero);
      notifier.unwatch(an);
      yeuCauDaGui.clear();

      await Future<void>.delayed(chuKy * 3);
      notifier.dispose();

      expect(yeuCauDaGui, isEmpty);
    });
  });

  group('Chống hiển thị sai', () {
    test('Yêu cầu lỗi → giữ nguyên trạng thái đang hiển thị', () async {
      // FR-017: một lần mạng chập không được làm cả danh sách nhảy sang
      // "Không hoạt động" — sai kiểu đó còn tệ hơn chậm một nhịp
      final notifier = taoNotifier();
      notifier.watch(an);
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.isOnline(an), isTrue);

      when(
        () => repository.fetchPresence(any()),
      ).thenThrow(Exception('mất mạng'));
      await Future<void>.delayed(chuKy * 2);

      expect(notifier.state.isOnline(an), isTrue);
      notifier.dispose();
    });

    test('clearAll khi đổi tài khoản → xoá sạch và ngừng hỏi', () async {
      // FR-016: trạng thái tài khoản cũ không được rò sang tài khoản mới
      final notifier = taoNotifier();
      notifier.watch(an);
      await Future<void>.delayed(Duration.zero);

      notifier.clearAll();
      yeuCauDaGui.clear();
      await Future<void>.delayed(chuKy * 3);

      expect(notifier.state, isEmpty);
      expect(yeuCauDaGui, isEmpty);
      notifier.dispose();
    });

    test(
      'Gợi ý online từ realtime → bật ngay cho người đang được theo dõi',
      () async {
        // FR-015: gợi ý lạc quan cho cảm giác nhanh; máy chủ vẫn quyết ở lần sau
        when(() => repository.fetchPresence(any())).thenAnswer(
          (_) async => PresenceSnapshot(
            presenceByUserId: const {an: UserPresence(online: false)},
            serverTime: DateTime.now().toUtc(),
          ),
        );
        final notifier = taoNotifier();
        notifier.watch(an);
        await Future<void>.delayed(Duration.zero);
        expect(notifier.state.isOnline(an), isFalse);

        notifier.hintOnline(an);

        expect(notifier.state.isOnline(an), isTrue);
        notifier.dispose();
      },
    );

    test('Gợi ý online cho người KHÔNG được theo dõi → bỏ qua', () async {
      final notifier = taoNotifier();

      notifier.hintOnline(binh);

      expect(notifier.state, isEmpty);
      notifier.dispose();
    });
  });

  group('Bù lệch đồng hồ', () {
    test('Máy chủ nhanh hơn thiết bị → serverNow bám theo giờ máy chủ', () async {
      // FR-010: mốc phải diễn giải theo giờ máy chủ, không theo đồng hồ thiết bị
      final gioMayChu = DateTime.now().toUtc().add(const Duration(minutes: 10));
      when(() => repository.fetchPresence(any())).thenAnswer(
        (_) async => PresenceSnapshot(
          presenceByUserId: const {an: UserPresence(online: true)},
          serverTime: gioMayChu,
        ),
      );
      final notifier = taoNotifier();
      notifier.watch(an);
      await Future<void>.delayed(Duration.zero);

      expect(
        notifier.serverNow.difference(gioMayChu).abs(),
        lessThan(const Duration(seconds: 2)),
      );
      notifier.dispose();
    });
  });
}
