// Trên máy dev, bản debug (ký chứng chỉ cá nhân) và bản phát hành (ký Developer
// ID) của macOS từng dùng chung một mục Keychain: cài bản DMG xong mở lên là
// macOS hỏi mật khẩu máy cho từng mục, app đứng màn hình đen. Test ở đây khoá
// hai điều: bản debug có chỗ lưu riêng, và chỗ lưu của bản phát hành KHÔNG đổi.
import 'package:chat_frontend/services/app_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Mục Keychain trên macOS', () {
    test('bản phát hành giữ đúng tên mục cũ → máy khách không mất phiên', () {
      // Chuỗi viết thẳng ra chứ không lấy từ plugin: plugin đổi mặc định ở một
      // lần nâng cấp thì test này phải đỏ.
      expect(releaseMacKeychainService, 'flutter_secure_storage_service');
    });

    test('bản debug dùng tên mục khác bản phát hành', () {
      expect(debugMacKeychainService, isNot(releaseMacKeychainService));
    });

    test('bản đang chạy (test = debug) trỏ vào mục của bản debug', () {
      final macOptions = appSecureStorage.mOptions.params;

      expect(macOptions['accountName'], debugMacKeychainService);
    });

    test('vẫn dùng Keychain đăng nhập, không chuyển sang Data Protection', () {
      final macOptions = appSecureStorage.mOptions.params;

      expect(macOptions['useDataProtectionKeyChain'], 'false');
    });
  });

  group('Thư mục chứa box Hive', () {
    test('macOS bản debug → thư mục riêng, khớp với khoá mã hoá riêng', () {
      expect(
        hiveDirectoryName(isDebugBuild: true, isMacOS: true),
        'hive_debug',
      );
    });

    test('macOS bản phát hành → thư mục cũ', () {
      expect(hiveDirectoryName(isDebugBuild: false, isMacOS: true), 'hive');
    });

    test('nền tảng khác, kể cả bản debug → thư mục cũ', () {
      expect(hiveDirectoryName(isDebugBuild: true, isMacOS: false), 'hive');
    });
  });
}
