import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/utils/diag_log.dart';
import 'app_secure_storage.dart';

/// Phiên đăng nhập KHÔNG ghi được xuống kho bảo mật của máy, hoặc `null` khi
/// mọi thứ bình thường.
///
/// Trên Windows kho đó là **một tệp** `flutter_secure_storage.dat` trong
/// `getApplicationSupportDirectory()`, mã hoá bằng DPAPI — KHÔNG phải Credential
/// Manager (xem `flutter_secure_storage_windows` 3.1.2). Cùng thư mục với
/// `shared_preferences.json` và Hive box, nên một thư mục hỏng quyền là mất cả
/// ba. macOS/iOS/Android vẫn dùng Keychain/EncryptedSharedPreferences.
///
/// Hậu quả im lặng nếu không báo: người dùng đăng nhập thành công, dùng app
/// bình thường cả phiên, rồi lần mở app sau lại thấy màn Login — không hiểu vì
/// sao. Đặt ở đây thay vì ném lỗi ra `login()` vì mất-chỗ-lưu KHÔNG làm hỏng
/// phiên hiện tại; UI chỉ cần lắng nghe một chỗ (xem
/// `features/auth/session_persistence_warning.dart`), theo đúng cách
/// `licenseLockNotice` đang làm ở `data/api_client.dart`.
final ValueNotifier<SessionPersistenceFailure?> sessionPersistenceFailure =
    ValueNotifier<SessionPersistenceFailure?>(null);

/// Chi tiết đủ để người dùng chuyển tiếp cho IT mà không cần mở file log.
class SessionPersistenceFailure {
  /// Mã lỗi nền tảng trả về (vd `-25244`, `WRITE_ERROR`) — thứ nói lên máy đang
  /// chặn ở đâu.
  final String code;
  final String message;

  /// Đường dẫn `sync_diag.log` để người dùng gửi kèm khi báo lỗi.
  final String? logPath;

  const SessionPersistenceFailure({
    required this.code,
    required this.message,
    this.logPath,
  });
}

/// Listenable phát tín hiệu mỗi khi phiên đăng nhập thay đổi
/// (save khi login/register, clear khi logout hoặc 401).
/// GoRouter lắng nghe qua `refreshListenable` để evaluate lại redirect.
final authNotifierProvider = ChangeNotifierProvider<ValueNotifier<int>>((ref) {
  return ValueNotifier<int>(0);
});

final authStorageProvider = Provider<AuthStorage>((ref) {
  return AuthStorage(notifier: ref.read(authNotifierProvider));
});

/// Id user đang đăng nhập — đọc 1 lần từ secure storage, cache cho cả app.
/// Re-fetch khi `authNotifierProvider` tick (login/logout) → invalidate.
final myUserIdProvider = FutureProvider<String?>((ref) async {
  ref.watch(authNotifierProvider);
  return ref.read(authStorageProvider).readUserId();
});

/// Khoá vòng đời của mọi state thuộc về **một tài khoản cụ thể**.
///
/// Đăng xuất chỉ xoá secure storage và cache đĩa; state Riverpod — thứ mà UI
/// thực sự vẽ ra — vẫn nguyên vẹn vì `ProviderScope` sống suốt vòng đời tiến
/// trình. Hệ quả: đăng nhập tài khoản khác trên cùng phiên chạy vẫn thấy tên,
/// avatar, danh sách hội thoại của người trước. Mọi provider giữ dữ liệu gắn
/// với một người dùng phải `watch` provider này để Riverpod dựng lại chúng khi
/// chủ sở hữu đổi.
///
/// Chọn `Provider<String?>` thay vì `myUserIdProvider` trực tiếp vì hai tính
/// chất cần thiết:
///  - Đồng bộ: người phụ thuộc không phải chịu một nhịp `AsyncLoading` (và một
///    khung hình trống) mỗi lần `authNotifierProvider` tick.
///  - So sánh bằng `==`: đổi mật khẩu cũng tick notifier nhưng id không đổi →
///    Riverpod bỏ qua rebuild, state của phiên hiện tại không bị đập đi.
final currentAccountIdProvider = Provider<String?>((ref) {
  return ref.watch(myUserIdProvider).valueOrNull;
});

class AuthStorage {
  static const _tokenKey = 'app_jwt';
  static const _userIdKey = 'user_id';
  static const _usernameKey = 'username';
  static const _refreshTokenKey = 'app_refresh_token';

  final FlutterSecureStorage _storage;
  final ValueNotifier<int>? _notifier;

  // In-memory cache fields to prevent blocking Keychain calls during runtime
  String? _cachedToken;
  String? _cachedUserId;
  String? _cachedUsername;
  String? _cachedRefreshToken;
  Future<void>? _loadCacheFuture;

  AuthStorage({FlutterSecureStorage? storage, ValueNotifier<int>? notifier})
    : _storage = storage ?? appSecureStorage,
      _notifier = notifier;

  /// Cache đã nạp xong từ secure storage chưa. Khác `_loadCacheFuture != null`
  /// ở chỗ future đó chỉ nói "đã bắt đầu nạp", còn cờ này nói "đã có câu trả
  /// lời" — chỉ khi đó mới được đọc phiên bằng đường đồng bộ.
  bool _cacheLoaded = false;

  Future<void> _ensureCacheLoaded() {
    _loadCacheFuture ??= _loadCache();
    return _loadCacheFuture!;
  }

  Future<void> _loadCache() async {
    _cachedToken = await _safeRead(_tokenKey);
    _cachedUserId = await _safeRead(_userIdKey);
    _cachedUsername = await _safeRead(_usernameKey);
    _cachedRefreshToken = await _safeRead(_refreshTokenKey);
    _cacheLoaded = true;
  }

  /// Chuỗi rỗng KHÔNG BAO GIỜ là một giá trị hợp lệ ở đây — nó chỉ sinh ra từ
  /// dữ liệu hỏng trên máy người dùng. Quy về `null` ngay tại cửa đọc để cả app
  /// có đúng MỘT định nghĩa "chưa đăng nhập".
  ///
  /// Trước đây `readToken()` trả `""` bị router coi là chưa đăng nhập, còn
  /// `readUserId()` trả `""` lại bị `myUserIdProvider` coi là ĐÃ đăng nhập —
  /// máy dính chuỗi rỗng mắc kẹt ở màn Login vĩnh viễn mà phần còn lại của app
  /// vẫn chạy như đang có phiên.
  static String? _valueOrNull(String? raw) =>
      (raw == null || raw.isEmpty) ? null : raw;

  /// Lỗi đọc là **tạm thời cho tới khi có bằng chứng ngược lại**: tệp có thể
  /// đang bị antivirus khoá, hoặc DPAPI giải mã hụt một lần. Chỉ trả `null` cho
  /// lần đọc này và GIỮ NGUYÊN dữ liệu trên đĩa để lần khởi động sau còn cơ hội
  /// đọc lại được.
  ///
  /// Tuyệt đối không `deleteAll()` ở đây: một lần đọc hỏng không đáng để xoá
  /// phiên đăng nhập hợp lệ của người dùng.
  Future<String?> _safeRead(String key) async {
    try {
      return _valueOrNull(await _storage.read(key: key));
    } catch (e) {
      DiagLog.log(
        '[AUTH] đọc secure storage "$key" LỖI (giữ nguyên dữ liệu): $e',
      );
      return null;
    }
  }

  /// Lỗi của lần [_safeWrite] gần nhất — [save] đọc để dựng cảnh báo cho người
  /// dùng kèm đúng mã lỗi nền tảng.
  SessionPersistenceFailure? _lastWriteFailure;

  /// Trả `false` khi không ghi được — phiên khi đó chỉ sống trong RAM và sẽ mất
  /// khi đóng app. Người gọi ([save]) ghi lại mốc này để chẩn đoán được đúng
  /// triệu chứng "đăng nhập xong, mở lại app là mất phiên".
  Future<bool> _safeWrite(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
      return true;
    } catch (e) {
      _lastWriteFailure = _describe(e);
      DiagLog.log(
        '[AUTH] ghi secure storage "$key" LỖI '
        '— code=${_lastWriteFailure!.code} message=${_lastWriteFailure!.message}',
      );
      return false;
    }
  }

  /// Bóc `code`/`message` của [PlatformException] ra thành trường riêng. In cả
  /// cục exception chỉ cho một dòng khó đọc, trong khi `code` mới là thứ tra
  /// được (vd `-25244` = Keychain đổi chủ sở hữu item).
  static SessionPersistenceFailure _describe(Object error) {
    if (error is PlatformException) {
      return SessionPersistenceFailure(
        code: error.code,
        message: [
          error.message,
          error.details,
        ].where((part) => part != null).join(' — '),
        logPath: DiagLog.filePath,
      );
    }
    return SessionPersistenceFailure(
      code: error.runtimeType.toString(),
      message: error.toString(),
      logPath: DiagLog.filePath,
    );
  }

  /// Xoá thất bại thì ghi đè chuỗi rỗng để vô hiệu hoá giá trị cũ.
  ///
  /// Nghe như một cách vá tạm, nhưng đây là đường duy nhất còn lại để "Đăng
  /// xuất" thật sự đăng xuất: macOS trả `-25244` (item thuộc chữ ký app khác)
  /// cho `delete` trong khi `write` vẫn chạy tốt. Bỏ bước này thì token còn
  /// nguyên trên máy sau khi người dùng đã đăng xuất — lần mở app sau vào thẳng
  /// bằng phiên cũ.
  ///
  /// Chuỗi rỗng chỉ an toàn vì [_valueOrNull] quy nó về `null` ở MỌI đường đọc.
  /// Trước đây nó nguy hiểm không phải do bản thân việc ghi, mà do `readToken`
  /// và `readUserId` hiểu `""` khác nhau.
  Future<void> _safeDelete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      DiagLog.log('[AUTH] xoá secure storage "$key" LỖI: $e — ghi đè rỗng');
      try {
        await _storage.write(key: key, value: '');
      } catch (err) {
        DiagLog.log(
          '[AUTH] KHÔNG vô hiệu hoá được "$key" (xoá lẫn ghi đều lỗi): $err',
        );
      }
    }
  }

  /// Chủ phiên hiện tại đọc **đồng bộ**, dành cho những đường ghi trễ không còn
  /// `Ref` để tra [currentAccountIdProvider] — điển hình là code chạy trong
  /// `onDispose` hoặc callback của một future đã bay từ trước.
  ///
  /// Trả `null` trước khi cache kịp nạp lần đầu; nơi dùng phải hiểu đó là
  /// "chưa/không còn phiên" và bỏ qua việc ghi, chứ không phải "cứ ghi đi".
  String? get currentUserId => _valueOrNull(_cachedUserId);

  /// Phiên đã nằm sẵn trong RAM chưa — nơi gọi dùng để biết có được phép hỏi
  /// [currentToken] thay vì `await readToken()` hay không.
  bool get isSessionLoaded => _cacheLoaded;

  /// Token hiện tại, đọc **đồng bộ** từ cache trong RAM.
  ///
  /// Chỉ có nghĩa khi [isSessionLoaded] là true; trước đó luôn trả `null` vì
  /// chưa đọc xong secure storage, và "chưa biết" khác hẳn "không có phiên".
  String? get currentToken => _valueOrNull(_cachedToken);

  /// Nạp cache nếu chưa, để lần sau nơi gọi dùng được đường đồng bộ.
  Future<void> ensureSessionLoaded() => _ensureCacheLoaded();

  Future<String?> readToken() async {
    await _ensureCacheLoaded();
    return _valueOrNull(_cachedToken);
  }

  Future<String?> readUserId() async {
    await _ensureCacheLoaded();
    return _valueOrNull(_cachedUserId);
  }

  Future<String?> readUsername() async {
    await _ensureCacheLoaded();
    return _valueOrNull(_cachedUsername);
  }

  Future<String?> readRefreshToken() async {
    await _ensureCacheLoaded();
    return _valueOrNull(_cachedRefreshToken);
  }

  Future<void> save({
    required String token,
    required String userId,
    required String username,
    String? refreshToken,
  }) async {
    _lastWriteFailure = null;
    // Refresh token ghi TRƯỚC: máy chủ đã thay token cũ ngay khi refresh, nên app bị
    // tắt giữa chừng mà mới kịp ghi access token thì lần mở sau cầm refresh token đã
    // bị thay. Ghi nó trước thì cùng lắm còn access token cũ — hết hạn là tự refresh.
    var refreshPersisted = true;
    if (refreshToken != null) {
      refreshPersisted = await _safeWrite(_refreshTokenKey, refreshToken);
    } else {
      await _safeDelete(_refreshTokenKey);
    }
    final tokenPersisted = await _safeWrite(_tokenKey, token);
    await _safeWrite(_userIdKey, userId);
    await _safeWrite(_usernameKey, username);
    if (tokenPersisted && refreshPersisted) {
      sessionPersistenceFailure.value = null;
    } else {
      final failure = _lastWriteFailure;
      DiagLog.log(
        '[AUTH] KHÔNG lưu được phiên xuống secure storage '
        '(access token ${tokenPersisted ? "ok" : "LỖI"}, refresh token '
        '${refreshPersisted ? "ok" : "LỖI"}) — đóng app là mất phiên. Đây là '
        'gốc của lỗi "đăng nhập xong bị văng ra". Trên Windows kiểm tra tệp '
        'flutter_secure_storage.dat trong %APPDATA%\\<CompanyName>\\<ProductName>. '
        'code=${failure?.code} message=${failure?.message}',
      );
      sessionPersistenceFailure.value = failure;
    }

    _cachedToken = token;
    _cachedUserId = userId;
    _cachedUsername = username;
    _cachedRefreshToken = refreshToken;
    _loadCacheFuture = Future.value(); // Cache is loaded and current
    _cacheLoaded = true;
    _bump();
  }

  Future<void> clear() async {
    await _safeDelete(_tokenKey);
    await _safeDelete(_userIdKey);
    await _safeDelete(_usernameKey);
    await _safeDelete(_refreshTokenKey);

    _cachedToken = null;
    _cachedUserId = null;
    _cachedUsername = null;
    _cachedRefreshToken = null;
    _loadCacheFuture = Future.value(); // Cache is loaded with null values
    _cacheLoaded = true;
    _bump();
  }

  void _bump() {
    final n = _notifier;
    if (n != null) n.value = n.value + 1;
  }
}
