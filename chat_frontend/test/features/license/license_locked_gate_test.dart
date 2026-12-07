import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/features/license/license_locked_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

const _serverMessage =
    'Bản quyền hệ thống đã hết hạn. Vui lòng liên hệ quản trị viên hệ thống để gia hạn.';

Widget _wrap() => const MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('vi'),
  home: LicenseLockedGate(
    child: Scaffold(body: Center(child: Text('màn hình chat'))),
  ),
);

void main() {
  setUp(() => licenseLockNotice.value = null);
  tearDown(() => licenseLockNotice.value = null);

  group('LicenseLockedGate', () {
    testWidgets('Bản quyền bình thường → không có lớp phủ nào', (tester) async {
      await tester.pumpWidget(_wrap());
      await tester.pumpAndSettle();

      expect(find.text('màn hình chat'), findsOneWidget);
      expect(find.text('Hệ thống đã ngừng hoạt động'), findsNothing);
    });

    testWidgets('Máy chủ báo hết hạn → hiện popup kèm thông báo của máy chủ', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap());
      licenseLockNotice.value = _serverMessage;
      await tester.pumpAndSettle();

      expect(find.text('Hệ thống đã ngừng hoạt động'), findsOneWidget);
      expect(find.text(_serverMessage), findsOneWidget);
    });

    testWidgets('Popup làm mờ nền phía sau', (tester) async {
      await tester.pumpWidget(_wrap());
      licenseLockNotice.value = _serverMessage;
      await tester.pumpAndSettle();

      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('Chỉ có duy nhất nút Thoát, không có lựa chọn nào khác', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap());
      licenseLockNotice.value = _serverMessage;
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Thoát'), findsOneWidget);
      expect(
        find.byType(FilledButton),
        findsOneWidget,
        reason: 'không được có nút Thử lại / Đóng / Bỏ qua',
      );
      expect(find.byIcon(Icons.close), findsNothing);
    });

    testWidgets('Nút back của hệ thống không đóng được popup', (tester) async {
      await tester.pumpWidget(_wrap());
      licenseLockNotice.value = _serverMessage;
      await tester.pumpAndSettle();

      final popScope = tester.widget<PopScope>(find.byType(PopScope));
      expect(popScope.canPop, isFalse);
    });

    testWidgets('Máy chủ phục vụ lại (đã gia hạn) → popup tự biến mất', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap());
      licenseLockNotice.value = _serverMessage;
      await tester.pumpAndSettle();
      expect(find.text('Hệ thống đã ngừng hoạt động'), findsOneWidget);

      licenseLockNotice.value = null;
      await tester.pumpAndSettle();

      expect(find.text('Hệ thống đã ngừng hoạt động'), findsNothing);
      expect(find.text('màn hình chat'), findsOneWidget);
    });
  });
}
