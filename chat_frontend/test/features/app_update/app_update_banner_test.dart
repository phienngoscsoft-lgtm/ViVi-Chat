import 'package:chat_frontend/data/app_update_repository.dart';
import 'package:chat_frontend/data/models/app_update.dart';
import 'package:chat_frontend/features/app_update/app_update_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _FakeAppUpdateRepository implements AppUpdateRepository {
  _FakeAppUpdateRepository(this._status);

  final AppUpdateStatus? _status;

  @override
  Future<AppUpdateStatus?> fetchStatus({
    required String platform,
    required int currentVersionCode,
  }) async => _status;
}

AppUpdateStatus _status({
  bool updateRequired = false,
  String? downloadUrl = 'https://tai.example.com/sync.apk',
  String? releaseNotes,
}) => AppUpdateStatus(
  platform: 'android',
  latestVersionName: '1.1.0',
  latestVersionCode: 3,
  updateAvailable: true,
  updateRequired: updateRequired,
  downloadUrl: downloadUrl,
  releaseNotes: releaseNotes,
);

Widget _wrap(AppUpdateStatus? status) => ProviderScope(
  overrides: [
    appUpdateRepositoryProvider.overrideWithValue(
      _FakeAppUpdateRepository(status),
    ),
  ],
  child: const MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: AppUpdateBanner()),
  ),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'ViVi Chat',
      packageName: 'com.vivichat.app',
      version: '1.0.0',
      buildNumber: '2',
      buildSignature: '',
    );
  });

  group('AppUpdateBanner', () {
    testWidgets('Nền tảng chưa công bố bản nào → không hiện gì', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(null));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.system_update_rounded), findsNothing);
    });

    testWidgets('Có bản mới → hiện số bản, nút tải và nút để sau', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_status()));
      await tester.pumpAndSettle();

      expect(find.text('Đã có bản mới 1.1.0'), findsOneWidget);
      expect(find.text('Tải bản mới'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    });

    testWidgets('Có ghi chú phát hành → hiện ghi chú thay cho câu mặc định', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_status(releaseNotes: 'Sửa lỗi gửi ảnh')));
      await tester.pumpAndSettle();

      expect(find.text('Sửa lỗi gửi ảnh'), findsOneWidget);
    });

    testWidgets('Bản bắt buộc cập nhật → không có nút để sau', (tester) async {
      await tester.pumpWidget(_wrap(_status(updateRequired: true)));
      await tester.pumpAndSettle();

      expect(find.text('Bắt buộc cập nhật — phiên bản 1.1.0'), findsOneWidget);
      expect(
        find.byIcon(Icons.close_rounded),
        findsNothing,
        reason: 'bản hết hỗ trợ không được phép bỏ qua',
      );
    });

    testWidgets('iOS không có link tải → ẩn nút tải, giữ nguyên lời nhắc', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_status(downloadUrl: null)));
      await tester.pumpAndSettle();

      expect(find.text('Đã có bản mới 1.1.0'), findsOneWidget);
      expect(find.text('Tải bản mới'), findsNothing);
    });

    testWidgets('Bấm để sau → dải biến mất', (tester) async {
      await tester.pumpWidget(_wrap(_status()));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Đã có bản mới 1.1.0'), findsNothing);
    });
  });

  group('AppUpdateBannerHost — lề thanh trạng thái chỉ tính một lần', () {
    const statusBarHeight = 24.0;
    const screenKey = Key('screen-below-banner');

    Widget wrapHost(AppUpdateStatus? status) => ProviderScope(
      overrides: [
        appUpdateRepositoryProvider.overrideWithValue(
          _FakeAppUpdateRepository(status),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: MediaQuery(
          data: const MediaQueryData(
            padding: EdgeInsets.only(top: statusBarHeight),
          ),
          child: AppUpdateBannerHost(
            child: Builder(
              builder: (context) => SizedBox.expand(
                key: screenKey,
                child: Text('top=${MediaQuery.paddingOf(context).top}'),
              ),
            ),
          ),
        ),
      ),
    );

    testWidgets(
      'Dải ẩn → không chừa khoảng trống, màn bên dưới giữ lề thanh trạng thái',
      (tester) async {
        await tester.pumpWidget(wrapHost(null));
        await tester.pumpAndSettle();

        expect(
          tester.getTopLeft(find.byKey(screenKey)).dy,
          0,
          reason: 'dải ẩn mà vẫn chừa lề → header mobile bị dày gấp đôi',
        );
        expect(find.text('top=$statusBarHeight'), findsOneWidget);
      },
    );

    testWidgets('Dải hiện → dải nhận lề, màn bên dưới không cộng lề lần nữa', (
      tester,
    ) async {
      await tester.pumpWidget(wrapHost(_status()));
      await tester.pumpAndSettle();

      expect(find.text('Đã có bản mới 1.1.0'), findsOneWidget);
      expect(find.text('top=0.0'), findsOneWidget);
    });
  });
}
