import 'dart:async';
import 'dart:convert';
import 'dart:math' show min;
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/env.dart';
import 'api_client.dart';
import 'models/attachment.dart';
import '../core/l10n/current_l10n.dart';

/// Repository upload attachment (Feature 008).
///
/// Thay vì gửi multipart bytes trực tiếp lên API Server, client:
/// 1. Gọi API `/api/attachments/presign` lấy Pre-signed PUT URL & metadata.
/// 2. Gửi raw bytes trực tiếp lên URL đó để giải phóng tải của API Server.
class AttachmentRepository {
  /// Trần dung lượng tệp thường (không phải ảnh/video) — khớp mặc định
  /// `APP_STORAGE_MAX_FILE_MB` của backend. Server vẫn là nơi kiểm cuối; client
  /// chặn sớm để không nạp tệp khổng lồ vào RAM rồi mới bị từ chối.
  static const int maxGenericFileMb = 200;
  static const int maxGenericFileBytes = maxGenericFileMb * 1024 * 1024;

  final ApiClient _api;

  /// Feature 016 — dedupe các request refresh link đang bay theo attachmentId
  /// (gallery render hàng loạt bubble cùng lúc không bắn N request trùng).
  final Map<String, Future<Attachment>> _inFlightRefresh = {};

  AttachmentRepository(this._api);

  /// Feature 016 — Xin link tải mới cho attachment khi presigned URL trong
  /// payload hết hạn. Trả [Attachment] rút gọn chỉ có url/urlExpiresAt mới
  /// (caller dùng `copyWithUrl` trên attachment gốc).
  Future<Attachment> refreshUrl(String attachmentId) {
    return _inFlightRefresh.putIfAbsent(attachmentId, () async {
      try {
        final res =
            await _api.get('/api/attachments/$attachmentId/url')
                as Map<String, dynamic>;
        return Attachment(
          id: attachmentId,
          url: Env.fixLocalhost(res['url'] as String),
          urlExpiresAt: (res['expiresAt'] as num?)?.toInt(),
          mime: 'application/octet-stream',
          size: 0,
        );
      } finally {
        _inFlightRefresh.remove(attachmentId);
      }
    });
  }

  /// Tải nội dung văn bản của một attachment — xem [fetchPresignedText].
  Future<String> fetchTextContent(String url) => fetchPresignedText(url);

  /// Upload file `bytes` với `filename` lên backend/storage; tự động lấy
  /// pre-signed PUT URL, decode image dimensions local (nếu là ảnh) và upload
  /// trực tiếp.
  ///
  /// Throws [ApiException] nếu size/mime không hợp lệ hoặc upload thất bại.
  Future<Attachment> upload(
    List<int> bytes, {
    required String filename,
    int? durationMs,
    void Function(double progress)? onProgress,
  }) async {
    final mime = mimeTypeFor(filename);

    int? width;
    int? height;
    if (mime.startsWith('image/')) {
      try {
        final image = await decodeImageFromList(Uint8List.fromList(bytes));
        width = image.width;
        height = image.height;
      } catch (_) {
        // Bỏ qua nếu lỗi decode
      }
    }

    final presignRes =
        await _api.post(
              '/api/attachments/presign',
              body: {
                'name': filename,
                'mime': mime,
                'size': bytes.length,
                'width': ?width,
                'height': ?height,
                'durationMs': ?durationMs,
              },
            )
            as Map<String, dynamic>;

    final uploadUrl = presignRes['uploadUrl'] as String;
    final attachmentJson = presignRes['attachment'] as Map<String, dynamic>;

    final source = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    final request =
        _StreamBodyRequest(
            'PUT',
            Uri.parse(uploadUrl),
            uploadBodyWithProgress(source, onProgress: onProgress),
          )
          ..contentLength = source.length
          ..headers['Content-Type'] = mime;

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        response.statusCode,
        'UPLOAD_TO_STORAGE_FAILED',
        'Upload file lên storage thất bại: ${response.body}',
      );
    }

    return Attachment.fromJson(attachmentJson);
  }

  /// Mime suy từ đuôi tệp — cùng luật dùng khi xin presign, để bong bóng chờ
  /// gửi (feature 033) biết tệp là ảnh hay tệp thường trước khi tải lên.
  static String mimeTypeFor(String filename) {
    final ext = filename.split('.').last.toLowerCase();
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      case 'pdf':
        return 'application/pdf';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'ppt':
        return 'application/vnd.ms-powerpoint';
      case 'pptx':
        return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      case 'zip':
        return 'application/zip';
      case 'rar':
        return 'application/x-rar-compressed';
      case '7z':
        return 'application/x-7z-compressed';
      case 'tar':
        return 'application/x-tar';
      case 'gz':
        return 'application/gzip';
      case 'txt':
        return 'text/plain';
      case 'csv':
        return 'text/csv';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'webm':
        return 'audio/webm';
      case 'aac':
        return 'audio/aac';
      case 'm4a':
        return 'audio/m4a';
      case 'ogg':
        return 'audio/ogg';
      case 'json':
        return 'application/json';
      case 'xml':
        return 'application/xml';
      case 'md':
        return 'text/markdown';
      case 'html':
        return 'text/html';
      // Đuôi ngoài bảng map → octet-stream; backend chấp nhận mọi định dạng
      // và tự ghi nhận mime thật (Tika) khi gắn vào tin nhắn.
      default:
        return 'application/octet-stream';
    }
  }
}

final attachmentRepositoryProvider = Provider<AttachmentRepository>((ref) {
  return AttachmentRepository(ref.watch(apiClientProvider));
});

/// Tải nội dung văn bản từ storage URL đã presign — không cần token, nên cửa
/// sổ xem riêng trên desktop (không có [ApiClient]) cũng dùng được.
///
/// Giải mã UTF-8 với `allowMalformed` để văn bản tiếng Việt không vỡ khi
/// storage không kèm charset trong `Content-Type`.
///
/// Ném [ApiException] để caller xử lý lỗi thống nhất với các đường gọi API
/// khác — 403 nghĩa là link đã hết hạn hoặc mất quyền.
Future<String> fetchPresignedText(String url) async {
  final res = await http.get(Uri.parse(url));
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw ApiException(
      res.statusCode,
      'FETCH_TEXT_FAILED',
      currentL10n().cannotLoadTextFile,
    );
  }
  return utf8.decode(res.bodyBytes, allowMalformed: true);
}

/// Kích thước mỗi mảnh khi đẩy tệp lên storage.
const int _uploadChunkBytes = 64 * 1024;

/// Thân request tải lên dạng stream KÉO: mảnh sau chỉ được tạo khi tầng mạng
/// đã nhận mảnh trước (subscription bị tạm dừng lúc socket còn bận), nên
/// [onProgress] đi theo dữ liệu thực sự ra mạng. Trước đây cả tệp được đẩy
/// vào bộ đệm ngay từ đầu — thanh % nhảy lên 100% trong một giây rồi đứng yên
/// suốt thời gian tải thật.
@visibleForTesting
Stream<List<int>> uploadBodyWithProgress(
  Uint8List source, {
  void Function(double progress)? onProgress,
}) async* {
  final totalBytes = source.length;
  for (var start = 0; start < totalBytes; start += _uploadChunkBytes) {
    final end = min(start + _uploadChunkBytes, totalBytes);
    // View thay vì sublist: không sao chép lại cả tệp thành từng mảnh.
    yield Uint8List.sublistView(source, start, end);
    onProgress?.call(end / totalBytes);
  }
}

/// `http.StreamedRequest` chỉ cho đẩy vào sink (không biết bên đọc có theo kịp
/// không) — request này nhận thẳng một stream để giữ được cơ chế kéo ở trên.
class _StreamBodyRequest extends http.BaseRequest {
  _StreamBodyRequest(super.method, super.url, this._body);

  final Stream<List<int>> _body;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_body);
  }
}
