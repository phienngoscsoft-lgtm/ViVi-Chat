import 'package:chat_frontend/data/app_update_repository.dart';
import 'package:chat_frontend/data/models/app_update.dart';
import 'package:chat_frontend/features/app_update/app_update_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAppUpdateRepository implements AppUpdateRepository {
  _FakeAppUpdateRepository(this._status);

  final AppUpdateStatus? _status;

  int callCount = 0;
  int? lastCurrentVersionCode;
  String? lastPlatform;

  @override
  Future<AppUpdateStatus?> fetchStatus({
    required String platform,
    required int currentVersionCode,
  }) async {
    callCount++;
    lastPlatform = platform;
    lastCurrentVersionCode = currentVersionCode;
    return _status;
  }
}

class _FailingAppUpdateRepository implements AppUpdateRepository {
  int callCount = 0;

  @override
  Future<AppUpdateStatus?> fetchStatus({
    required String platform,
    required int currentVersionCode,
  }) async {
    callCount++;
    throw Exception('mất mạng');
  }
}

AppUpdateStatus _status({
  bool updateAvailable = true,
  bool updateRequired = false,
  int latestVersionCode = 3,
}) => AppUpdateStatus(
  platform: 'android',
  latestVersionName: '1.1.0',
  latestVersionCode: latestVersionCode,
  updateAvailable: updateAvailable,
  updateRequired: updateRequired,
  downloadUrl: 'https://tai.example.com/sync.apk',
);

ProviderContainer _container(AppUpdateRepository repo) {
  final container = ProviderContainer(
    overrides: [appUpdateRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Bản đang chạy là versionCode 2 — mọi test dưới đây so với số này.
    PackageInfo.setMockInitialValues(
      appName: 'ViVi Chat',
      packageName: 'com.vivichat.app',
      version: '1.0.0',
      buildNumber: '2',
      buildSignature: '',
    );
  });

  group('AppUpdateState — luật hiển thị dải thông báo', () {
    test('Chưa hỏi được backend → không hiện gì', () {
      expect(const AppUpdateState().shouldShowBanner, isFalse);
    });

    test('Đang chạy bản mới nhất → không hiện gì', () {
      final state = AppUpdateState(status: _status(updateAvailable: false));
      expect(state.shouldShowBanner, isFalse);
    });

    test('Có bản mới và chưa tắt → hiện dải', () {
      final state = AppUpdateState(status: _status());
      expect(state.shouldShowBanner, isTrue);
    });

    test('Có bản mới nhưng người dùng đã bấm "để sau" → không hiện', () {
      final state = AppUpdateState(status: _status(), dismissed: true);
      expect(state.shouldShowBanner, isFalse);
    });

    test('Bản bắt buộc cập nhật vẫn hiện dù đã bấm "để sau"', () {
      final state = AppUpdateState(
        status: _status(updateRequired: true),
        dismissed: true,
      );
      expect(
        state.shouldShowBanner,
        isTrue,
        reason: 'bản hết hỗ trợ không được phép bỏ qua',
      );
    });
  });

  group('AppUpdateNotifier — kiểm tra bản mới', () {
    test('Gửi đúng versionCode của bản đang chạy lên backend', () async {
      final repo = _FakeAppUpdateRepository(_status());
      final container = _container(repo);

      await container.read(appUpdateProvider.notifier).checkForUpdate();

      expect(repo.lastCurrentVersionCode, 2);
      expect(repo.lastPlatform, isNotEmpty);
      expect(container.read(appUpdateProvider).shouldShowBanner, isTrue);
    });

    test('Nền tảng chưa công bố bản nào (204) → trạng thái rỗng', () async {
      final repo = _FakeAppUpdateRepository(null);
      final container = _container(repo);

      await container.read(appUpdateProvider.notifier).checkForUpdate();

      expect(container.read(appUpdateProvider).status, isNull);
      expect(container.read(appUpdateProvider).shouldShowBanner, isFalse);
    });

    test('Hỏi lại ngay sau lần trước → bỏ qua vì chưa hết giãn cách', () async {
      final repo = _FakeAppUpdateRepository(_status());
      final container = _container(repo);
      final notifier = container.read(appUpdateProvider.notifier);

      await notifier.checkForUpdate();
      await notifier.checkForUpdate();

      expect(repo.callCount, 1);
    });

    test('force = true → hỏi lại bất kể giãn cách', () async {
      final repo = _FakeAppUpdateRepository(_status());
      final container = _container(repo);
      final notifier = container.read(appUpdateProvider.notifier);

      await notifier.checkForUpdate();
      await notifier.checkForUpdate(force: true);

      expect(repo.callCount, 2);
    });

    test('Lỗi mạng → im lặng và cho phép thử lại lần sau', () async {
      final repo = _FailingAppUpdateRepository();
      final container = _container(repo);
      final notifier = container.read(appUpdateProvider.notifier);

      await notifier.checkForUpdate();
      expect(container.read(appUpdateProvider).shouldShowBanner, isFalse);

      // Lần hỏng không được tính là "vừa kiểm tra xong", nếu không mỗi lần mất
      // mạng sẽ khoá luôn 6 tiếng không hỏi lại.
      await notifier.checkForUpdate();
      expect(repo.callCount, 2);
    });
  });

  group('AppUpdateNotifier — "để sau"', () {
    test('Bấm "để sau" → ẩn dải và nhớ qua lần kiểm tra sau', () async {
      final repo = _FakeAppUpdateRepository(_status(latestVersionCode: 3));
      final container = _container(repo);
      final notifier = container.read(appUpdateProvider.notifier);

      await notifier.checkForUpdate();
      await notifier.dismissCurrent();
      expect(container.read(appUpdateProvider).shouldShowBanner, isFalse);

      await notifier.checkForUpdate(force: true);
      expect(
        container.read(appUpdateProvider).shouldShowBanner,
        isFalse,
        reason: 'lựa chọn "để sau" phải sống qua lần kiểm tra sau',
      );
    });

    test('Bản mới hơn ra sau khi đã "để sau" → hiện lại', () async {
      final dismissed = _FakeAppUpdateRepository(_status(latestVersionCode: 3));
      final container = _container(dismissed);
      await container.read(appUpdateProvider.notifier).checkForUpdate();
      await container.read(appUpdateProvider.notifier).dismissCurrent();

      // Backend công bố bản 4 — chỉ bản 3 bị tắt, không phải "đừng làm phiền nữa".
      final newer = _FakeAppUpdateRepository(_status(latestVersionCode: 4));
      final newerContainer = _container(newer);
      await newerContainer.read(appUpdateProvider.notifier).checkForUpdate();

      expect(newerContainer.read(appUpdateProvider).shouldShowBanner, isTrue);
    });
  });
}
