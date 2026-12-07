import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/l10n/current_l10n.dart';
import '../../data/notification_settings_repository.dart';
import '../../services/auth_storage.dart';
import '../../services/launch_at_startup/launch_at_startup_registrar.dart';
import '../../services/notification_service.dart';

class AppSettings {
  final bool startWithSystem;
  final String language;
  final bool playSound;
  final bool showNotifications;
  final bool previewMessage;

  /// Style Zalo: khi trả lời tin của người khác trong nhóm, tự chèn
  /// `@Tên ` vào đầu ô soạn tin.
  final bool autoMentionOnReply;

  const AppSettings({
    this.startWithSystem = false,
    this.language = 'vi',
    this.playSound = true,
    this.showNotifications = true,
    this.previewMessage = true,
    this.autoMentionOnReply = true,
  });

  AppSettings copyWith({
    bool? startWithSystem,
    String? language,
    bool? playSound,
    bool? showNotifications,
    bool? previewMessage,
    bool? autoMentionOnReply,
  }) {
    return AppSettings(
      startWithSystem: startWithSystem ?? this.startWithSystem,
      language: language ?? this.language,
      playSound: playSound ?? this.playSound,
      showNotifications: showNotifications ?? this.showNotifications,
      previewMessage: previewMessage ?? this.previewMessage,
      autoMentionOnReply: autoMentionOnReply ?? this.autoMentionOnReply,
    );
  }
}

class AppSettingsNotifier extends StateNotifier<AppSettings> {
  final Ref ref;

  /// Tài khoản đã được kéo cài đặt thông báo về trong lần chạy này. Gắn theo id
  /// chứ không phải một cờ bool: đăng xuất A rồi đăng nhập B không khởi động lại
  /// app, nên cờ bool khiến B không bao giờ được kéo cài đặt của chính mình.
  String? _pulledForAccountId;

  /// Tài khoản đang có một lượt kéo dở — `app.dart` gọi kéo ở mỗi lần build nên
  /// phải chặn các lượt trùng trong lúc chờ mạng.
  String? _pullingForAccountId;

  /// Các lượt ghi lên server chạy nối đuôi nhau. Mỗi lượt đọc bản trên server
  /// rồi mới ghi, nên hai lượt chạy song song sẽ cùng đọc một bản cũ và lượt
  /// ghi sau xoá mất công tắc mà lượt trước vừa đổi.
  Future<void> _pendingServerWrites = Future.value();

  AppSettingsNotifier(this.ref) : super(const AppSettings()) {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedStartWithSystem =
          prefs.getBool('settings_start_with_system') ?? false;
      state = AppSettings(
        startWithSystem: savedStartWithSystem,
        language: prefs.getString(languagePrefsKey) ?? 'vi',
        playSound: prefs.getBool('settings_play_sound') ?? true,
        showNotifications: prefs.getBool('settings_show_notifications') ?? true,
        previewMessage: prefs.getBool('settings_preview_message') ?? true,
        autoMentionOnReply:
            prefs.getBool('settings_auto_mention_on_reply') ?? true,
      );
      setCurrentLanguage(state.language);
      await _reconcileStartWithSystem(prefs, savedStartWithSystem);
    } catch (e) {
      debugPrint('Failed to load settings: $e');
    }
  }

  /// Kéo cài đặt thông báo của tài khoản đang đăng nhập về máy này. Gọi sau khi
  /// đã đăng nhập (xem `app.dart`) — cài đặt thuộc tài khoản nên đổi ở máy khác
  /// cũng phải hiện đúng ở đây. Mỗi tài khoản chỉ kéo một lần trong một lần chạy;
  /// lỗi mạng thì im lặng giữ giá trị đã lưu cục bộ và lần gọi sau thử lại.
  Future<void> syncNotificationSettingsFromServer() async {
    final accountId = ref.read(currentAccountIdProvider);
    if (accountId == null ||
        accountId == _pulledForAccountId ||
        accountId == _pullingForAccountId) {
      return;
    }
    _pullingForAccountId = accountId;
    try {
      final remote = await ref
          .read(notificationSettingsRepositoryProvider)
          .fetch();
      // Phản hồi về sau khi đã đổi tài khoản là cài đặt của người cũ.
      if (ref.read(currentAccountIdProvider) != accountId) return;
      _pulledForAccountId = accountId;
      await _applyServerNotificationSettings(remote);
    } catch (e) {
      debugPrint('Failed to pull notification settings: $e');
    } finally {
      if (_pullingForAccountId == accountId) _pullingForAccountId = null;
    }
  }

  Future<void> _applyServerNotificationSettings(
    RemoteNotificationSettings remote,
  ) async {
    state = state.copyWith(
      playSound: remote.playSound,
      showNotifications: remote.showNotifications,
      previewMessage: remote.previewMessage,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('settings_play_sound', remote.playSound);
    await prefs.setBool(
      'settings_show_notifications',
      remote.showNotifications,
    );
    await prefs.setBool('settings_preview_message', remote.previewMessage);
  }

  /// Ghi đúng MỘT công tắc lên server để push nền tôn trọng cài đặt: đọc bản mới
  /// nhất trên server rồi chỉ thay công tắc vừa đổi. Gửi thẳng [state] thì hai
  /// công tắc còn lại mang giá trị cũ của máy này — hoặc của tài khoản vừa đăng
  /// xuất — và đè lên thay đổi làm ở máy khác.
  ///
  /// Không rollback khi lỗi: người dùng vẫn thấy công tắc đúng ý mình ở máy này.
  Future<void> _saveNotificationSettingToServer(
    RemoteNotificationSettings Function(RemoteNotificationSettings onServer)
    applyChange,
  ) {
    final accountId = ref.read(currentAccountIdProvider);
    if (accountId == null) return _pendingServerWrites;
    _pendingServerWrites = _pendingServerWrites.then((_) async {
      try {
        final repository = ref.read(notificationSettingsRepositoryProvider);
        final onServer = await repository.fetch();
        // Đã đăng xuất / đổi người trong lúc chờ thì bỏ: token giờ là của
        // người khác, ghi tiếp là đổi cài đặt của họ.
        if (ref.read(currentAccountIdProvider) != accountId) return;
        await repository.save(applyChange(onServer));
      } catch (e) {
        debugPrint('Failed to push notification settings: $e');
      }
    });
    return _pendingServerWrites;
  }

  /// Windows cho người dùng tắt tự chạy ngay trong Task Manager, nên công tắc
  /// phải theo trạng thái thật của hệ điều hành chứ không theo giá trị đã lưu.
  Future<void> _reconcileStartWithSystem(
    SharedPreferences prefs,
    bool savedPreference,
  ) async {
    final actual = await ref
        .read(launchAtStartupRegistrarProvider)
        .reconcile(savedPreference: savedPreference);
    if (actual == savedPreference) return;
    state = state.copyWith(startWithSystem: actual);
    await prefs.setBool('settings_start_with_system', actual);
  }

  Future<void> updateStartWithSystem(bool value) async {
    state = state.copyWith(startWithSystem: value);
    try {
      await ref.read(launchAtStartupRegistrarProvider).setEnabled(value);
    } catch (e) {
      // Không ghi được thì công tắc phải trả về đúng thực tế, không nói dối.
      debugPrint('Failed to update launch at startup: $e');
      state = state.copyWith(startWithSystem: !value);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('settings_start_with_system', value);
  }

  Future<void> updateLanguage(String value) async {
    state = state.copyWith(language: value);
    setCurrentLanguage(value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(languagePrefsKey, value);
  }

  Future<void> updatePlaySound(bool value) async {
    state = state.copyWith(playSound: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('settings_play_sound', value);
    await _saveNotificationSettingToServer(
      (onServer) => onServer.copyWith(playSound: value),
    );
  }

  Future<void> updateShowNotifications(bool value) async {
    state = state.copyWith(showNotifications: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('settings_show_notifications', value);
    if (value) {
      try {
        ref.read(notificationServiceProvider).requestPermission();
      } catch (e) {
        debugPrint('Failed to request notification permission: $e');
      }
    }
    await _saveNotificationSettingToServer(
      (onServer) => onServer.copyWith(showNotifications: value),
    );
  }

  Future<void> updatePreviewMessage(bool value) async {
    state = state.copyWith(previewMessage: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('settings_preview_message', value);
    await _saveNotificationSettingToServer(
      (onServer) => onServer.copyWith(previewMessage: value),
    );
  }

  Future<void> updateAutoMentionOnReply(bool value) async {
    state = state.copyWith(autoMentionOnReply: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('settings_auto_mention_on_reply', value);
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettings>((ref) {
      return AppSettingsNotifier(ref);
    });
