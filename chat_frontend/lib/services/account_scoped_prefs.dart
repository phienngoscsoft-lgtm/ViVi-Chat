import 'package:shared_preferences/shared_preferences.dart';

/// Khoá `SharedPreferences` gắn theo tài khoản, kèm di trú một lần từ khoá dùng
/// chung của bản cũ.
///
/// Ba dữ liệu cục bộ — hội thoại đã ẩn, mã PIN kho chat ẩn, danh sách tệp đã
/// tải — từng lưu dưới khoá không mang id người dùng. Trên một máy dùng chung,
/// tài khoản đăng nhập sau thừa hưởng nguyên trạng thái của người trước; riêng
/// mã PIN thì đó là lỗ hổng thật sự, vì PIN của người trước mở được kho chat ẩn
/// của người sau.
///
/// Đổi sang khoá có id là đủ để bịt, nhưng nếu chỉ đổi khoá thì bản cập nhật sẽ
/// làm mất dữ liệu của chính người đang dùng máy: hội thoại họ đã ẩn bỗng hiện
/// lại giữa danh sách. Vì vậy lần đầu đọc bằng khoá mới sẽ **nhận** giá trị từ
/// khoá cũ rồi xoá khoá cũ đi — dữ liệu vô chủ được trao cho tài khoản đầu tiên
/// yêu cầu nó, chính là người vẫn đang dùng máy.
class AccountScopedPrefs {
  const AccountScopedPrefs._();

  static String keyFor(String sharedKey, String accountId) =>
      '${sharedKey}_$accountId';

  /// Trả khoá gắn theo [accountId], sau khi đã dời giá trị của [sharedKey] sang
  /// khoá đó nếu đây là lần đầu tiên có ai hỏi tới.
  static Future<String> resolveKey(
    SharedPreferences prefs,
    String sharedKey,
    String accountId,
  ) async {
    final scopedKey = keyFor(sharedKey, accountId);
    if (prefs.containsKey(scopedKey) || !prefs.containsKey(sharedKey)) {
      return scopedKey;
    }

    final legacyValue = prefs.get(sharedKey);
    if (legacyValue is String) {
      await prefs.setString(scopedKey, legacyValue);
    } else if (legacyValue is List) {
      await prefs.setStringList(scopedKey, legacyValue.cast<String>());
    }
    await prefs.remove(sharedKey);
    return scopedKey;
  }
}
