import 'dart:async';

import 'package:chat_frontend/data/auth_repository.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/auth/forced_password_change_gate.dart';
import 'package:chat_frontend/features/profile/profile_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _FakeMeNotifier extends MeNotifier {
  _FakeMeNotifier(this._user);
  final AppUser _user;

  @override
  FutureOr<AppUser> build() => _user;
}

AppUser _user({required bool mustChangePassword}) => AppUser(
  id: 'u_alice',
  username: 'alice',
  displayName: 'Alice',
  mustChangePassword: mustChangePassword,
);

Widget _wrap({required AppUser me, required _MockAuthRepository authRepo}) =>
    ProviderScope(
      overrides: [
        meProvider.overrideWith(() => _FakeMeNotifier(me)),
        authRepositoryProvider.overrideWithValue(authRepo),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: ForcedPasswordChangeGate(child: Text('nội dung app')),
      ),
    );

void main() {
  late _MockAuthRepository authRepo;

  setUp(() => authRepo = _MockAuthRepository());

  testWidgets('Người dùng bình thường thấy nội dung app như thường', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(me: _user(mustChangePassword: false), authRepo: authRepo),
    );
    await tester.pumpAndSettle();

    expect(find.text('nội dung app'), findsOneWidget);
    expect(find.text('Đổi mật khẩu để tiếp tục'), findsNothing);
  });

  testWidgets('Mật khẩu do admin cấp → che app bằng màn đổi mật khẩu', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(me: _user(mustChangePassword: true), authRepo: authRepo),
    );
    await tester.pumpAndSettle();

    expect(find.text('Đổi mật khẩu để tiếp tục'), findsOneWidget);
    expect(
      find.text('nội dung app'),
      findsNothing,
      reason: 'mọi API đằng nào cũng bị backend chặn',
    );
  });

  testWidgets('Mật khẩu mới dưới 8 ký tự → báo lỗi, không gọi server', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(me: _user(mustChangePassword: true), authRepo: authRepo),
    );
    await tester.pumpAndSettle();

    await tester.enterText(_fieldAt(0), 'Kt7m-2xQp-9RdW');
    await tester.enterText(_fieldAt(1), 'short');
    await tester.enterText(_fieldAt(2), 'short');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Đổi mật khẩu'));
    await tester.pumpAndSettle();

    expect(find.text('Tối thiểu 8 ký tự'), findsOneWidget);
    verifyNever(() => authRepo.changePassword(any(), any()));
  });

  testWidgets('Nhập lại không khớp → báo lỗi, không gọi server', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(me: _user(mustChangePassword: true), authRepo: authRepo),
    );
    await tester.pumpAndSettle();

    await tester.enterText(_fieldAt(0), 'Kt7m-2xQp-9RdW');
    await tester.enterText(_fieldAt(1), 'mypassword123');
    await tester.enterText(_fieldAt(2), 'mypassword124');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Đổi mật khẩu'));
    await tester.pumpAndSettle();

    expect(find.text('Mật khẩu nhập lại không khớp'), findsOneWidget);
    verifyNever(() => authRepo.changePassword(any(), any()));
  });

  testWidgets(
    'Nhập hợp lệ → gọi đổi mật khẩu với mật khẩu tạm làm mật khẩu cũ',
    (tester) async {
      when(
        () => authRepo.changePassword(any(), any()),
      ).thenAnswer((_) async => throw _StopAfterCall());

      await tester.pumpWidget(
        _wrap(me: _user(mustChangePassword: true), authRepo: authRepo),
      );
      await tester.pumpAndSettle();

      await tester.enterText(_fieldAt(0), 'Kt7m-2xQp-9RdW');
      await tester.enterText(_fieldAt(1), 'mypassword123');
      await tester.enterText(_fieldAt(2), 'mypassword123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Đổi mật khẩu'));
      await tester.pumpAndSettle();

      verify(
        () => authRepo.changePassword('Kt7m-2xQp-9RdW', 'mypassword123'),
      ).called(1);
    },
  );
}

/// Ô mật khẩu thứ [index] trên màn hình (tạm / mới / nhập lại).
Finder _fieldAt(int index) => find.byType(TextFormField).at(index);

/// Dừng luồng ngay sau lời gọi repository — test này chỉ quan tâm tham số gửi đi,
/// không dựng cả đường lưu token.
class _StopAfterCall implements Exception {}
