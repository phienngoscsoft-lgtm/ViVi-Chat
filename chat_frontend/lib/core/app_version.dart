import 'dart:io' as io;

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Phiên bản app đang chạy, đọc từ chính gói cài đặt.
///
/// Cố tình KHÔNG đọc từ `--dart-define=APP_VERSION`: cách đó đòi mọi lệnh build
/// phải nhớ truyền biến, và CI xây bản Windows thì không truyền — hậu quả là mọi
/// bản đều tự nhận là `1.0.0+2`, log gửi về vô dụng và phép so sánh phiên bản
/// nào cũng sai. `PackageInfo` lấy thẳng từ metadata của bundle nên không có chỗ
/// cho sai lệch giữa số thật và số app tưởng.
class AppVersionInfo {
  /// Số người đọc được, phần trước dấu `+` trong pubspec (`1.0.0`).
  final String versionName;

  /// Số máy so sánh được, phần sau dấu `+` (`1.0.0+2` → 2). Đây mới là thứ dùng
  /// để biết bản nào mới hơn; `versionName` chỉ để hiển thị.
  final int versionCode;

  const AppVersionInfo({required this.versionName, required this.versionCode});

  @override
  String toString() => '$versionName+$versionCode';
}

/// Nền tảng theo cách backend đặt tên (khớp CHECK constraint của `app_releases`).
///
/// Mỗi nền tảng có một bản cài riêng với vòng đời phát hành riêng, nên câu hỏi
/// "có bản mới không" luôn phải kèm nền tảng.
String currentAppPlatform() {
  if (kIsWeb) return 'web';
  if (io.Platform.isAndroid) return 'android';
  if (io.Platform.isIOS) return 'ios';
  if (io.Platform.isWindows) return 'windows';
  if (io.Platform.isMacOS) return 'macos';
  return 'linux';
}

/// Đọc phiên bản của bản cài hiện tại.
///
/// Trả về `null` khi không đọc được `buildNumber` — trên web nó thường rỗng, và
/// một số bản đóng gói desktop cũng bỏ trống. Không đoán bừa số 0 ở đây: đoán sẽ
/// khiến app tự cho là mình cũ hơn mọi bản và hiện banner cập nhật vĩnh viễn.
Future<AppVersionInfo?> readAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final versionCode = int.tryParse(info.buildNumber.trim());
    if (versionCode == null) return null;
    return AppVersionInfo(versionName: info.version, versionCode: versionCode);
  } catch (e) {
    debugPrint('AppVersion: không đọc được phiên bản của bản cài: $e');
    return null;
  }
}
