import 'package:chat_frontend/data/models/avatar.dart';
import 'package:chat_frontend/features/global_search/recent_search_state.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Tìm gần đây" lưu trên máy, tách theo tài khoản.
void main() {
  const mai = RecentSearch(chatKey: 'u_mai', name: 'Mai');
  const projectRoom = RecentSearch(chatKey: 'room_1', name: 'Nhóm dự án');

  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProviderContainer containerFor(String? accountId) {
    final container = ProviderContainer(
      overrides: [currentAccountIdProvider.overrideWithValue(accountId)],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<List<RecentSearch>> rememberAll(
    ProviderContainer container,
    List<RecentSearch> opened,
  ) async {
    for (final entry in opened) {
      await container.read(recentSearchesProvider.notifier).remember(entry);
    }
    return container.read(recentSearchesProvider.future);
  }

  List<String> namesOf(List<RecentSearch> recents) => [
    for (final entry in recents) entry.name,
  ];

  test('Người/nhóm mở sau cùng đứng đầu', () async {
    final recents = await rememberAll(containerFor('alice'), [
      mai,
      projectRoom,
    ]);

    expect(namesOf(recents), ['Nhóm dự án', 'Mai']);
  });

  test('Mở lại người cũ → dời lên đầu, không lặp', () async {
    final recents = await rememberAll(containerFor('alice'), [
      mai,
      projectRoom,
      mai,
    ]);

    expect(namesOf(recents), ['Mai', 'Nhóm dự án']);
  });

  test('Quá giới hạn → bỏ mục cũ nhất', () async {
    final recents = await rememberAll(containerFor('alice'), [
      for (int i = 0; i <= kRecentSearchMaxEntries; i++)
        RecentSearch(chatKey: 'u_$i', name: 'Người $i'),
    ]);

    expect(recents, hasLength(kRecentSearchMaxEntries));
    expect(namesOf(recents), isNot(contains('Người 0')));
  });

  test('Mở lại app → còn đủ tên và ảnh; tài khoản khác không thấy', () async {
    final avatar = Avatar.singleUrl('https://example.test/mai.png');
    await rememberAll(containerFor('alice'), [
      RecentSearch(chatKey: 'u_mai', name: 'Mai', avatar: avatar),
    ]);

    final reopened = await containerFor(
      'alice',
    ).read(recentSearchesProvider.future);
    expect(reopened.single.chatKey, 'u_mai');
    expect(reopened.single.name, 'Mai');
    expect(reopened.single.avatar, avatar);
    expect(
      await containerFor('bob').read(recentSearchesProvider.future),
      isEmpty,
    );
  });

  test('Xoá một mục → chỉ mục đó mất, mở lại app vẫn mất', () async {
    final container = containerFor('alice');
    await rememberAll(container, [mai, projectRoom]);

    await container.read(recentSearchesProvider.notifier).forget('u_mai');

    final reopened = await containerFor(
      'alice',
    ).read(recentSearchesProvider.future);
    expect(namesOf(reopened), ['Nhóm dự án']);
  });
}
