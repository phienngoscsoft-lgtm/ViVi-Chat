import 'package:chat_frontend/data/license_repository.dart';
import 'package:chat_frontend/data/models/license_status.dart';
import 'package:chat_frontend/features/license/license_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _FakeLicenseRepository implements LicenseRepository {
  _FakeLicenseRepository(this._status);
  final LicenseStatus _status;

  @override
  Future<LicenseStatus> status() async => _status;
}

class _FailingLicenseRepository implements LicenseRepository {
  @override
  Future<LicenseStatus> status() async => throw Exception('mất mạng');
}

LicenseStatus _status({
  required LicenseState state,
  int daysUntilExpiry = 0,
  int daysUntilShutdown = 0,
}) => LicenseStatus(
  enforced: state != LicenseState.notEnforced,
  state: state,
  customerName: 'CongTyABC',
  expiresAt: DateTime.now(),
  daysUntilExpiry: daysUntilExpiry,
  daysUntilShutdown: daysUntilShutdown,
  maxUsers: 200,
  currentUsers: 37,
);

Widget _wrap(LicenseRepository repo) => ProviderScope(
  overrides: [licenseRepositoryProvider.overrideWithValue(repo)],
  child: const MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: LicenseBanner()),
  ),
);

void main() {
  group('LicenseBanner', () {
    testWidgets('Bản cài không thực thi bản quyền → không hiện gì', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(_FakeLicenseRepository(LicenseStatus.none)),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Bản quyền'), findsNothing);
    });

    testWidgets('License còn hạn thoải mái → không làm phiền người dùng', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _FakeLicenseRepository(
            _status(state: LicenseState.active, daysUntilExpiry: 30),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Bản quyền'), findsNothing);
    });

    testWidgets('Sắp hết hạn → cảnh báo kèm số ngày còn lại', (tester) async {
      await tester.pumpWidget(
        _wrap(
          _FakeLicenseRepository(
            _status(state: LicenseState.expiringSoon, daysUntilExpiry: 5),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('sẽ hết hạn sau 5 ngày nữa'), findsOneWidget);
    });

    testWidgets('Cảnh báo sớm đóng được và không hiện lại trong phiên', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _FakeLicenseRepository(
            _status(state: LicenseState.expiringSoon, daysUntilExpiry: 5),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.textContaining('Bản quyền'), findsNothing);
    });

    testWidgets('Đang trong ân hạn → báo ngày hệ thống dừng, KHÔNG cho đóng', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _FakeLicenseRepository(
            _status(state: LicenseState.grace, daysUntilShutdown: 3),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('ngừng hoạt động sau 3 ngày nữa'),
        findsOneWidget,
      );
      expect(
        find.byIcon(Icons.close),
        findsNothing,
        reason: 'banner hết hạn không được phép ẩn đi',
      );
    });

    testWidgets('Gọi API lỗi → im lặng, không chặn màn hình chat', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_FailingLicenseRepository()));
      await tester.pumpAndSettle();

      expect(find.textContaining('Bản quyền'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
