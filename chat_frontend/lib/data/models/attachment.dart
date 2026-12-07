import '../../core/env.dart';

/// Feature 019/020/021 — Khả năng "xem nhanh" của một attachment khi người dùng
/// chạm vào trong khung chat. Quyết định mở viewer in-app nào, hay chỉ tải về.
/// `office` (020): Word/Excel/PowerPoint — xem qua viewer online (Office Online).
/// `text` (021): văn bản thuần (txt/md/json/csv/log/xml/yaml...) — đọc nội dung
/// rồi hiển thị in-app (JSON tô thụt lề, CSV dạng bảng, còn lại monospace).
enum PreviewKind { image, video, pdf, office, text, downloadOnly }

/// MIME của tài liệu PDF.
const _pdfMime = 'application/pdf';

/// MIME generic khi server không nhận diện được định dạng — lúc này mới dựa
/// vào đuôi file để đoán PDF/Office (đuôi kém tin cậy hơn mime nên chỉ làm lưới đỡ).
const _genericMimes = <String>{
  'application/octet-stream',
  'binary/octet-stream',
  '',
};

/// Feature 020 — MIME tài liệu Office xem nhanh qua viewer online.
const _officeMimes = <String>{
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
};

/// Đuôi file Office (lưới đỡ khi mime generic).
const _officeExtensions = <String>{'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx'};

/// Feature 021 — MIME văn bản thuần xem nhanh in-app ngoài nhóm `text/*`
/// (nhóm `text/*` đã bắt bằng prefix). JSON/XML/YAML thường mang mime
/// `application/*` nên phải liệt kê tường minh.
const _textMimes = <String>{
  'application/json',
  'application/xml',
  'application/x-yaml',
  'application/yaml',
  'text/yaml',
};

/// Feature 021 — Đuôi file văn bản (lưới đỡ khi mime generic hoặc lệch chuẩn).
const _textExtensions = <String>{
  'txt',
  'md',
  'markdown',
  'json',
  'csv',
  'tsv',
  'log',
  'xml',
  'yaml',
  'yml',
  'ini',
  'conf',
};

/// Feature 008 — Metadata attachment đính kèm tin nhắn (ảnh/video). Mirror
/// shape của `DmDtos.AttachmentRef` backend. Bubble dùng các field này để
/// render ảnh inline, video player, fullscreen viewer.
///
/// Feature 016 — `url` là presigned GET ngắn hạn, hết hạn tại [urlExpiresAt]
/// (epoch millis). Client dùng [id] làm cache key ổn định (URL đổi chữ ký mỗi
/// lần cấp) và gọi `GET /api/attachments/{id}/url` để lấy link mới.
class Attachment {
  final String? id;
  final String url;
  final int? urlExpiresAt;
  final String mime;
  final int size;
  final String? name;
  final int? width;
  final int? height;
  final int? durationMs;

  /// Feature 031 — Diện lưu trữ trong kho cá nhân: `PERMANENT` hoặc `TEMPORARY`.
  /// Null với mọi hội thoại 1-1 và nhóm — hạn mức không áp cho chúng.
  final String? storageClass;

  /// Mốc hết hạn (epoch millis), chỉ có khi [storageClass] là `TEMPORARY`.
  final int? expiresAt;

  const Attachment({
    this.id,
    required this.url,
    this.urlExpiresAt,
    required this.mime,
    required this.size,
    this.name,
    this.width,
    this.height,
    this.durationMs,
    this.storageClass,
    this.expiresAt,
  });

  factory Attachment.fromJson(Map<String, dynamic> json) => Attachment(
    id: json['id'] as String?,
    url: Env.fixLocalhost(json['url'] as String),
    urlExpiresAt: (json['urlExpiresAt'] as num?)?.toInt(),
    mime: json['mime'] as String,
    size: (json['size'] as num).toInt(),
    name: json['name'] as String?,
    width: (json['width'] as num?)?.toInt(),
    height: (json['height'] as num?)?.toInt(),
    durationMs: (json['durationMs'] as num?)?.toInt(),
    storageClass: json['storageClass'] as String?,
    expiresAt: (json['expiresAt'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    'url': url,
    if (urlExpiresAt != null) 'urlExpiresAt': urlExpiresAt,
    'mime': mime,
    'size': size,
    if (name != null) 'name': name,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (durationMs != null) 'durationMs': durationMs,
    if (storageClass != null) 'storageClass': storageClass,
    if (expiresAt != null) 'expiresAt': expiresAt,
  };

  /// Feature 016 — Shape gửi trong `SendMessageRequest.attachment`: server chỉ
  /// nhận `attachmentId`, metadata lấy từ bản ghi đã kiểm chứng phía server.
  Map<String, dynamic> toSendRef() => {'attachmentId': id};

  /// Link tải đã quá hạn (hoặc không rõ hạn với attachment kiểu cũ → coi như
  /// còn dùng được, backend fallback xử lý).
  bool get isUrlExpired =>
      urlExpiresAt != null &&
      DateTime.now().millisecondsSinceEpoch >= urlExpiresAt!;

  Attachment copyWithUrl({required String url, int? urlExpiresAt}) =>
      Attachment(
        id: id,
        url: url,
        urlExpiresAt: urlExpiresAt,
        mime: mime,
        size: size,
        name: name,
        width: width,
        height: height,
        durationMs: durationMs,
        storageClass: storageClass,
        expiresAt: expiresAt,
      );

  /// Nội dung đang ở diện lưu tạm — client vẽ nhãn "còn N ngày" (FR-012).
  bool get isTemporary => storageClass == 'TEMPORARY';

  bool get isImage => mime.startsWith('image/');
  bool get isVideo => mime.startsWith('video/');
  bool get isFile => !isImage && !isVideo;

  /// Feature 019 — Suy ra khả năng xem nhanh in-app. Ưu tiên mime; chỉ khi mime
  /// generic mới xét đuôi `.pdf` (xem [contracts/preview-dispatch.md] C1–C8).
  PreviewKind get previewKind {
    if (isImage) return PreviewKind.image;
    if (isVideo) return PreviewKind.video;
    if (mime == _pdfMime) return PreviewKind.pdf;
    if (_genericMimes.contains(mime) && _hasPdfExtension) {
      return PreviewKind.pdf;
    }
    if (_isOffice) return PreviewKind.office;
    if (_isText) return PreviewKind.text;
    return PreviewKind.downloadOnly;
  }

  bool get _hasPdfExtension => (name ?? '').toLowerCase().endsWith('.pdf');

  /// Feature 021 — văn bản thuần: mọi mime `text/*`, hoặc mime `application/*`
  /// văn bản đã liệt kê, hoặc mime generic + đuôi văn bản (lưới đỡ).
  bool get _isText {
    if (mime.startsWith('text/')) return true;
    if (_textMimes.contains(mime)) return true;
    return _genericMimes.contains(mime) && _textExtensions.contains(_extension);
  }

  /// Feature 020 — tài liệu Office: mime chính, đuôi phụ khi mime generic.
  bool get _isOffice {
    if (_officeMimes.contains(mime)) return true;
    return _genericMimes.contains(mime) &&
        _officeExtensions.contains(_extension);
  }

  String get _extension {
    final n = name ?? '';
    final dot = n.lastIndexOf('.');
    if (dot < 0 || dot == n.length - 1) return '';
    return n.substring(dot + 1).toLowerCase();
  }

  /// Aspect ratio (width/height) cho image; null nếu thiếu metadata.
  double? get aspectRatio {
    if (width == null || height == null || height == 0) return null;
    return width! / height!;
  }
}
