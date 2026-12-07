import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/env.dart';
import '../core/utils/diag_log.dart';
import '../services/auth_storage.dart';

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(ref.watch(authStorageProvider));
});

/// Encode map query params thành query string đã URL-encode. Dùng chung cho các
/// repository build path có query — tránh lặp lại logic encode ở từng repo.
String encodeQuery(Map<String, String> params) => params.entries
    .map(
      (e) =>
          '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
    )
    .join('&');

/// Mã lỗi máy chủ trả về khi bản quyền on-premise hết hiệu lực.
const String licenseExpiredErrorCode = 'LICENSE_EXPIRED';

/// Mã lỗi máy chủ trả về khi tài khoản đã bị quản trị viên khoá.
const String accountDeactivatedErrorCode = 'ACCOUNT_DEACTIVATED';

/// Feature 041 — máy chủ danh bạ công ty (LDAP/AD) không liên lạc được (503).
const String ldapUnavailableErrorCode = 'LDAP_UNAVAILABLE';

/// Feature 041 — đúng mật khẩu domain nhưng không thuộc nhóm được dùng app (403).
const String ldapAccessDeniedErrorCode = 'LDAP_ACCESS_DENIED';

/// Feature 041 — tài khoản LDAP: mật khẩu đổi ở hệ thống công ty, không trong app (400).
const String passwordManagedByLdapErrorCode = 'PASSWORD_MANAGED_BY_LDAP';

/// Feature 043 — mã 2FA sai hoặc đã dùng.
const String invalidTwoFactorCodeErrorCode = 'INVALID_TWO_FACTOR_CODE';

/// Feature 043 — quá thời gian nhập mã 2FA, phải nhập lại mật khẩu.
const String twoFactorChallengeExpiredErrorCode =
    'TWO_FACTOR_CHALLENGE_EXPIRED';

/// Feature 043 — công ty bắt buộc bật 2FA trước khi dùng app.
const String twoFactorSetupRequiredErrorCode = 'TWO_FACTOR_SETUP_REQUIRED';

/// Mã lỗi máy chủ trả về khi phiên đăng nhập đã bị thu hồi (mật khẩu vừa đặt lại,
/// hoặc tài khoản đăng nhập trên quá nhiều thiết bị).
const String sessionRevokedErrorCode = 'SESSION_REVOKED';

/// Vì sao máy chủ chấm dứt phiên đăng nhập hiện tại.
enum SessionEndedReason {
  /// Quản trị viên đã khoá tài khoản — đăng nhập lại cũng không vào được.
  accountDeactivated,

  /// Mật khẩu vừa được đặt lại nên token cũ hết giá trị — đăng nhập lại là xong.
  sessionRevoked,
}

/// Vì sao phiên bị thu hồi — máy chủ gửi kèm lỗi [sessionRevokedErrorCode].
enum SessionRevocationCause {
  /// Chính chủ đổi mật khẩu trên một thiết bị khác. Nếu không phải họ thì đây là
  /// dấu hiệu bị chiếm tài khoản.
  passwordChanged,

  /// Quản trị viên đặt lại mật khẩu — đăng nhập lại bằng mật khẩu mới là xong.
  passwordReset,

  /// Tài khoản vừa đăng nhập trên máy khác, vượt số thiết bị được dùng cùng lúc,
  /// nên máy đăng nhập lâu nhất (máy này) bị đẩy ra.
  deviceLimitReached,
}

/// Lý do kèm nguyên văn thông báo của máy chủ.
class SessionEndedNotice {
  const SessionEndedNotice(
    this.reason,
    this.message, {
    this.revocationCause,
    this.revokedAt,
  });

  final SessionEndedReason reason;
  final String message;

  /// Chỉ có với [SessionEndedReason.sessionRevoked], và `null` khi máy chủ không
  /// nói rõ (thu hồi từ trước khi máy chủ lưu lý do).
  final SessionRevocationCause? revocationCause;

  /// Lúc phiên bị thu hồi. Máy chủ gửi mốc giờ chứ không ghép sẵn vào [message]
  /// vì nó không biết múi giờ của người dùng.
  final DateTime? revokedAt;
}

/// Phiên đăng nhập vừa bị máy chủ chấm dứt, hoặc `null` khi bình thường.
///
/// Backend chặn **mọi** API của phiên đã chết nên bất kỳ lời gọi nào cũng có thể
/// là nơi phát hiện — đặt ở đây thay vì bắt lỗi tại từng repository. Người tiêu
/// thụ duy nhất: `features/auth/session_ended_gate.dart`, nơi dọn phiên và đưa
/// người dùng về màn đăng nhập.
final ValueNotifier<SessionEndedNotice?> sessionEndedNotice =
    ValueNotifier<SessionEndedNotice?>(null);

/// Thông báo khoá bản quyền do máy chủ gửi về, hoặc `null` khi hệ thống bình thường.
///
/// Khi hết hạn, backend không tắt mà chặn **mọi** API — nên bất kỳ lời gọi nào
/// cũng có thể là nơi phát hiện. Đặt ở đây thay vì bắt lỗi tại từng repository:
/// UI chỉ cần lắng nghe một chỗ duy nhất (xem `features/license/`).
final ValueNotifier<String?> licenseLockNotice = ValueNotifier<String?>(null);

/// Bằng chứng mới nhất về việc máy chủ có trả lời hay không, thu được "miễn phí"
/// từ mọi lời gọi API thường.
///
/// `reachable = true` nghĩa là máy chủ đã trả lời (kể cả trả lỗi nghiệp vụ) —
/// đủ để loại trừ giả thuyết "mất mạng" hay "máy chủ chết". `false` nghĩa là
/// lời gọi hỏng ngay ở tầng mạng, chưa nói được lỗi thuộc về ai.
///
/// Mang theo `atMs` để hai bằng chứng liên tiếp cùng kết luận vẫn là hai giá trị
/// khác nhau, nhờ đó [ValueNotifier] báo cho người nghe cả những lần lặp lại.
/// Người tiêu thụ: `services/connection_monitor.dart`.
final ValueNotifier<({bool reachable, int atMs})?> serverReachabilitySignal =
    ValueNotifier<({bool reachable, int atMs})?>(null);

class ApiException implements Exception {
  final int status;
  final String code;
  final String message;
  ApiException(this.status, this.code, this.message);

  @override
  String toString() => 'ApiException($status, $code): $message';
}

/// Phản hồi thuộc về một phiên đăng nhập đã kết thúc: người dùng đăng xuất hoặc
/// chuyển tài khoản trong lúc request còn đang bay.
///
/// Dữ liệu bị bỏ đi thay vì trả cho nơi gọi — nếu không, tài khoản mới sẽ nhận
/// (và ghi vào cache dùng chung) dữ liệu riêng của tài khoản cũ.
class StaleSessionException implements Exception {
  const StaleSessionException();

  @override
  String toString() =>
      'StaleSessionException: phản hồi thuộc phiên đăng nhập cũ';
}

/// Phiên đăng nhập đã gửi một request, chụp lúc gửi.
typedef _SentWith = ({String? userId, String? token});

class ApiClient {
  final AuthStorage _storage;
  ApiClient(this._storage);

  // Dùng chung 1 Client (giữ kết nối keep-alive) cho toàn bộ vòng đời app —
  // http.get/post top-level hoặc BaseRequest.send() mặc định tự tạo Client mới
  // rồi đóng ngay sau mỗi lần gọi, nghĩa là mỗi request phải bắt tay TCP/TLS lại
  // từ đầu. Lúc mới mở app, prefetch bắn nhiều request gần như đồng thời nên chi
  // phí bắt tay lặp lại này cộng dồn thành độ trễ rõ rệt; dùng chung Client tái
  // sử dụng kết nối giữa các request tới cùng host.
  final http.Client _client = http.Client();

  Uri _u(String path) => Uri.parse('${Env.apiBaseUrl}$path');

  static const Duration _requestTimeout = Duration(seconds: 15);

  Future<_SentWith> _currentSession() async =>
      (userId: await _storage.readUserId(), token: await _storage.readToken());

  Map<String, String> _headersFor(_SentWith? session) {
    final h = <String, String>{'Content-Type': 'application/json'};
    final token = session?.token;
    if (token != null && token.isNotEmpty) {
      h['Authorization'] = 'Bearer $token';
    }
    return h;
  }

  Future<bool>? _refreshFuture;

  /// Lượt đổi mật khẩu đang chạy trên chính máy này, xem [rotateCredentials].
  Future<void>? _credentialRotation;

  /// Chạy [rotate] — thao tác khiến máy chủ thu hồi mọi phiên cũ rồi cấp cho máy
  /// này phiên mới (đổi mật khẩu).
  ///
  /// Máy chủ thu hồi phiên cũ trước khi trả phiên mới về, nên trong khe đó các
  /// request khác của chính máy này (mang token cũ) nhận 403
  /// [sessionRevokedErrorCode] y như máy bị đá. Trong lúc [rotate] chạy, những
  /// lỗi ấy chờ nó xong rồi gửi lại bằng token mới thay vì đăng xuất chính người
  /// vừa đổi mật khẩu.
  Future<T> rotateCredentials<T>(Future<T> Function() rotate) async {
    final done = Completer<void>();
    _credentialRotation = done.future;
    try {
      return await rotate();
    } finally {
      done.complete();
      if (identical(_credentialRotation, done.future)) {
        _credentialRotation = null;
      }
    }
  }

  /// Ghi lại bằng chứng "máy chủ có trả lời không" của một lời gọi, rồi trả kết
  /// quả về nguyên vẹn. Chỉ lỗi ném ra từ đây mới là lỗi tầng mạng — lỗi nghiệp
  /// vụ đi qua mã HTTP nên vẫn tính là máy chủ còn sống.
  Future<http.Response> _recordingReachability(
    Future<http.Response> request,
  ) async {
    try {
      final res = await request;
      _reportReachability(true);
      return res;
    } catch (_) {
      _reportReachability(false);
      rethrow;
    }
  }

  void _reportReachability(bool reachable) {
    serverReachabilitySignal.value = (
      reachable: reachable,
      atMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<dynamic> get(String path) => _get(path);

  Future<dynamic> _get(String path, {bool isRetry = false}) async {
    final session = await _currentSession();
    final res = await _recordingReachability(
      _client
          .get(_u(path), headers: _headersFor(session))
          .timeout(_requestTimeout),
    );
    return _handleResponse(
      res,
      () => _get(path, isRetry: true),
      sentWith: session,
      skipRefresh: isRetry,
    );
  }

  Future<dynamic> post(String path, {Object? body, bool auth = true}) =>
      _post(path, body: body, auth: auth);

  Future<dynamic> _post(
    String path, {
    Object? body,
    required bool auth,
    bool isRetry = false,
  }) async {
    final session = auth ? await _currentSession() : null;
    final res = await _recordingReachability(
      _client
          .post(
            _u(path),
            headers: _headersFor(session),
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(_requestTimeout),
    );
    return _handleResponse(
      res,
      () => _post(path, body: body, auth: auth, isRetry: true),
      sentWith: session,
      skipRefresh: isRetry || path.startsWith('/api/auth/refresh'),
      authenticated: auth,
    );
  }

  Future<dynamic> put(String path, {Object? body, bool auth = true}) =>
      _put(path, body: body, auth: auth);

  Future<dynamic> _put(
    String path, {
    Object? body,
    required bool auth,
    bool isRetry = false,
  }) async {
    final session = auth ? await _currentSession() : null;
    final res = await _recordingReachability(
      _client
          .put(
            _u(path),
            headers: _headersFor(session),
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(_requestTimeout),
    );
    return _handleResponse(
      res,
      () => _put(path, body: body, auth: auth, isRetry: true),
      sentWith: session,
      skipRefresh: isRetry,
      authenticated: auth,
    );
  }

  Future<dynamic> delete(String path, {Object? body, bool auth = true}) =>
      _delete(path, body: body, auth: auth);

  Future<dynamic> _delete(
    String path, {
    Object? body,
    required bool auth,
    bool isRetry = false,
  }) async {
    final session = auth ? await _currentSession() : null;
    final res = await _recordingReachability(
      _client
          .delete(
            _u(path),
            headers: _headersFor(session),
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(_requestTimeout),
    );
    return _handleResponse(
      res,
      () => _delete(path, body: body, auth: auth, isRetry: true),
      sentWith: session,
      skipRefresh: isRetry,
      authenticated: auth,
    );
  }

  /// Feature 008 — POST multipart cho endpoint upload attachment. Bypass
  /// Content-Type JSON; gắn Authorization từ token storage. `fileField` là
  /// tên field server expect (mặc định `file`). Không set Content-Type của
  /// MultipartFile — server detect qua Tika magic-byte (xem AttachmentService).
  Future<dynamic> postMultipart(
    String path,
    List<int> bytes, {
    required String filename,
    String fileField = 'file',
  }) => _postMultipart(path, bytes, filename: filename, fileField: fileField);

  Future<dynamic> _postMultipart(
    String path,
    List<int> bytes, {
    required String filename,
    required String fileField,
    bool isRetry = false,
  }) async {
    final req = http.MultipartRequest('POST', _u(path));
    final session = await _currentSession();
    final token = session.token;
    if (token != null && token.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    req.files.add(
      http.MultipartFile.fromBytes(fileField, bytes, filename: filename),
    );
    final res = await _recordingReachability(
      _client.send(req).then(http.Response.fromStream),
    );
    return _handleResponse(
      res,
      () => _postMultipart(
        path,
        bytes,
        filename: filename,
        fileField: fileField,
        isRetry: true,
      ),
      sentWith: session,
      skipRefresh: isRetry,
    );
  }

  /// [authenticated] là `false` cho lời gọi không đính token (đăng nhập, đăng ký).
  /// Lỗi "tài khoản bị khoá" của những lời gọi đó là câu trả lời cho thao tác
  /// người dùng vừa làm — màn hình gọi tự hiện, không được kích lớp phủ đăng xuất.
  ///
  /// [sentWith] là phiên đã gửi request (`null` với lời gọi không đính token).
  /// [retryAction] chỉ được gọi tối đa một lần: lượt gửi lại đặt [skipRefresh].
  Future<dynamic> _handleResponse(
    http.Response res,
    Future<dynamic> Function() retryAction, {
    required _SentWith? sentWith,
    bool skipRefresh = false,
    bool authenticated = true,
  }) async {
    if (sentWith != null && await _sessionEndedSince(sentWith)) {
      DiagLog.log(
        '[AUTH] bỏ phản hồi HTTP ${res.statusCode} của phiên đã kết thúc',
      );
      throw const StaleSessionException();
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      // Máy chủ phục vụ được trở lại ⇒ bản quyền đã được gia hạn, gỡ khoá màn hình.
      licenseLockNotice.value = null;
      if (res.body.isEmpty) return null;
      return jsonDecode(res.body);
    }

    if (res.statusCode == 401 && !skipRefresh && sentWith != null) {
      final renewed = await _renewTokenOf(sentWith);
      // Kiểm lại sau lượt refresh (có chờ mạng): người dùng có thể vừa đổi tài
      // khoản, và lượt gửi lại sẽ mang token của tài khoản mới.
      if (await _sessionEndedSince(sentWith)) {
        throw const StaleSessionException();
      }
      if (renewed) return await retryAction();
    }

    final parsed = _tryDecodeError(res.body);
    if (parsed != null) {
      final code = parsed['error']?.toString() ?? 'ERROR';
      final message = parsed['message']?.toString() ?? res.body;
      if (code == licenseExpiredErrorCode) {
        licenseLockNotice.value = message;
      }
      if (code == sessionRevokedErrorCode &&
          !skipRefresh &&
          sentWith != null &&
          await _replacedByOwnRotation(sentWith)) {
        return await retryAction();
      }
      if (authenticated) {
        final reason = _sessionEndedReasonOf(code);
        if (reason != null) {
          sessionEndedNotice.value = _sessionEndedNoticeOf(
            reason,
            message,
            parsed,
          );
        }
      }
      throw ApiException(res.statusCode, code, message);
    }
    throw ApiException(res.statusCode, 'ERROR', res.body);
  }

  /// Phiên đã gửi request không còn là phiên hiện tại. Request gửi lúc chưa
  /// đăng nhập không mang dữ liệu của ai nên không bao giờ bị coi là cũ.
  Future<bool> _sessionEndedSince(_SentWith sentWith) async {
    final sentBy = sentWith.userId;
    return sentBy != null && await _storage.readUserId() != sentBy;
  }

  /// Token cũ bị thu hồi vì chính máy này vừa đổi mật khẩu, và token mới đã về.
  ///
  /// Chờ lượt đổi đang chạy (nếu có) xong rồi mới so: phản hồi 403 có thể về
  /// trước cả phản hồi của lời gọi đổi mật khẩu.
  Future<bool> _replacedByOwnRotation(_SentWith sentWith) async {
    final rotation = _credentialRotation;
    if (rotation != null) await rotation;
    final currentToken = await _storage.readToken();
    return currentToken != null &&
        currentToken.isNotEmpty &&
        currentToken != sentWith.token;
  }

  /// Sau 401: `true` khi đã có token dùng được cho phiên đã gửi request.
  Future<bool> _renewTokenOf(_SentWith sentWith) async {
    final currentToken = await _storage.readToken();
    final rotatedMeanwhile =
        currentToken != null &&
        currentToken.isNotEmpty &&
        currentToken != sentWith.token;
    // Một request khác đã refresh xong trong lúc request này còn đang bay —
    // refresh thêm lần nữa sẽ dùng refresh token vừa bị thay thế.
    if (rotatedMeanwhile) return true;
    return _tryRefreshToken();
  }

  /// Đổi refresh token lấy token mới ngay — dùng khi quyền/cờ trong token vừa
  /// đổi phía máy chủ (vd vừa bật 2FA bắt buộc). `true` nếu đã có token mới.
  Future<bool> refreshSession() => _tryRefreshToken();

  Future<bool> _tryRefreshToken() async {
    if (_refreshFuture != null) {
      return _refreshFuture!;
    }

    final completer = _refreshFuture = _refreshSession();

    completer.whenComplete(() {
      _refreshFuture = null;
    });

    return completer;
  }

  /// Đổi refresh token lấy cặp token mới.
  ///
  /// Chỉ xoá phiên khi máy chủ **khẳng định** refresh token không còn giá trị.
  /// Mất mạng hay máy chủ tạm lỗi không nói gì về phiên — xoá phiên lúc đó là
  /// đá người dùng ra màn đăng nhập chỉ vì một lần chập chờn.
  Future<bool> _refreshSession() async {
    final refreshToken = await _storage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      DiagLog.log('[AUTH] gặp 401 nhưng không có refresh token → xoá phiên');
      await _storage.clear();
      return false;
    }
    final userId = await _storage.readUserId() ?? '';
    final username = await _storage.readUsername() ?? '';

    final http.Response res;
    try {
      res = await _client.post(
        _u('/api/auth/refresh'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refreshToken': refreshToken}),
      );
    } catch (e) {
      DiagLog.log('[AUTH] gọi /api/auth/refresh thất bại ($e) → giữ phiên');
      return false;
    }

    // Trong lúc chờ, người dùng có thể đã đăng xuất hoặc đổi tài khoản: kết
    // quả này thuộc phiên cũ, không được ghi đè hay xoá phiên hiện tại.
    if (await _storage.readRefreshToken() != refreshToken) {
      DiagLog.log('[AUTH] phiên đã đổi trong lúc refresh → bỏ kết quả refresh');
      return false;
    }

    if (_isTransientFailure(res.statusCode)) {
      DiagLog.log(
        '[AUTH] refresh gặp lỗi tạm thời (HTTP ${res.statusCode}) → giữ phiên',
      );
      return false;
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      try {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        await _storage.save(
          token: data['token'] as String,
          userId: userId,
          username: username,
          refreshToken: data['refreshToken'] as String,
        );
        return true;
      } catch (e) {
        DiagLog.log('[AUTH] phản hồi refresh không đọc được ($e) → xoá phiên');
      }
    } else {
      DiagLog.log(
        '[AUTH] refresh token bị máy chủ từ chối (HTTP ${res.statusCode}) → xoá phiên',
      );
    }
    await _storage.clear();
    return false;
  }

  static bool _isTransientFailure(int status) =>
      status >= 500 || status == 408 || status == 429;

  SessionEndedReason? _sessionEndedReasonOf(String code) => switch (code) {
    accountDeactivatedErrorCode => SessionEndedReason.accountDeactivated,
    sessionRevokedErrorCode => SessionEndedReason.sessionRevoked,
    _ => null,
  };

  SessionEndedNotice _sessionEndedNoticeOf(
    SessionEndedReason reason,
    String message,
    Map<String, dynamic> body,
  ) {
    final revokedAt = body['revokedAt'];
    return SessionEndedNotice(
      reason,
      message,
      revocationCause: switch (body['revocationReason']) {
        'PASSWORD_CHANGED' => SessionRevocationCause.passwordChanged,
        'PASSWORD_RESET' => SessionRevocationCause.passwordReset,
        'DEVICE_LIMIT_REACHED' => SessionRevocationCause.deviceLimitReached,
        _ => null,
      },
      revokedAt: revokedAt is String ? DateTime.tryParse(revokedAt) : null,
    );
  }

  Map<String, dynamic>? _tryDecodeError(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }
}
