import 'package:chat_frontend/data/models/personal_sticker_collection.dart';
import 'package:chat_frontend/data/models/sticker.dart';
import 'package:chat_frontend/data/personal_sticker_repository.dart';
import 'package:chat_frontend/features/chat/sticker/personal/personal_sticker_collection_notifier.dart';
import 'package:chat_frontend/features/chat/sticker/personal/personal_sticker_errors.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockPersonalStickerRepository extends Mock
    implements PersonalStickerRepository {}

/// Feature 039 — state "Sticker của tôi": thêm lên đầu, không nhân đôi, gỡ khi
/// xoá, và không rò sang tài khoản khác.
void main() {
  late _MockPersonalStickerRepository repository;
  late StateProvider<String?> accountId;

  Sticker sticker(String id) => Sticker(
    id: id,
    url: 'https://cdn.test/sticker/personal/$id.png',
    mime: 'image/png',
    width: 512,
    height: 512,
    personal: true,
  );

  PersonalStickerQuota quota({int active = 0, int used = 0}) =>
      PersonalStickerQuota(
        maxActive: 100,
        activeCount: active,
        dailyLimit: 30,
        usedToday: used,
      );

  ProviderContainer containerFor() {
    final container = ProviderContainer(
      overrides: [
        personalStickerRepositoryProvider.overrideWithValue(repository),
        currentAccountIdProvider.overrideWith((ref) => ref.watch(accountId)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    repository = _MockPersonalStickerRepository();
    accountId = StateProvider<String?>((_) => 'u_alice');
  });

  test('Chưa đăng nhập → null, không gọi máy chủ', () async {
    final container = containerFor();
    container.read(accountId.notifier).state = null;

    expect(
      await container.read(personalStickerCollectionProvider.future),
      isNull,
    );
    verifyNever(() => repository.listMine());
  });

  test('applySaveResult: sticker mới lên đầu, hạn mức theo máy chủ', () async {
    when(() => repository.listMine()).thenAnswer(
      (_) async => PersonalStickerCollection(
        items: [sticker('a')],
        quota: quota(active: 1, used: 1),
      ),
    );
    final container = containerFor();
    await container.read(personalStickerCollectionProvider.future);

    container
        .read(personalStickerCollectionProvider.notifier)
        .applySaveResult(
          PersonalStickerSaveResult(
            sticker: sticker('b'),
            alreadyInCollection: false,
            quota: quota(active: 2, used: 2),
          ),
        );

    final state = container.read(personalStickerCollectionProvider).value!;
    expect(state.items.map((s) => s.id), ['b', 'a']);
    expect(state.quota.usedToday, 2);
  });

  test('applySaveResult "đã có": giữ nguyên vị trí, không nhân đôi', () async {
    when(() => repository.listMine()).thenAnswer(
      (_) async => PersonalStickerCollection(
        items: [sticker('a'), sticker('b')],
        quota: quota(active: 2, used: 2),
      ),
    );
    final container = containerFor();
    await container.read(personalStickerCollectionProvider.future);

    container
        .read(personalStickerCollectionProvider.notifier)
        .applySaveResult(
          PersonalStickerSaveResult(
            sticker: sticker('b'),
            alreadyInCollection: true,
            quota: quota(active: 2, used: 2),
          ),
        );

    final ids = container
        .read(personalStickerCollectionProvider)
        .value!
        .items
        .map((s) => s.id);
    expect(ids, ['a', 'b']);
  });

  test(
    'applySaveResult "đã có" nhưng máy này chưa thấy → vẫn hiện lên',
    () async {
      when(() => repository.listMine()).thenAnswer(
        (_) async => PersonalStickerCollection(
          items: [sticker('a')],
          quota: quota(active: 1),
        ),
      );
      final container = containerFor();
      await container.read(personalStickerCollectionProvider.future);

      container
          .read(personalStickerCollectionProvider.notifier)
          .applySaveResult(
            PersonalStickerSaveResult(
              sticker: sticker('tao-o-may-khac'),
              alreadyInCollection: true,
              quota: quota(active: 2),
            ),
          );

      final ids = container
          .read(personalStickerCollectionProvider)
          .value!
          .items
          .map((s) => s.id);
      expect(ids, ['tao-o-may-khac', 'a']);
    },
  );

  test('removeLocally: gỡ sticker và trừ số đang có', () async {
    when(() => repository.listMine()).thenAnswer(
      (_) async => PersonalStickerCollection(
        items: [sticker('a'), sticker('b')],
        quota: quota(active: 2, used: 2),
      ),
    );
    final container = containerFor();
    await container.read(personalStickerCollectionProvider.future);

    container
        .read(personalStickerCollectionProvider.notifier)
        .removeLocally('a');

    final state = container.read(personalStickerCollectionProvider).value!;
    expect(state.items.map((s) => s.id), ['b']);
    expect(state.quota.activeCount, 1);
    expect(state.quota.usedToday, 2, reason: 'xoá không trả lại lượt');
  });

  test('refresh lỗi mạng → giữ dữ liệu cũ thay vì xoá trắng', () async {
    when(() => repository.listMine()).thenAnswer(
      (_) async => PersonalStickerCollection(
        items: [sticker('a')],
        quota: quota(active: 1),
      ),
    );
    final container = containerFor();
    await container.read(personalStickerCollectionProvider.future);
    when(() => repository.listMine()).thenThrow(Exception('mất mạng'));

    await container.read(personalStickerCollectionProvider.notifier).refresh();

    expect(
      container.read(personalStickerCollectionProvider).value!.items.single.id,
      'a',
    );
  });

  test(
    'Đổi tài khoản → tải lại, không thấy sticker của tài khoản trước',
    () async {
      when(() => repository.listMine()).thenAnswer(
        (_) async => PersonalStickerCollection(
          items: [sticker('cua-alice')],
          quota: quota(),
        ),
      );
      final container = containerFor();
      await container.read(personalStickerCollectionProvider.future);

      when(() => repository.listMine()).thenAnswer(
        (_) async => PersonalStickerCollection(
          items: [sticker('cua-bob')],
          quota: quota(),
        ),
      );
      container.read(accountId.notifier).state = 'u_bob';

      final bobs = await container.read(
        personalStickerCollectionProvider.future,
      );
      expect(bobs!.items.single.id, 'cua-bob');
    },
  );

  group('Báo trước khi chọn ảnh (FR-022)', () {
    test('Còn chỗ và còn lượt → không chặn', () {
      expect(
        personalStickerQuotaBlockMessage(quota(active: 10, used: 3)),
        isNull,
      );
    });

    test('Đủ 100 sticker → chặn với câu "đã đủ"', () {
      expect(
        personalStickerQuotaBlockMessage(quota(active: 100)),
        contains('100'),
      );
    });

    test('Hết 30 lượt → chặn với câu "hết lượt"', () {
      expect(
        personalStickerQuotaBlockMessage(quota(active: 5, used: 30)),
        contains('30'),
      );
    });

    test('Chưa biết hạn mức → không chặn (máy chủ vẫn kiểm)', () {
      expect(personalStickerQuotaBlockMessage(null), isNull);
    });
  });
}
