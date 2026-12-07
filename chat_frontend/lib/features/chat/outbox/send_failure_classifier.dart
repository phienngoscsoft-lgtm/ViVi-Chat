import 'dart:async';

import 'package:http/http.dart' as http;

import '../../../data/api_client.dart';
import '../../../core/l10n/current_l10n.dart';

/// Lỗi gửi thuộc loại nào — quyết định tự thử lại hay dừng hẳn.
enum SendFailureKind {
  /// Có thể tự hết: mất mạng, hết giờ chờ, server tạm lỗi → tự gửi lại.
  transient,

  /// Server từ chối vì lý do không tự khắc phục được → báo lỗi, chờ người dùng.
  permanent,
}

class SendFailure {
  final SendFailureKind kind;
  final String code;
  final String userMessage;

  const SendFailure(this.kind, this.code, this.userMessage);

  bool get isTransient => kind == SendFailureKind.transient;
}

/// Bản giữ tệp trên máy không còn — không có gì để tải lên (FR-021).
class OutboxLocalFileMissingException implements Exception {
  const OutboxLocalFileMissingException();
}

const localFileMissingCode = 'LOCAL_FILE_MISSING';
const expiredCode = 'EXPIRED';
const _uploadToStorageFailedCode = 'UPLOAD_TO_STORAGE_FAILED';

const _transientStatusCodes = {0, 401, 408, 425, 429};
String get _fallbackPermanentMessage => currentL10n().sendFailedGeneric;

/// Phân loại lỗi của một lần gửi (research R4).
///
/// Lỗi lạ bị coi là tạm thời: thử lại một lỗi hiếm trong hạn 24 giờ còn hơn
/// đánh hỏng tin của người dùng vì một kiểu lỗi mạng chưa được liệt kê.
SendFailure classifySendFailure(Object error) {
  if (error is OutboxLocalFileMissingException) {
    return SendFailure(
      SendFailureKind.permanent,
      localFileMissingCode,
      currentL10n().sendFailedLocalFileMissing,
    );
  }
  if (error is ApiException) return _classifyApiException(error);
  if (error is TimeoutException) {
    return const SendFailure(SendFailureKind.transient, 'TIMEOUT', '');
  }
  if (error is http.ClientException) {
    return const SendFailure(SendFailureKind.transient, 'NETWORK', '');
  }
  // SocketException (dart:io) không import được trên web — nhận diện theo tên.
  return SendFailure(
    SendFailureKind.transient,
    error.runtimeType.toString(),
    '',
  );
}

SendFailure _classifyApiException(ApiException error) {
  final isServerError = error.status >= 500;
  // Upload thẳng lên kho tệp lỗi thường do chữ ký presign hết hạn hoặc kho tạm
  // trục trặc; lần thử sau xin chữ ký mới nên đáng thử lại.
  final isStorageUpload = error.code == _uploadToStorageFailedCode;
  if (isServerError ||
      isStorageUpload ||
      _transientStatusCodes.contains(error.status)) {
    return SendFailure(SendFailureKind.transient, error.code, error.message);
  }
  final message =
      _localizedMessageFor(error.code) ??
      (error.message.trim().isEmpty
          ? _fallbackPermanentMessage
          : error.message);
  return SendFailure(SendFailureKind.permanent, error.code, message);
}

/// Mã lỗi đã biết → câu theo ngôn ngữ người dùng. Máy chủ chỉ trả tiếng Việt,
/// nên lỗi nào hay gặp thì dịch ở đây thay vì hiện nguyên văn.
String? _localizedMessageFor(String code) {
  final l10n = currentL10n();
  return switch (code) {
    // Feature 039 — sticker cá nhân bị xoá trong lúc tin còn nằm trong hàng đợi,
    // hoặc (gọi thẳng API) sticker cá nhân của người khác.
    'STICKER_DELETED' => l10n.personalStickerRemovedOnSend,
    'PERSONAL_STICKER_NOT_OWNED' => l10n.personalStickerNotOwned,
    _ => null,
  };
}
