import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

final notificationSettingsRepositoryProvider =
    Provider<NotificationSettingsRepository>((ref) {
      return NotificationSettingsRepository(ref.watch(apiClientProvider));
    });

/// Ba công tắc thông báo lưu theo TÀI KHOẢN. Backend đọc đúng giá trị này khi
/// đẩy push nền, nên đây là thứ quyết định app có kêu / có lộ nội dung hay
/// không lúc app đóng — khác với `SharedPreferences` chỉ có tác dụng khi app
/// đang chạy.
class NotificationSettingsRepository {
  final ApiClient _api;
  NotificationSettingsRepository(this._api);

  static const String _path = '/api/me/notification-settings';

  Future<RemoteNotificationSettings> fetch() async {
    final res = await _api.get(_path) as Map<String, dynamic>;
    return RemoteNotificationSettings.fromJson(res);
  }

  Future<RemoteNotificationSettings> save(
    RemoteNotificationSettings settings,
  ) async {
    final res = await _api.put(_path, body: settings.toJson());
    return RemoteNotificationSettings.fromJson(res as Map<String, dynamic>);
  }
}

class RemoteNotificationSettings {
  final bool showNotifications;
  final bool previewMessage;
  final bool playSound;

  const RemoteNotificationSettings({
    required this.showNotifications,
    required this.previewMessage,
    required this.playSound,
  });

  RemoteNotificationSettings copyWith({
    bool? showNotifications,
    bool? previewMessage,
    bool? playSound,
  }) {
    return RemoteNotificationSettings(
      showNotifications: showNotifications ?? this.showNotifications,
      previewMessage: previewMessage ?? this.previewMessage,
      playSound: playSound ?? this.playSound,
    );
  }

  factory RemoteNotificationSettings.fromJson(Map<String, dynamic> json) {
    return RemoteNotificationSettings(
      showNotifications: json['showNotifications'] as bool? ?? true,
      previewMessage: json['previewMessage'] as bool? ?? true,
      playSound: json['playSound'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'showNotifications': showNotifications,
    'previewMessage': previewMessage,
    'playSound': playSound,
  };
}
