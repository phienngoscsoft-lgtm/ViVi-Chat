import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/license_repository.dart';
import '../../data/models/license_status.dart';

/// Trạng thái bản quyền máy chủ.
///
/// Bản quyền chỉ đổi theo ngày nên không cần realtime: nạp một lần lúc mở app.
/// Lỗi mạng trả về [LicenseStatus.none] thay vì ném — không có lý do gì để một
/// endpoint phụ trợ làm hỏng màn hình chat.
final licenseStatusProvider = FutureProvider<LicenseStatus>((ref) async {
  try {
    return await ref.watch(licenseRepositoryProvider).status();
  } catch (_) {
    return LicenseStatus.none;
  }
});
