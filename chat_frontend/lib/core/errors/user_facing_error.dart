import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../../data/api_client.dart';
import '../l10n/current_l10n.dart';
import '../widgets/app_toast.dart';
import '../utils/diag_log.dart';

/// Chuyển một ngoại lệ bất kỳ thành câu thông báo người dùng phổ thông đọc hiểu.
///
/// Trước đây UI nội suy thẳng `$e` vào toast nên người dùng nhìn thấy
/// `ApiException(500, INTERNAL_ERROR): could not execute statement...` hay
/// `SocketException: Failed host lookup`. Với người không làm IT, các chuỗi này
/// vô nghĩa và gây hoảng. Chi tiết kỹ thuật vẫn được giữ — nhưng chuyển vào
/// `sync_diag.log` qua [DiagLog], nơi chỉ người hỗ trợ mới đọc.
String get defaultErrorMessage => currentL10n().errGeneric;

/// Lỗi đã mang sẵn câu thông báo an toàn, hiện thẳng cho người dùng.
///
/// Dùng khi lỗi đã được làm sạch ở nơi khác rồi mới chuyển tới — vd cửa sổ
/// xem ảnh riêng nhận lỗi từ cửa sổ chính qua IPC: ngoại lệ gốc ở lại cửa sổ
/// chính, chỉ câu thông báo đi qua.
class SanitizedErrorMessage implements Exception {
  const SanitizedErrorMessage(this.message);

  final String message;

  @override
  String toString() => 'SanitizedErrorMessage($message)';
}

/// Câu thông báo an toàn cho [error]; [fallback] dùng khi không nhận diện được.
String friendlyErrorMessage(Object? error, {String? fallback}) {
  final l10n = currentL10n();
  fallback ??= l10n.errGeneric;
  if (error == null) return fallback;
  if (error is SanitizedErrorMessage) return error.message;
  if (error is ApiException) return _messageForApi(error, fallback);
  if (error is TimeoutException) return l10n.errTimeout;
  if (error is http.ClientException) return l10n.errNetwork;
  // SocketException/HandshakeException thuộc dart:io — không import được trên
  // web, nên nhận diện theo tên kiểu thay vì `is`.
  final typeName = error.runtimeType.toString();
  if (typeName.contains('SocketException') ||
      typeName.contains('HandshakeException') ||
      typeName.contains('HttpException')) {
    return l10n.errNetwork;
  }
  return fallback;
}

String _messageForApi(ApiException error, String fallback) {
  final l10n = currentL10n();
  // Mã nghiệp vụ được ưu tiên hơn status: 503 LDAP_UNAVAILABLE phải nói "máy chủ
  // xác thực của công ty", không phải "lỗi máy chủ" chung (feature 041).
  switch (error.code) {
    case ldapUnavailableErrorCode:
      return l10n.errLdapUnavailable;
    case ldapAccessDeniedErrorCode:
      return l10n.errLdapAccessDenied;
    case passwordManagedByLdapErrorCode:
      return l10n.errPasswordManagedByLdap;
    case invalidTwoFactorCodeErrorCode:
      return l10n.errInvalidTwoFactorCode;
    case twoFactorChallengeExpiredErrorCode:
      return l10n.errTwoFactorChallengeExpired;
    case twoFactorSetupRequiredErrorCode:
      return l10n.errTwoFactorSetupRequired;
  }
  switch (error.status) {
    case 401:
      return l10n.errSessionExpired;
    case 403:
      return _serverText(error) ?? l10n.errForbidden;
    case 404:
      return _serverText(error) ?? l10n.errNotFound;
    case 413:
      return l10n.errPayloadTooLarge;
    case 429:
      return l10n.errTooManyRequests;
  }
  if (error.status >= 500 || error.status == 0) return l10n.errServer;
  return _serverText(error) ?? fallback;
}

/// Thông điệp do máy chủ gửi, chỉ khi nó thực sự là câu nói với người dùng.
///
/// Lỗi nghiệp vụ backend trả câu tiếng Việt rõ nghĩa ("Nhóm đã bị giải tán") —
/// giữ nguyên thì tốt hơn mọi câu chung chung. Nhưng lỗi ngoài dự kiến lại trả
/// nguyên văn message của exception Java, nên phải lọc.
String? _serverText(ApiException error) {
  final text = error.message.trim();
  if (text.isEmpty || _looksTechnical(text)) return null;
  return text;
}

/// Dấu hiệu chuỗi là thông tin kỹ thuật chứ không phải câu cho người dùng.
bool _looksTechnical(String text) {
  if (text.length > 180) return true;
  if (text.contains('\n')) return true;
  const technicalMarkers = [
    'Exception',
    'exception',
    'Throwable',
    'java.',
    'org.springframework',
    'com.example',
    'jakarta.',
    'SQL',
    'sql',
    'null',
    'Stack',
    'stack trace',
    '#0',
    '<html',
    '{"',
  ];
  return technicalMarkers.any(text.contains);
}

/// Hiện toast lỗi thân thiện, đồng thời ghi nguyên văn ngoại lệ vào log chẩn đoán.
///
/// [action] là việc người dùng vừa làm ("Thêm thành viên thất bại") — giữ lại để
/// họ biết thao tác nào hỏng; phần sau dấu hai chấm là lý do đã được làm sạch.
void showErrorToast(
  BuildContext context,
  Object? error, {
  String? action,
  String? fallback,
}) {
  DiagLog.log('[UI-ERROR] ${action ?? 'thao tác'}: $error');
  // Thao tác của tài khoản vừa đăng xuất/đổi đi — báo lỗi lúc này là báo cho
  // người đang dùng tài khoản khác về việc họ không hề làm.
  if (error is StaleSessionException) return;
  final reason = friendlyErrorMessage(error, fallback: fallback);
  AppToast.show(context, action == null ? reason : '$action: $reason');
}
