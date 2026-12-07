import '../../../../core/errors/user_facing_error.dart';
import '../../../../core/l10n/current_l10n.dart';
import '../../../../data/api_client.dart';
import '../../../../data/models/personal_sticker_collection.dart';
import 'sticker_image_preparation.dart';

/// Feature 039 — Câu báo lỗi cho người dùng khi tạo / lưu / xoá sticker cá nhân.
///
/// Ánh xạ theo MÃ lỗi chứ không hiện thẳng `message` của máy chủ: máy chủ chỉ có
/// tiếng Việt, còn ứng dụng có cả tiếng Anh. [quota] (nếu có) cho biết con số
/// giới hạn thật của bản cài đặt để câu báo khớp với cấu hình máy chủ.
String personalStickerErrorMessage(
  Object error, {
  PersonalStickerQuota? quota,
  String? fallback,
}) {
  final l10n = currentL10n();
  if (error is StickerSourceTooLargeException) {
    return l10n.personalStickerImageTooLarge;
  }
  if (error is StickerSourceUnreadableException) {
    return l10n.personalStickerInvalidImage;
  }
  if (error is StickerSourceUnsupportedFormatException) {
    return l10n.personalStickerUnsupportedFormat;
  }
  if (error is StickerSourceGifException) {
    return l10n.personalStickerGifNotSupported;
  }
  if (error is ApiException) {
    final message = switch (error.code) {
      'STICKER_COLLECTION_FULL' => l10n.personalStickerCollectionFull(
        quota?.maxActive ?? _defaultMaxActive,
      ),
      'STICKER_DAILY_LIMIT' => l10n.personalStickerDailyLimit(
        quota?.dailyLimit ?? _defaultDailyLimit,
      ),
      'STICKER_FILE_TOO_LARGE' => l10n.personalStickerFileTooLarge,
      'STICKER_UNSUPPORTED_FORMAT' => l10n.personalStickerUnsupportedFormat,
      'STICKER_INVALID_IMAGE' => l10n.personalStickerInvalidImage,
      'STICKER_IMAGE_TOO_LARGE' => l10n.personalStickerImageTooLarge,
      'STICKER_BAD_ASPECT_RATIO' => l10n.personalStickerBadAspectRatio,
      'STICKER_PROCESSING_BUSY' => l10n.personalStickerBusy,
      'NOT_PERSONAL_STICKER' => l10n.personalStickerNotPersonal,
      'STICKER_DELETED' => l10n.personalStickerRemovedOnSend,
      'PERSONAL_STICKER_NOT_OWNED' => l10n.personalStickerNotOwned,
      _ => null,
    };
    if (message != null) return message;
  }
  return friendlyErrorMessage(error, fallback: fallback);
}

/// Câu báo "đã đủ" / "hết lượt" dựng từ hạn mức đã biết, để báo TRƯỚC khi người
/// dùng mất công chọn ảnh (FR-022). null = còn chỗ.
String? personalStickerQuotaBlockMessage(PersonalStickerQuota? quota) {
  if (quota == null) return null;
  final l10n = currentL10n();
  if (quota.isFull) return l10n.personalStickerCollectionFull(quota.maxActive);
  if (quota.isDailyLimitReached) {
    return l10n.personalStickerDailyLimit(quota.dailyLimit);
  }
  return null;
}

/// Chỉ dùng khi chưa tải được hạn mức — khớp mặc định của máy chủ.
const int _defaultMaxActive = 100;
const int _defaultDailyLimit = 30;
