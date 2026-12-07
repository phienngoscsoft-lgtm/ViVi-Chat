import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Tên mục Keychain (kSecAttrService) của bản phát hành trên macOS — trùng mặc
/// định của plugin. ĐỪNG đổi: phiên đăng nhập và khoá mã hoá Hive của mọi máy
/// đang dùng nằm dưới tên này, đổi là tất cả phải đăng nhập lại.
const String releaseMacKeychainService = AppleOptions.defaultAccountName;

/// Bản debug trên macOS cất vào mục Keychain riêng.
///
/// Keychain của macOS ghi nhớ nhóm ký (team) đã tạo ra từng mục. Bản debug ký
/// bằng chứng chỉ cá nhân của dev, bản phát hành ký bằng Developer ID của công
/// ty. Dùng chung một tên thì bản này đọc mục của bản kia, macOS hỏi mật khẩu
/// máy cho TỪNG mục và app đứng màn hình đen tới khi trả lời xong.
const String debugMacKeychainService = 'flutter_secure_storage_service_debug';

const String _hiveDirectory = 'hive';
const String _macDebugHiveDirectory = 'hive_debug';

/// Kho bảo mật duy nhất của app: phiên đăng nhập và khoá mã hoá Hive.
///
/// Mọi nơi phải dùng chung hằng này — khai báo lại với tuỳ chọn khác là thành
/// một kho khác, nơi này ghi nơi kia không đọc được.
const FlutterSecureStorage appSecureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
  iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  mOptions: MacOsOptions(
    accountName: kDebugMode
        ? debugMacKeychainService
        : releaseMacKeychainService,
    useDataProtectionKeyChain: false,
  ),
);

/// Thư mục con trong Application Support chứa các box Hive.
///
/// Box được mã hoá bằng khoá nằm trong [appSecureStorage], nên bản debug trên
/// macOS — vốn có khoá riêng — cũng phải có thư mục riêng. Hai bản chung một
/// sandbox (cùng bundle id): để chung thư mục thì bản này mở box của bản kia
/// bằng sai khoá, Hive coi là tệp hỏng và cắt bỏ dữ liệu.
String hiveDirectoryName({required bool isDebugBuild, required bool isMacOS}) =>
    isDebugBuild && isMacOS ? _macDebugHiveDirectory : _hiveDirectory;
