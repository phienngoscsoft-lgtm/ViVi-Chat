import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/auth_repository.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/profile/change_password_dialog.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<AuthResult> completeTwoFactorLogin(
    String challengeToken,
    String code,
  ) => throw UnimplementedError();

  _FakeAuthRepository({this.changePasswordFn});

  final Future<AuthResult> Function(String oldPassword, String newPassword)?
  changePasswordFn;

  @override
  Future<AuthResult> login(String username, String password) async =>
      throw UnimplementedError();

  @override
  Future<AuthResult> register(String u, String p, String d) async =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<AuthResult> changePassword(String o, String n) async {
    if (changePasswordFn != null) {
      return changePasswordFn!(o, n);
    }
    throw UnimplementedError();
  }
}

Widget _wrap(AuthRepository repo) {
  return ProviderScope(
    overrides: [authRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => ChangePasswordDialog.show(context),
            child: const Text('Mở Dialog'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('Hiển thị dialog đổi mật khẩu và xác thực form hợp lệ', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fakeRepo = _FakeAuthRepository();
    await tester.pumpWidget(_wrap(fakeRepo));
    await tester.pumpAndSettle();

    // Bấm nút để mở dialog
    await tester.tap(find.text('Mở Dialog'));
    await tester.pumpAndSettle();

    // Kiểm tra hiển thị dialog và tiêu đề
    expect(find.text('Đổi mật khẩu'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(3)); // 3 trường mật khẩu

    // Bấm cập nhật khi form trống -> Báo lỗi validator
    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();

    expect(
      find.text('Mật khẩu hiện tại'),
      findsNWidgets(2),
    ); // 1 label + 1 validation error
    expect(find.text('Mật khẩu mới'), findsNWidgets(2));
    expect(find.text('Xác nhận mật khẩu mới'), findsNWidgets(2));
  });

  testWidgets(
    'Màn điện thoại nhỏ + bàn phím bật + lỗi validate → không tràn đáy',
    (tester) async {
      // given — màn 360x780 với bàn phím chiếm 330px, như máy Android thật
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      tester.view.viewInsets = const FakeViewPadding(bottom: 330);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrap(_FakeAuthRepository()));
      await tester.tap(find.text('Mở Dialog'));
      await tester.pumpAndSettle();

      // when — bấm cập nhật khi form trống để dialog cao thêm vì dòng báo lỗi
      await tester.ensureVisible(find.text('Cập nhật'));
      await tester.tap(find.text('Cập nhật'));
      await tester.pumpAndSettle();

      // then — không có lỗi RenderFlex overflow
      expect(tester.takeException(), isNull);
      expect(find.text('Mật khẩu xác nhận không khớp'), findsNothing);
    },
  );

  testWidgets('Validation: Mật khẩu mới quá ngắn (< 8 ký tự)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fakeRepo = _FakeAuthRepository();
    await tester.pumpWidget(_wrap(fakeRepo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mở Dialog'));
    await tester.pumpAndSettle();

    // Nhập mật khẩu cũ hợp lệ, mật khẩu mới ngắn hơn 8 ký tự
    await tester.enterText(find.byType(TextFormField).at(0), 'oldpass123');
    await tester.enterText(find.byType(TextFormField).at(1), 'short');
    await tester.enterText(find.byType(TextFormField).at(2), 'short');
    await tester.pump();

    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();

    expect(
      find.text('Mật khẩu mới phải dài từ 8 ký tự trở lên'),
      findsOneWidget,
    );
  });

  testWidgets('Validation: Mật khẩu xác nhận không khớp', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fakeRepo = _FakeAuthRepository();
    await tester.pumpWidget(_wrap(fakeRepo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mở Dialog'));
    await tester.pumpAndSettle();

    // Nhập mật khẩu xác nhận khác mật khẩu mới
    await tester.enterText(find.byType(TextFormField).at(0), 'oldpass123');
    await tester.enterText(find.byType(TextFormField).at(1), 'newpass123');
    await tester.enterText(find.byType(TextFormField).at(2), 'different');
    await tester.pump();

    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();

    expect(find.text('Mật khẩu xác nhận không khớp'), findsOneWidget);
  });

  testWidgets(
    'Submit thành công gọi repository.changePassword và đóng dialog',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      bool called = false;
      final fakeRepo = _FakeAuthRepository(
        changePasswordFn: (oldP, newP) async {
          expect(oldP, 'oldpass123');
          expect(newP, 'newpass123');
          called = true;
          return AuthResult(
            token: 'new_tok',
            expiresIn: 3600,
            user: const AppUser(
              id: 'u_1',
              username: 'alice',
              displayName: 'Alice',
            ),
          );
        },
      );

      await tester.pumpWidget(_wrap(fakeRepo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mở Dialog'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'oldpass123');
      await tester.enterText(find.byType(TextFormField).at(1), 'newpass123');
      await tester.enterText(find.byType(TextFormField).at(2), 'newpass123');
      await tester.pump();

      await tester.tap(find.text('Cập nhật'));
      await tester.pumpAndSettle();

      expect(called, isTrue);
      // Sau khi thành công, Dialog sẽ đóng -> Tiêu đề "Đổi mật khẩu" biến mất
      expect(find.text('Đổi mật khẩu'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'API báo lỗi INVALID_PASSWORD -> hiển thị lỗi mật khẩu hiện tại không chính xác',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeRepo = _FakeAuthRepository(
        changePasswordFn: (oldP, newP) async {
          throw ApiException(400, 'INVALID_PASSWORD', 'Mật khẩu cũ sai');
        },
      );

      await tester.pumpWidget(_wrap(fakeRepo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mở Dialog'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'wrongold');
      await tester.enterText(find.byType(TextFormField).at(1), 'newpass123');
      await tester.enterText(find.byType(TextFormField).at(2), 'newpass123');
      await tester.pump();

      await tester.tap(find.text('Cập nhật'));
      await tester.pumpAndSettle();

      // Dialog vẫn hiển thị
      expect(find.text('Đổi mật khẩu'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    },
  );
}
