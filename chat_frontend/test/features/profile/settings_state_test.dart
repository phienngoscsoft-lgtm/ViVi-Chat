import 'dart:async';

import 'package:chat_frontend/data/notification_settings_repository.dart';
import 'package:chat_frontend/features/profile/settings_state.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/launch_at_startup/launch_at_startup_registrar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accountA = 'u_alice';
const _accountB = 'u_bob';

const _allOn = RemoteNotificationSettings(
  showNotifications: true,
  previewMessage: true,
  playSound: true,
);
const _allOff = RemoteNotificationSettings(
  showNotifications: false,
  previewMessage: false,
  playSound: false,
);

/// Server giả giữ cài đặt riêng cho từng tài khoản. Mỗi request thuộc về người
/// đang đăng nhập LÚC GỬI — đúng như token mà `ApiClient` đính kèm.
class _FakeNotificationSettingsServer
    implements NotificationSettingsRepository {
  _FakeNotificationSettingsServer(this._loggedInAccount);

  final String? Function() _loggedInAccount;
  final Map<String, RemoteNotificationSettings> _byAccount = {};

  /// Đặt trước khi gọi để giữ phản hồi của lượt đọc kế tiếp tới khi complete.
  Completer<void>? holdNextFetch;

  RemoteNotificationSettings of(String accountId) =>
      _byAccount[accountId] ?? _allOn;

  void seed(String accountId, RemoteNotificationSettings settings) =>
      _byAccount[accountId] = settings;

  @override
  Future<RemoteNotificationSettings> fetch() async {
    final snapshot = of(_loggedInAccount()!);
    final hold = holdNextFetch;
    holdNextFetch = null;
    if (hold != null) await hold.future;
    return snapshot;
  }

  @override
  Future<RemoteNotificationSettings> save(
    RemoteNotificationSettings settings,
  ) async {
    final accountId = _loggedInAccount()!;
    // Ghi mất một nhịp như request thật, để lượt đọc chạy song song còn thấy
    // bản cũ nếu các lượt ghi không nối đuôi nhau.
    await Future<void>.delayed(Duration.zero);
    _byAccount[accountId] = settings;
    return settings;
  }
}

/// Hệ điều hành giả cho mục tự chạy khi đăng nhập máy.
class _FakeLaunchAtStartup implements LaunchAtStartupRegistrar {
  /// Hệ điều hành báo gì lúc mở app; `null` = khớp với lựa chọn đã lưu.
  bool? stateInOperatingSystem;

  /// Giả lập registry / thư mục autostart từ chối ghi.
  bool rejectsWrites = false;

  @override
  Future<bool> reconcile({required bool savedPreference}) async =>
      stateInOperatingSystem ?? savedPreference;

  @override
  Future<void> setEnabled(bool enabled) async {
    if (rejectsWrites) throw Exception('Access is denied');
    stateInOperatingSystem = enabled;
  }
}

void _expectSame(
  AppSettings actual,
  RemoteNotificationSettings expected, {
  required String reason,
}) {
  expect(
    (actual.showNotifications, actual.previewMessage, actual.playSound),
    (expected.showNotifications, expected.previewMessage, expected.playSound),
    reason: reason,
  );
}

void _expectServer(
  RemoteNotificationSettings actual,
  RemoteNotificationSettings expected, {
  required String reason,
}) {
  expect(
    (actual.showNotifications, actual.previewMessage, actual.playSound),
    (expected.showNotifications, expected.previewMessage, expected.playSound),
    reason: reason,
  );
}

void main() {
  late StateProvider<String?> loggedInAccount;
  late ProviderContainer container;
  late _FakeNotificationSettingsServer server;
  late _FakeLaunchAtStartup launchAtStartup;

  // Một container duy nhất, đổi tài khoản giữa chừng: dựng container mới cho
  // mỗi tài khoản thì test xanh kể cả khi state còn rò từ người cũ.
  Future<AppSettingsNotifier> startAppAs(
    String accountId, {
    Map<String, Object> savedPrefs = const {},
    bool? startWithSystemInOperatingSystem,
  }) async {
    SharedPreferences.setMockInitialValues(savedPrefs);
    launchAtStartup = _FakeLaunchAtStartup()
      ..stateInOperatingSystem = startWithSystemInOperatingSystem;
    loggedInAccount = StateProvider<String?>((ref) => accountId);
    server = _FakeNotificationSettingsServer(
      () => container.read(loggedInAccount),
    );
    container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWith(
          (ref) => ref.watch(loggedInAccount),
        ),
        notificationSettingsRepositoryProvider.overrideWithValue(server),
        launchAtStartupRegistrarProvider.overrideWithValue(launchAtStartup),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(appSettingsProvider.notifier);
    // Chờ nạp xong SharedPreferences, nếu không lượt nạp đó ghi đè kết quả kéo.
    await pumpEventQueue();
    return notifier;
  }

  void switchAccountTo(String? accountId) =>
      container.read(loggedInAccount.notifier).state = accountId;

  group('Cài đặt thông báo khi đổi tài khoản trong cùng một lần chạy app', () {
    test(
      'Đăng xuất A rồi đăng nhập B → kéo cài đặt của B về, không giữ của A',
      () async {
        // given — A đã tắt cả ba công tắc, B để mặc định
        final notifier = await startAppAs(_accountA);
        server.seed(_accountA, _allOff);
        await notifier.syncNotificationSettingsFromServer();

        // when
        switchAccountTo(null);
        switchAccountTo(_accountB);
        await notifier.syncNotificationSettingsFromServer();

        // then
        _expectSame(
          container.read(appSettingsProvider),
          _allOn,
          reason: 'B phải thấy cài đặt của chính B',
        );
      },
    );

    test(
      'B đổi một công tắc khi chưa kịp kéo cài đặt → chỉ đổi đúng công tắc đó '
      'trên tài khoản B, không mang theo giá trị của A',
      () async {
        // given — máy vẫn đang giữ cài đặt "tắt hết" của A
        final notifier = await startAppAs(_accountA);
        server.seed(_accountA, _allOff);
        await notifier.syncNotificationSettingsFromServer();
        switchAccountTo(_accountB);

        // when
        await notifier.updatePlaySound(false);

        // then
        _expectServer(
          server.of(_accountB),
          _allOn.copyWith(playSound: false),
          reason: 'hai công tắc còn lại của B phải giữ nguyên trên server',
        );
        _expectServer(
          server.of(_accountA),
          _allOff,
          reason: 'không được ghi gì vào tài khoản A',
        );
      },
    );

    test(
      'Phản hồi cài đặt của A về sau khi đã chuyển sang B → bỏ, không áp lên B',
      () async {
        // given — lượt kéo của A đang treo chờ mạng
        final notifier = await startAppAs(_accountA);
        server.seed(_accountA, _allOff);
        final fetchOfA = Completer<void>();
        server.holdNextFetch = fetchOfA;
        final pullOfA = notifier.syncNotificationSettingsFromServer();

        // when
        switchAccountTo(_accountB);
        fetchOfA.complete();
        await pullOfA;

        // then
        _expectSame(
          container.read(appSettingsProvider),
          _allOn,
          reason: 'cài đặt "tắt hết" của A không được hiện cho B',
        );
      },
    );
  });

  group('Ghi cài đặt thông báo lên server', () {
    test('Máy khác vừa tắt xem trước → đổi âm thanh ở máy này không bật lại '
        'xem trước', () async {
      // given — máy này kéo về lúc mọi thứ còn bật, sau đó máy khác tắt xem trước
      final notifier = await startAppAs(_accountA);
      await notifier.syncNotificationSettingsFromServer();
      server.seed(_accountA, _allOn.copyWith(previewMessage: false));

      // when
      await notifier.updatePlaySound(false);

      // then
      _expectServer(
        server.of(_accountA),
        _allOn.copyWith(previewMessage: false, playSound: false),
        reason: 'thay đổi làm ở máy khác phải được giữ',
      );
    });

    test(
      'Đổi liên tiếp hai công tắc khác nhau → server giữ cả hai thay đổi',
      () async {
        // given
        final notifier = await startAppAs(_accountA);
        await notifier.syncNotificationSettingsFromServer();

        // when — không chờ lượt đầu xong mới bấm lượt sau
        await Future.wait([
          notifier.updatePlaySound(false),
          notifier.updatePreviewMessage(false),
        ]);

        // then
        _expectServer(
          server.of(_accountA),
          _allOn.copyWith(playSound: false, previewMessage: false),
          reason: 'lượt ghi sau không được xoá công tắc lượt trước vừa đổi',
        );
      },
    );
  });
  group('Khởi động cùng hệ thống', () {
    test(
      'Đã bật trong app nhưng người dùng tắt ở Task Manager → công tắc hiện tắt',
      () async {
        // given / when — lựa chọn đã lưu là bật, Windows báo đang tắt
        await startAppAs(
          _accountA,
          savedPrefs: {'settings_start_with_system': true},
          startWithSystemInOperatingSystem: false,
        );

        // then
        expect(container.read(appSettingsProvider).startWithSystem, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getBool('settings_start_with_system'),
          isFalse,
          reason: 'lần mở sau không được hiện lại là bật',
        );
      },
    );

    test('Bật nhưng hệ điều hành từ chối ghi → công tắc trả về tắt', () async {
      // given
      final notifier = await startAppAs(_accountA);
      launchAtStartup.rejectsWrites = true;

      // when
      await notifier.updateStartWithSystem(true);

      // then
      expect(container.read(appSettingsProvider).startWithSystem, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('settings_start_with_system'), isNot(isTrue));
    });
  });
}
