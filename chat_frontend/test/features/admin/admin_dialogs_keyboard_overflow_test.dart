// Mọi hộp thoại của màn quản trị phải sống được trên điện thoại khi bàn phím ảo
// bật lên — đó là lúc chiều cao khả dụng tụt gần một nửa và bố cục cố định tràn
// ra dải sọc vàng đen ở chân hộp thoại.
//
// Cách dựng quan trọng: `viewInsets` phải đặt trên `tester.view`, KHÔNG bọc
// MediaQuery quanh body. Hộp thoại sống trong Overlay của MaterialApp, nằm trên
// body, nên MediaQuery bọc trong body không với tới nó và test sẽ xanh giả.
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/admin/widgets/create_user_dialog.dart';
import 'package:chat_frontend/features/admin/widgets/edit_user_dialog.dart';
import 'package:chat_frontend/features/admin/widgets/reactivate_user_dialog.dart';
import 'package:chat_frontend/features/admin/widgets/temporary_password_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Điện thoại phổ thông, bàn phím chiếm gần nửa chiều cao.
const _phoneSize = Size(412, 915);
const _keyboardHeight = 420.0;

const _user = AppUser(
  id: 'u_1',
  username: 'phiennv4',
  displayName: 'Ngô Văn Phượng',
  department: 'Phòng kỹ thuật',
  jobTitle: 'Kỹ sư phần mềm',
  workEmail: 'phiennv4@example.com',
);

void main() {
  Future<void> pumpDialog(WidgetTester tester, Widget dialog) async {
    tester.view.physicalSize = _phoneSize;
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: _keyboardHeight);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () =>
                    showDialog(context: context, builder: (_) => dialog),
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  testWidgets('Thêm nhân viên → không tràn khi bàn phím lên', (tester) async {
    await pumpDialog(tester, CreateUserDialog(onUserCreated: () {}));

    expect(tester.takeException(), isNull);
  });

  testWidgets('Sửa nhân viên → không tràn khi bàn phím lên', (tester) async {
    await pumpDialog(tester, EditUserDialog(user: _user, onUserUpdated: () {}));

    expect(tester.takeException(), isNull);
  });

  testWidgets('Mở khoá tài khoản → không tràn khi bàn phím lên', (
    tester,
  ) async {
    await pumpDialog(
      tester,
      ReactivateUserDialog(user: _user, onUserReactivated: () {}),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('Mật khẩu tạm → không tràn trên màn hình điện thoại', (
    tester,
  ) async {
    await pumpDialog(
      tester,
      const TemporaryPasswordDialog(
        user: _user,
        temporaryPassword: 'Kt7m-2xQp-9RdW',
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
