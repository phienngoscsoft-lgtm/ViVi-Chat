import 'dart:async';

import 'package:chat_frontend/data/avatar_repository.dart';
import 'package:chat_frontend/data/models/profile_cover.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/profile/account_info_modal.dart';
import 'package:chat_frontend/features/profile/profile_state.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _cover = ProfileCover(
  regularUrl: 'http://localhost:9000/avatars/cover/k/720.jpg',
  largeUrl: 'http://localhost:9000/avatars/cover/k/1500.jpg',
);

const _meWithCover = AppUser(
  id: 'u_me',
  username: 'phien',
  displayName: 'Phiên',
  cover: _cover,
);

const _meWithoutCover = AppUser(
  id: 'u_me',
  username: 'phien',
  displayName: 'Phiên',
);

Future<_FakeAvatarRepository> _openMyProfile(
  WidgetTester tester, {
  required AppUser me,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final repository = _FakeAvatarRepository();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        meProvider.overrideWith(() => _FakeMeNotifier(me)),
        avatarRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => AccountInfoModal.show(context),
              child: const Text('Mở hồ sơ'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Mở hồ sơ'));
  await tester.pumpAndSettle();
  return repository;
}

void main() {
  group('Hồ sơ của tôi — ảnh bìa', () {
    testWidgets(
      'Đã có ảnh bìa → nút góc ảnh bìa mở menu "Đổi ảnh bìa" / "Gỡ ảnh bìa"',
      (tester) async {
        await _openMyProfile(tester, me: _meWithCover);

        await tester.tap(find.byTooltip('Đổi ảnh bìa'));
        await tester.pumpAndSettle();

        expect(find.text('Đổi ảnh bìa'), findsWidgets);
        expect(find.text('Gỡ ảnh bìa'), findsOneWidget);
      },
    );

    testWidgets('Chọn "Gỡ ảnh bìa" rồi xác nhận → gọi API gỡ ảnh bìa', (
      tester,
    ) async {
      // given
      final repository = await _openMyProfile(tester, me: _meWithCover);
      await tester.tap(find.byTooltip('Đổi ảnh bìa'));
      await tester.pumpAndSettle();

      // when — chọn mục trong menu, rồi nút xác nhận trong hộp thoại
      await tester.tap(find.text('Gỡ ảnh bìa'));
      await tester.pumpAndSettle();
      expect(find.text('Gỡ ảnh bìa?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Gỡ ảnh bìa'));
      await tester.pumpAndSettle();

      // then
      expect(repository.deleteCoverCalls, 1);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('Huỷ hộp thoại xác nhận → không gọi API gỡ ảnh bìa', (
      tester,
    ) async {
      final repository = await _openMyProfile(tester, me: _meWithCover);
      await tester.tap(find.byTooltip('Đổi ảnh bìa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gỡ ảnh bìa'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hủy').last);
      await tester.pumpAndSettle();

      expect(repository.deleteCoverCalls, 0);
    });

    testWidgets(
      'Chưa có ảnh bìa → nút góc ảnh bìa không có menu "Gỡ ảnh bìa"',
      (tester) async {
        await _openMyProfile(tester, me: _meWithoutCover);

        expect(find.byTooltip('Đổi ảnh bìa'), findsOneWidget);
        expect(find.text('Gỡ ảnh bìa'), findsNothing);
      },
    );
  });
}

class _FakeMeNotifier extends MeNotifier {
  _FakeMeNotifier(this._user);

  final AppUser _user;

  @override
  FutureOr<AppUser> build() => _user;
}

class _FakeAvatarRepository implements AvatarRepository {
  int deleteCoverCalls = 0;

  @override
  Future<void> deleteMyCover() async => deleteCoverCalls++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
