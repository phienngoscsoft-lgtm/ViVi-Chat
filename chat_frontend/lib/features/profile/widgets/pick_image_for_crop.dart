import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/errors/user_facing_error.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../l10n/app_localizations.dart';

/// Trần dung lượng ảnh gốc — khớp `app.avatar.max-bytes` ở backend (áp cho cả
/// avatar lẫn ảnh bìa). Chặn sớm ở client để khỏi giải mã ảnh quá lớn.
const int _maxImageBytes = 5 * 1024 * 1024;

const List<String> _allowedExtensions = ['jpg', 'jpeg', 'png', 'webp'];

/// Cho người dùng chọn một ảnh JPG/PNG/WebP rồi giải mã để đưa vào màn cắt
/// ([ImageCropView]). Trả `null` khi người dùng huỷ hoặc ảnh không dùng được —
/// trường hợp sau đã báo toast trên [context].
Future<ui.Image?> pickImageForCrop(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  FilePickerResult? result;
  try {
    result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: _allowedExtensions,
      withData: true,
      allowMultiple: false,
    );
  } catch (e) {
    if (context.mounted) {
      AppToast.show(context, l10n.errorPickImage(friendlyErrorMessage(e)));
    }
    return null;
  }
  if (result == null || result.files.isEmpty) return null;

  final bytes = result.files.first.bytes;
  if (bytes == null) {
    if (context.mounted) AppToast.show(context, l10n.errorReadImage);
    return null;
  }
  if (bytes.length > _maxImageBytes) {
    if (context.mounted) AppToast.show(context, l10n.errorImageTooLarge);
    return null;
  }
  return decodeImageFromList(bytes);
}
