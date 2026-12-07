import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/widgets/app_toast.dart';
import '../../../data/attachment_repository.dart';
import '../../../data/models/attachment.dart';
import '../../../services/image_clipboard.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Đặt ảnh của một đính kèm lên clipboard hệ thống để dán sang app khác.
///
/// Dùng chung cho menu tin nhắn và trình xem ảnh — cùng một hành động thì phải
/// cùng một đường đi, kể cả toast báo kết quả.
Future<void> copyAttachmentImage(
  BuildContext context,
  Attachment attachment,
) async {
  if (!attachment.isImage) return;

  // Lấy container trước mọi `await` — sau đó `context` có thể đã rời cây widget.
  final container = ProviderScope.containerOf(context, listen: false);

  try {
    final bytes = await attachmentImageBytes(container, attachment);
    final copied = await copyImageToClipboard(bytes, mime: attachment.mime);
    if (!context.mounted) return;
    AppToast.show(
      context,
      copied
          ? AppLocalizations.of(context)!.imageCopied
          : AppLocalizations.of(context)!.imageCopyFailed,
    );
  } catch (e) {
    if (context.mounted) {
      showErrorToast(
        context,
        e,
        action: AppLocalizations.of(context)!.imageCopyFailedShort,
      );
    }
  }
}

/// Bytes ảnh gốc của một đính kèm — dùng chung cho "Copy hình ảnh" và "Lưu
/// thành sticker" (feature 039): cả hai lấy đúng ảnh người dùng đang thấy.
///
/// Ưu tiên bản khung chat đã cache xuống đĩa (`cacheKey = attachment.id`, xem
/// [MessageBubbleImage]): ảnh đang hiển thị thì gần như luôn có sẵn ở đó, copy
/// xong ngay mà không cần đợi mạng — điều này quan trọng trên web, nơi trình
/// duyệt chỉ cho ghi clipboard trong ít giây sau thao tác của người dùng.
Future<Uint8List> attachmentImageBytes(
  ProviderContainer container,
  Attachment attachment,
) async {
  final cached = await _cachedImageBytes(attachment.id);
  if (cached != null) return cached;

  final url = await freshAttachmentUrl(container, attachment);
  final response = await http.get(Uri.parse(url));
  if (response.statusCode != 200) {
    throw Exception('Mã lỗi HTTP: ${response.statusCode}');
  }
  return response.bodyBytes;
}

/// Đọc ảnh từ cache đĩa; `null` khi chưa cache, hoặc khi nền tảng không có
/// cache đĩa nào (web) — phía gọi tải lại qua mạng.
Future<Uint8List?> _cachedImageBytes(String? cacheKey) async {
  if (cacheKey == null) return null;
  try {
    final cached = await DefaultCacheManager().getFileFromCache(cacheKey);
    return await cached?.file.readAsBytes();
  } catch (_) {
    return null;
  }
}

/// Xin link tải mới cho attachment.
///
/// Link trong tin là presigned ngắn hạn (Feature 016) nên có thể đã chết. Xin
/// hỏng thì vẫn trả link cũ: tin cũ không có id, và một lỗi refresh không đáng
/// để chặn hẳn thao tác của người dùng.
Future<String> freshAttachmentUrl(
  ProviderContainer container,
  Attachment attachment,
) async {
  final attachmentId = attachment.id;
  if (attachmentId == null) return attachment.url;
  try {
    final fresh = await container
        .read(attachmentRepositoryProvider)
        .refreshUrl(attachmentId);
    return fresh.url;
  } catch (_) {
    return attachment.url;
  }
}
