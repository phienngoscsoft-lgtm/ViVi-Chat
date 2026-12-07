// Models cho Feature 018 — Search-in-Conversation.
// Mirror DTO `MessageSearchDtos.SearchHitDto` ở backend.

/// Một kết quả search. Tuỳ [contentType]:
/// - "text": [text] non-null, các field attachment null.
/// - "file": [attachmentName], [attachmentUrl], [attachmentMime],
///   [attachmentSize] non-null; [text] có thể null.
class SearchHit {
  final String messageId;
  final String senderId;
  final String contentType;
  final String? text;
  final String? attachmentName;
  final String? attachmentUrl;
  final String? attachmentMime;
  final int? attachmentSize;
  final DateTime createdAt;

  const SearchHit({
    required this.messageId,
    required this.senderId,
    required this.contentType,
    this.text,
    this.attachmentName,
    this.attachmentUrl,
    this.attachmentMime,
    this.attachmentSize,
    required this.createdAt,
  });

  bool get isFile => contentType == 'file';

  factory SearchHit.fromJson(Map<String, dynamic> json) => SearchHit(
    messageId: json['messageId'] as String,
    senderId: json['senderId'] as String,
    contentType: json['contentType'] as String,
    text: json['text'] as String?,
    attachmentName: json['attachmentName'] as String?,
    attachmentUrl: json['attachmentUrl'] as String?,
    attachmentMime: json['attachmentMime'] as String?,
    attachmentSize: (json['attachmentSize'] as num?)?.toInt(),
    createdAt: _parseTs(json['createdAt'])!,
  );
}

/// Page generic dùng cursor pagination cho search.
/// [nextBefore] = createdAt của hit cuối nếu còn page sau; null nếu hết.
class SearchPage<T> {
  final List<T> items;
  final DateTime? nextBefore;

  const SearchPage({required this.items, this.nextBefore});

  factory SearchPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) itemFromJson,
  ) {
    final raw = (json['items'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(itemFromJson)
        .toList(growable: false);
    return SearchPage<T>(items: raw, nextBefore: _parseTs(json['nextBefore']));
  }
}

DateTime? _parseTs(dynamic v) {
  if (v == null) return null;
  if (v is String) return DateTime.tryParse(v);
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  return null;
}
