import 'package:chat_frontend/features/profile/settings_dialog.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/launch_at_startup/launch_at_startup_registrar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Rộng hơn `Breakpoints.dialogTwoColumnFrom` → sidebar và nội dung cạnh nhau.
const _desktopSize = Size(1200, 900);

/// Hẹp như điện thoại (hoặc cửa sổ máy tính bị thu nhỏ) → một cột: danh sách
/// mục, bấm vào mới sang nội dung.
const _narrowSize = Size(400, 800);

/// Không đụng registry / LaunchAgents thật của máy chạy test.
class _FakeLaunchAtStartup implements LaunchAtStartupRegistrar {
  @override
  Future<bool> reconcile({required bool savedPreference}) async =>
      savedPreference;

  @override
  Future<void> setEnabled(bool enabled) async {}
}

void _mockInstalledVersion({required String version, required String build}) {
  PackageInfo.setMockInitialValues(
    appName: 'ViVi Chat',
    packageName: 'com.vivichat.app',
    version: version,
    buildNumber: build,
    buildSignature: '',
  );
}

Future<void> _openSettingsDialog(
  WidgetTester tester,
  Size size, {
  String privacyPolicyUrl = '',
}) async {
  // Đặt qua `tester.view` chứ không `setSurfaceSize`: hộp thoại chọn một hay
  // hai cột theo MediaQuery, mà MediaQuery chỉ đọc kích thước của view.
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        launchAtStartupRegistrarProvider.overrideWithValue(
          _FakeLaunchAtStartup(),
        ),
        privacyPolicyUrlProvider.overrideWithValue(privacyPolicyUrl),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => SettingsDialog.show(context),
              child: const Text('Mở cài đặt'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Mở cài đặt'));
  await tester.pumpAndSettle();
}

/// Nút Back của Android đi qua đúng đường này: hỏi route trên cùng có chịu
/// đóng không.
Future<void> _pressSystemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  group('Nút Back hệ thống trên điện thoại', () {
    testWidgets(
      'Đang ở mục Thông báo → quay về danh sách mục, hộp thoại vẫn mở',
      (tester) async {
        // given
        await _openSettingsDialog(tester, _narrowSize);
        await tester.tap(find.text('Thông báo'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.arrow_back), findsOneWidget);

        // when
        await _pressSystemBack(tester);

        // then
        expect(find.byType(SettingsDialog), findsOneWidget);
        expect(
          find.byIcon(Icons.arrow_back),
          findsNothing,
          reason: 'đã về danh sách mục nên không còn nút quay lại',
        );
        expect(find.text('Cài đặt chung'), findsOneWidget);
      },
    );

    testWidgets('Đang ở danh sách mục → đóng hộp thoại', (tester) async {
      // given
      await _openSettingsDialog(tester, _narrowSize);

      // when
      await _pressSystemBack(tester);

      // then
      expect(find.byType(SettingsDialog), findsNothing);
    });
  });

  group('Tab Giới thiệu', () {
    testWidgets('Hiện đúng phiên bản của bản cài đang chạy', (tester) async {
      // given
      _mockInstalledVersion(version: '1.0.1', build: '3');
      await _openSettingsDialog(tester, _desktopSize);

      // when
      await tester.tap(find.text('Giới thiệu'));
      await tester.pumpAndSettle();

      // then
      expect(find.text('Phiên bản 1.0.1 (build 3)'), findsOneWidget);
    });

    testWidgets('Không đọc được số build → ẩn dòng phiên bản thay vì đoán', (
      tester,
    ) async {
      // given — web và vài bản đóng gói desktop để trống số build
      _mockInstalledVersion(version: '1.0.1', build: '');
      await _openSettingsDialog(tester, _desktopSize);

      // when
      await tester.tap(find.text('Giới thiệu'));
      await tester.pumpAndSettle();

      // then
      expect(find.textContaining('Phiên bản'), findsNothing);
    });

    testWidgets(
      'Bản build có cấu hình PRIVACY_POLICY_URL → hiện nút Chính sách quyền riêng tư',
      (tester) async {
        // Google Play bắt buộc mở được chính sách quyền riêng tư từ trong app.
        // given
        _mockInstalledVersion(version: '1.0.3', build: '14');
        await _openSettingsDialog(
          tester,
          _desktopSize,
          privacyPolicyUrl: 'https://example.com/privacy',
        );

        // when
        await tester.tap(find.text('Giới thiệu'));
        await tester.pumpAndSettle();

        // then
        expect(find.text('Chính sách quyền riêng tư'), findsOneWidget);
      },
    );

    testWidgets('Bản build không cấu hình link → ẩn nút chính sách', (
      tester,
    ) async {
      // given — bản cho khách on-premise chưa có trang chính sách
      _mockInstalledVersion(version: '1.0.3', build: '14');
      await _openSettingsDialog(tester, _desktopSize);

      // when
      await tester.tap(find.text('Giới thiệu'));
      await tester.pumpAndSettle();

      // then
      expect(find.text('Chính sách quyền riêng tư'), findsNothing);
    });
  });
  group('Tab Phím tắt', () {
    Future<void> openShortcutsTab(
      WidgetTester tester, {
      required TargetPlatform platform,
      Size size = _desktopSize,
    }) async {
      debugDefaultTargetPlatformOverride = platform;
      await _openSettingsDialog(tester, size);
      await tester.tap(find.text('Phím tắt'));
      await tester.pumpAndSettle();
    }

    // Biến debug phải trả về null ngay trong thân test, trước khi khung test
    // kiểm tra; addTearDown chạy quá muộn.
    void resetPlatform() => debugDefaultTargetPlatformOverride = null;

    testWidgets('Windows → chỉ hiện Ctrl + F, không có phím ⌘ của Mac', (
      tester,
    ) async {
      await openShortcutsTab(tester, platform: TargetPlatform.windows);

      expect(find.text('Ctrl + F'), findsOneWidget);
      expect(find.textContaining('⌘'), findsNothing);
      resetPlatform();
    });

    testWidgets('macOS → hiện ⌘ + F', (tester) async {
      await openShortcutsTab(tester, platform: TargetPlatform.macOS);

      expect(find.text('⌘ + F'), findsOneWidget);
      resetPlatform();
    });

    testWidgets(
      'Cửa sổ máy tính thu hẹp (hộp thoại một cột) → nhãn dài xuống dòng, không tràn khung',
      (tester) async {
        await openShortcutsTab(
          tester,
          platform: TargetPlatform.windows,
          size: _narrowSize,
        );

        // Tràn khung thì Flutter ném lỗi layout, test tự đỏ ở đây.
        expect(tester.takeException(), isNull);
        expect(
          find.text('Tìm tin nhắn trong hội thoại đang mở'),
          findsOneWidget,
        );
        resetPlatform();
      },
    );
  });
}
