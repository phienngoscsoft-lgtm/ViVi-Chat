/// Feature 031 — Dung lượng kho cá nhân và mục trong màn dọn dẹp.
///
/// Hạn mức và ngưỡng cảnh báo do server quyết định và gửi kèm mỗi phản hồi:
/// đổi biến môi trường là mọi nền tảng đổi theo, không phải phát hành lại app.
library;

import '../../core/l10n/current_l10n.dart';

/// Trạng thái dung lượng, server suy sẵn để bốn nền tảng không lặp phép so ngưỡng.
enum StorageState {
  ok,
  nearFull,
  overQuota;

  static StorageState parse(String? wire) => switch (wire) {
    'NEAR_FULL' => StorageState.nearFull,
    'OVER_QUOTA' => StorageState.overQuota,
    _ => StorageState.ok,
  };

  bool get needsAttention => this != StorageState.ok;
}

class MyDocumentsStorage {
  final int usedBytes;
  final int quotaBytes;
  final int warnPercent;
  final StorageState state;
  final List<StorageBreakdownEntry> breakdown;
  final TemporarySummary temporary;

  const MyDocumentsStorage({
    required this.usedBytes,
    required this.quotaBytes,
    required this.warnPercent,
    required this.state,
    required this.breakdown,
    required this.temporary,
  });

  factory MyDocumentsStorage.fromJson(Map<String, dynamic> json) =>
      MyDocumentsStorage(
        usedBytes: (json['usedBytes'] as num).toInt(),
        quotaBytes: (json['quotaBytes'] as num).toInt(),
        warnPercent: (json['warnPercent'] as num).toInt(),
        state: StorageState.parse(json['state'] as String?),
        breakdown: (json['breakdown'] as List<dynamic>? ?? [])
            .map(
              (e) => StorageBreakdownEntry.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
        temporary: TemporarySummary.fromJson(
          json['temporary'] as Map<String, dynamic>? ?? const {},
        ),
      );

  /// Tỉ lệ đã dùng, chặn ở 1.0 để thanh tiến trình không tràn khi vượt trần.
  double get ratio =>
      quotaBytes <= 0 ? 0 : (usedBytes / quotaBytes).clamp(0.0, 1.0);

  int get percent => quotaBytes <= 0 ? 0 : (usedBytes * 100 ~/ quotaBytes);

  int get freeBytes => (quotaBytes - usedBytes).clamp(0, quotaBytes);
}

class StorageBreakdownEntry {
  final String kind;
  final int bytes;
  final int count;

  const StorageBreakdownEntry({
    required this.kind,
    required this.bytes,
    required this.count,
  });

  factory StorageBreakdownEntry.fromJson(Map<String, dynamic> json) =>
      StorageBreakdownEntry(
        kind: json['kind'] as String,
        bytes: (json['bytes'] as num).toInt(),
        count: (json['count'] as num).toInt(),
      );

  String get label => switch (kind) {
    'image' => currentL10n().storageKindImage,
    'video' => currentL10n().storageKindVideo,
    'audio' => currentL10n().voiceMessage,
    _ => currentL10n().storageKindFile,
  };
}

/// Nội dung lưu tạm — không tính vào [MyDocumentsStorage.usedBytes] nhưng cần
/// cho cảnh báo "sắp mất nội dung".
class TemporarySummary {
  final int count;
  final int bytes;
  final int? nextExpiryAt;

  const TemporarySummary({
    required this.count,
    required this.bytes,
    this.nextExpiryAt,
  });

  factory TemporarySummary.fromJson(Map<String, dynamic> json) =>
      TemporarySummary(
        count: (json['count'] as num?)?.toInt() ?? 0,
        bytes: (json['bytes'] as num?)?.toInt() ?? 0,
        nextExpiryAt: (json['nextExpiryAt'] as num?)?.toInt(),
      );

  bool get isEmpty => count == 0;
}

/// Một dòng trong màn dọn dẹp.
class CleanupItem {
  final String messageId;
  final String kind;
  final String? name;
  final int sizeBytes;
  final String storageClass;
  final int? expiresAt;
  final int createdAt;
  final String? thumbnailUrl;
  final String? sourceMessageId;

  /// Null khi tin gốc đã bị thu hồi hoặc xoá — client vô hiệu hành động
  /// "về tin nhắn gốc" thay vì dẫn người dùng tới màn trống (FR-021).
  final String? sourceConversationId;

  const CleanupItem({
    required this.messageId,
    required this.kind,
    this.name,
    required this.sizeBytes,
    required this.storageClass,
    this.expiresAt,
    required this.createdAt,
    this.thumbnailUrl,
    this.sourceMessageId,
    this.sourceConversationId,
  });

  factory CleanupItem.fromJson(Map<String, dynamic> json) => CleanupItem(
    messageId: json['messageId'] as String,
    kind: json['kind'] as String,
    name: json['name'] as String?,
    sizeBytes: (json['sizeBytes'] as num).toInt(),
    storageClass: json['storageClass'] as String,
    expiresAt: (json['expiresAt'] as num?)?.toInt(),
    createdAt: (json['createdAt'] as num).toInt(),
    thumbnailUrl: json['thumbnailUrl'] as String?,
    sourceMessageId: json['sourceMessageId'] as String?,
    sourceConversationId: json['sourceConversationId'] as String?,
  );

  bool get isTemporary => storageClass == 'TEMPORARY';

  bool get canJumpToSource => sourceConversationId != null;
}

class CleanupItemPage {
  final List<CleanupItem> items;
  final String? nextCursor;

  const CleanupItemPage({required this.items, this.nextCursor});

  factory CleanupItemPage.fromJson(Map<String, dynamic> json) =>
      CleanupItemPage(
        items: (json['items'] as List<dynamic>? ?? [])
            .map((e) => CleanupItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        nextCursor: json['nextCursor'] as String?,
      );
}

class DeleteItemsResult {
  final int deletedCount;
  final int freedBytes;
  final int usedBytes;

  const DeleteItemsResult({
    required this.deletedCount,
    required this.freedBytes,
    required this.usedBytes,
  });

  factory DeleteItemsResult.fromJson(Map<String, dynamic> json) =>
      DeleteItemsResult(
        deletedCount: (json['deletedCount'] as num).toInt(),
        freedBytes: (json['freedBytes'] as num).toInt(),
        usedBytes: (json['usedBytes'] as num).toInt(),
      );
}

/// Định dạng dung lượng cho người đọc: "1,5 MB", "820 KB".
String formatBytes(int bytes) {
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  if (bytes >= gb) {
    return '${(bytes / gb).toStringAsFixed(1).replaceAll('.', ',')} GB';
  }
  if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(1).replaceAll('.', ',')} MB';
  }
  if (bytes >= kb) return '${(bytes / kb).round()} KB';
  return '$bytes B';
}

/// Số ngày còn lại trước khi một mục lưu tạm bị xoá; 0 nghĩa là hôm nay.
int daysUntil(int expiresAtMillis) {
  final remaining = DateTime.fromMillisecondsSinceEpoch(
    expiresAtMillis,
  ).difference(DateTime.now());
  return remaining.isNegative ? 0 : remaining.inDays;
}
