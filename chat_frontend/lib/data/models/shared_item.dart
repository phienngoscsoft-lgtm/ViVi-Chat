import '../../core/env.dart';
import '../../core/l10n/current_l10n.dart';

// Items hiển thị trong panel info — Feature 013.
// Mirror DTO `MediaItemDto / FileItemDto / LinkItemDto` ở backend.

class MediaItem {
  final String messageId;
  final String senderId;
  final String contentType; // "image" | "video"
  final String url;
  final String? mime;
  final int? width;
  final int? height;
  final int? durationMs;
  final DateTime createdAt;

  /// Feature 031 — Diện lưu trữ trong kho cá nhân; null ở hội thoại thường.
  final String? storageClass;
  final int? expiresAt;

  const MediaItem({
    required this.messageId,
    required this.senderId,
    required this.contentType,
    required this.url,
    this.mime,
    this.width,
    this.height,
    this.durationMs,
    required this.createdAt,
    this.storageClass,
    this.expiresAt,
  });

  bool get isVideo => contentType == 'video';

  bool get isGif =>
      (mime?.toLowerCase() == 'image/gif') ||
      url.toLowerCase().split('?').first.endsWith('.gif');

  bool get isTemporary => storageClass == 'TEMPORARY';

  factory MediaItem.fromJson(Map<String, dynamic> json) => MediaItem(
    messageId: json['messageId'] as String,
    senderId: json['senderId'] as String,
    contentType: json['contentType'] as String,
    url: Env.fixLocalhost(json['url'] as String),
    mime: json['mime'] as String?,
    width: (json['width'] as num?)?.toInt(),
    height: (json['height'] as num?)?.toInt(),
    durationMs: (json['durationMs'] as num?)?.toInt(),
    createdAt: _parseTs(json['createdAt'])!,
    storageClass: json['storageClass'] as String?,
    expiresAt: (json['expiresAt'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'messageId': messageId,
    'senderId': senderId,
    'contentType': contentType,
    'url': url,
    if (mime != null) 'mime': mime,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (durationMs != null) 'durationMs': durationMs,
    'createdAt': createdAt.toIso8601String(),
  };
}

class FileItem {
  final String messageId;
  final String senderId;
  final String name;
  final String url;
  final String? mime;
  final int? sizeBytes;
  final DateTime createdAt;

  /// Feature 031 — Diện lưu trữ trong kho cá nhân; null ở hội thoại thường.
  final String? storageClass;
  final int? expiresAt;

  const FileItem({
    required this.messageId,
    required this.senderId,
    required this.name,
    required this.url,
    this.mime,
    this.sizeBytes,
    required this.createdAt,
    this.storageClass,
    this.expiresAt,
  });

  bool get isTemporary => storageClass == 'TEMPORARY';

  factory FileItem.fromJson(Map<String, dynamic> json) => FileItem(
    messageId: json['messageId'] as String,
    senderId: json['senderId'] as String,
    name: (json['name'] as String?) ?? currentL10n().unnamedFile,
    url: Env.fixLocalhost(json['url'] as String),
    mime: json['mime'] as String?,
    sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
    createdAt: _parseTs(json['createdAt'])!,
    storageClass: json['storageClass'] as String?,
    expiresAt: (json['expiresAt'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'messageId': messageId,
    'senderId': senderId,
    'name': name,
    'url': url,
    if (mime != null) 'mime': mime,
    if (sizeBytes != null) 'sizeBytes': sizeBytes,
    'createdAt': createdAt.toIso8601String(),
  };
}

class LinkItem {
  final String messageId;
  final String senderId;
  final String url;
  final String domain;
  final String? snippet;
  final DateTime createdAt;

  const LinkItem({
    required this.messageId,
    required this.senderId,
    required this.url,
    required this.domain,
    this.snippet,
    required this.createdAt,
  });

  factory LinkItem.fromJson(Map<String, dynamic> json) => LinkItem(
    messageId: json['messageId'] as String,
    senderId: json['senderId'] as String,
    url: Env.fixLocalhost(json['url'] as String),
    domain: json['domain'] as String,
    snippet: json['snippet'] as String?,
    createdAt: _parseTs(json['createdAt'])!,
  );

  Map<String, dynamic> toJson() => {
    'messageId': messageId,
    'senderId': senderId,
    'url': url,
    'domain': domain,
    if (snippet != null) 'snippet': snippet,
    'createdAt': createdAt.toIso8601String(),
  };
}

class VoiceItem {
  final String messageId;
  final String senderId;
  final String url;
  final String? mime;
  final int? durationMs;
  final DateTime createdAt;

  const VoiceItem({
    required this.messageId,
    required this.senderId,
    required this.url,
    this.mime,
    this.durationMs,
    required this.createdAt,
  });

  factory VoiceItem.fromJson(Map<String, dynamic> json) => VoiceItem(
    messageId: json['messageId'] as String,
    senderId: json['senderId'] as String,
    url: Env.fixLocalhost(json['url'] as String),
    mime: json['mime'] as String?,
    durationMs: (json['durationMs'] as num?)?.toInt(),
    createdAt: _parseTs(json['createdAt'])!,
  );
}

/// Feature 030 — Tin văn bản thuần, cho tab "Văn bản" của kho lưu trữ.
///
/// Không gồm tin có link: chúng đã thuộc tab "Liên kết", để ở cả hai chỗ thì
/// người dùng tìm hai lần cùng một thứ.
class TextItem {
  final String messageId;
  final String senderId;
  final String text;
  final DateTime createdAt;

  const TextItem({
    required this.messageId,
    required this.senderId,
    required this.text,
    required this.createdAt,
  });

  factory TextItem.fromJson(Map<String, dynamic> json) => TextItem(
    messageId: json['messageId'] as String,
    senderId: json['senderId'] as String,
    text: json['text'] as String? ?? '',
    createdAt: _parseTs(json['createdAt'])!,
  );
}

/// Page generic dùng chung cho pagination cursor `before` (Feature 013).
class Page<T> {
  final List<T> items;
  final DateTime? nextBefore;

  const Page({required this.items, this.nextBefore});

  factory Page.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) itemFromJson,
  ) {
    final raw = (json['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(itemFromJson)
        .toList(growable: false);
    return Page<T>(items: raw, nextBefore: _parseTs(json['nextBefore']));
  }
}

DateTime? _parseTs(dynamic v) {
  if (v == null) return null;
  if (v is String) return DateTime.tryParse(v);
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  return null;
}
