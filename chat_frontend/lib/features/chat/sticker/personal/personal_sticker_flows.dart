import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/api_client.dart';
import '../../../../data/models/attachment.dart';
import '../../../../data/models/personal_sticker_collection.dart';
import '../../../../data/models/sticker.dart';
import '../../../../data/personal_sticker_repository.dart';
import '../../../../l10n/app_localizations.dart';
import '../../widgets/copy_image_action.dart';
import 'personal_sticker_collection_notifier.dart';
import 'personal_sticker_errors.dart';
import 'sticker_crop_dialog.dart';
import 'sticker_image_preparation.dart';

/// Feature 039 — Các luồng "Sticker của tôi" gọi từ bảng chọn và menu tin.
///
/// Mỗi luồng chỉ cần `BuildContext`: bảng chọn là `ConsumerStatefulWidget` còn
/// menu tin là hàm thường — đọc Riverpod qua `ProviderScope.containerOf` để cả hai
/// dùng chung một đường đi, kể cả câu báo kết quả.

/// Tạo sticker từ ảnh trong máy: kiểm hạn mức → chọn ảnh → cắt → tải lên.
Future<void> createPersonalStickerFromDevice(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (!await _ensureRoomForNewSticker(context, container)) return;
  // Trên điện thoại bộ chọn native tự thu nhỏ và đổi HEIC sang JPEG; trên máy
  // tính tham số bị bỏ qua và bước giải mã tự lo.
  final picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: stickerPreviewMaxEdge.toDouble(),
    maxHeight: stickerPreviewMaxEdge.toDouble(),
  );
  if (picked == null || !context.mounted) return;
  final bytes = await picked.readAsBytes();
  if (!context.mounted) return;
  await _cropAndUpload(context, container, bytes, fileName: picked.name);
}

/// "Lưu thành sticker" từ một tin ảnh: dùng đúng ảnh đang hiển thị, qua bước cắt.
Future<void> createPersonalStickerFromImage(
  BuildContext context,
  Attachment attachment,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (!await _ensureRoomForNewSticker(context, container)) return;
  final Uint8List bytes;
  try {
    bytes = await attachmentImageBytes(container, attachment);
  } catch (error) {
    if (context.mounted) _toastError(context, error, container);
    return;
  }
  if (!context.mounted) return;
  await _cropAndUpload(context, container, bytes);
}

/// "Lưu thành sticker" từ một tin sticker cá nhân — không cần cắt, dùng chung ảnh.
Future<void> savePersonalStickerFromMessage(
  BuildContext context,
  String messageId,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (!await _ensureRoomForNewSticker(context, container)) return;
  try {
    final result = await container
        .read(personalStickerRepositoryProvider)
        .saveFromMessage(messageId);
    _applySaved(container, result);
    if (context.mounted) _toastSaved(context, result);
  } catch (error) {
    if (context.mounted) _toastError(context, error, container);
  }
}

/// Xoá khỏi "Của tôi" sau khi người dùng xác nhận (FR-033). Tin đã gửi vẫn hiện.
Future<void> deletePersonalSticker(
  BuildContext context,
  Sticker sticker,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.personalStickerDeleteConfirmTitle),
      content: Text(l10n.personalStickerDeleteConfirmBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: Text(l10n.personalStickerDelete),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    await container.read(personalStickerRepositoryProvider).delete(sticker.id);
    container
        .read(personalStickerCollectionProvider.notifier)
        .removeLocally(sticker.id);
    if (context.mounted) AppToast.show(context, l10n.personalStickerDeleted);
  } catch (error) {
    if (!context.mounted) return;
    AppToast.show(
      context,
      personalStickerErrorMessage(
        error,
        fallback: l10n.personalStickerDeleteFailed,
      ),
    );
  }
}

/// Báo "đã đủ" / "hết lượt" TRƯỚC khi người dùng mất công chọn ảnh (FR-022).
/// Chưa tải được hạn mức thì cho đi tiếp — máy chủ vẫn chặn đúng.
Future<bool> _ensureRoomForNewSticker(
  BuildContext context,
  ProviderContainer container,
) async {
  PersonalStickerQuota? quota;
  try {
    quota = (await container.read(
      personalStickerCollectionProvider.future,
    ))?.quota;
  } catch (_) {
    quota = null;
  }
  final blocked = personalStickerQuotaBlockMessage(quota);
  if (blocked == null) return true;
  if (context.mounted) AppToast.show(context, blocked);
  return false;
}

Future<void> _cropAndUpload(
  BuildContext context,
  ProviderContainer container,
  Uint8List bytes, {
  String? fileName,
}) async {
  final StickerSource source;
  try {
    source = await decodeStickerSource(bytes, fileName: fileName);
  } catch (error) {
    if (context.mounted) _toastError(context, error, container);
    return;
  }
  try {
    if (!context.mounted) return;
    await showStickerCropDialog(
      context,
      source: source,
      onSubmit: (prepared) => _upload(context, container, prepared),
    );
  } finally {
    source.dispose();
  }
}

/// Trả `true` để đóng bước cắt: thành công, hoặc máy chủ từ chối hẳn (4xx — thử
/// lại vô ích). Lỗi mạng / máy chủ bận giữ bước cắt mở để bấm "Tạo" lần nữa.
Future<bool> _upload(
  BuildContext context,
  ProviderContainer container,
  PreparedSticker prepared,
) async {
  try {
    final result = await container
        .read(personalStickerRepositoryProvider)
        .create(prepared.bytes, fileName: prepared.fileName);
    _applySaved(container, result);
    if (context.mounted) _toastSaved(context, result);
    return true;
  } catch (error) {
    if (context.mounted) _toastError(context, error, container);
    return error is ApiException && error.status >= 400 && error.status < 500;
  }
}

void _applySaved(
  ProviderContainer container,
  PersonalStickerSaveResult result,
) {
  container
      .read(personalStickerCollectionProvider.notifier)
      .applySaveResult(result);
}

void _toastSaved(BuildContext context, PersonalStickerSaveResult result) {
  final l10n = AppLocalizations.of(context)!;
  AppToast.show(
    context,
    result.alreadyInCollection
        ? l10n.personalStickerAlreadyExists
        : l10n.personalStickerCreated,
  );
}

void _toastError(
  BuildContext context,
  Object error,
  ProviderContainer container,
) {
  final quota = container
      .read(personalStickerCollectionProvider)
      .valueOrNull
      ?.quota;
  AppToast.show(
    context,
    personalStickerErrorMessage(
      error,
      quota: quota,
      fallback: AppLocalizations.of(context)!.personalStickerCreateFailed,
    ),
  );
}
