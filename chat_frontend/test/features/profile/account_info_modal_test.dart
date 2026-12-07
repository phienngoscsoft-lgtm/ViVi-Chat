import 'dart:async';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/profile/account_info_modal.dart';

import 'package:chat_frontend/features/profile/profile_state.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => AccountInfoModal.show(context),
            child: const Text('Mở Modal'),
          ),
        ),
      ),
    ),
  );
}

class _FakeMeNotifier extends MeNotifier {
  final AppUser _user;

  _FakeMeNotifier(this._user);

  @override
  FutureOr<AppUser> build() => _user;
}

void main() {
  testWidgets('Hiển thị thông tin cá nhân và cập nhật hồ sơ thành công', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const fakeUser = AppUser(
      id: 'u_123',
      username: 'datnq',
      displayName: 'Ngô Quốc Đạt',
      department: 'Phòng Phát triển Phần mềm',
      jobTitle: 'Kỹ sư phần mềm',
      workEmail: 'phiennv5@company.com',
    );

    bool updateCalled = false;
    String? updatedDisplayName;
    String? updatedDepartment;
    String? updatedJobTitle;
    String? updatedWorkEmail;

    final container = ProviderContainer(
      overrides: [
        meProvider.overrideWith(() => _FakeMeNotifier(fakeUser)),
        updateProfileProvider.overrideWithValue(({
          required displayName,
          department,
          jobTitle,
          workEmail,
        }) async {
          updateCalled = true;
          updatedDisplayName = displayName;
          updatedDepartment = department;
          updatedJobTitle = jobTitle;
          updatedWorkEmail = workEmail;
          return fakeUser.copyWith(
            displayName: displayName,
            department: department,
            jobTitle: jobTitle,
            workEmail: workEmail,
          );
        }),
      ],
    );

    await tester.pumpWidget(_wrap(container));
    await tester.pumpAndSettle();

    // Mở modal
    await tester.tap(find.text('Mở Modal'));
    await tester.pumpAndSettle();

    // Verify information shown in modal
    expect(find.text('Thông tin tài khoản'), findsOneWidget);
    expect(find.text('Ngô Quốc Đạt'), findsOneWidget);
    expect(find.text('phiennv5@company.com'), findsOneWidget);

    // Bấm nút "Cập nhật" ở dưới cùng để sang form sửa
    await tester.tap(find.text('Cập nhật'));
    await tester.pumpAndSettle();

    // Verify form sửa hiển thị
    expect(find.text('Cập nhật thông tin'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Ngô Quốc Đạt'), findsOneWidget);

    // Nhập thông tin mới
    await tester.enterText(find.byType(TextFormField).at(0), 'Đạt Ngô');
    await tester.enterText(find.byType(TextFormField).at(1), 'Phòng Hạ Tầng');
    await tester.enterText(find.byType(TextFormField).at(2), 'Trưởng nhóm');
    await tester.enterText(
      find.byType(TextFormField).at(3),
      'datngo@company.com',
    );
    await tester.pump();

    // Bấm lưu
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();

    // Verify update profile API được gọi với đúng tham số
    expect(updateCalled, isTrue);
    expect(updatedDisplayName, 'Đạt Ngô');
    expect(updatedDepartment, 'Phòng Hạ Tầng');
    expect(updatedJobTitle, 'Trưởng nhóm');
    expect(updatedWorkEmail, 'datngo@company.com');

    // Sau khi lưu xong, quay lại màn info
    expect(find.text('Thông tin tài khoản'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
