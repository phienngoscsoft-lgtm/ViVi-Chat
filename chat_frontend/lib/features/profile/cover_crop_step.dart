import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/user_facing_error.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/avatar_repository.dart';
import '../../data/models/profile_cover.dart';
import '../../l10n/app_localizations.dart';
import 'profile_state.dart';
import 'widgets/image_crop_view.dart';

/// Ảnh bìa gửi lên đúng cỡ lớn nhất backend lưu (1500×500) — server không phải
/// phóng to, cũng không nhận thừa điểm ảnh.
const Size _coverOutputSize = Size(1500, 1500 / ProfileCover.aspectRatio);

/// Khung cắt rộng nhất vừa hộp thoại "Thông tin tài khoản" (480px).
const double _coverCropViewportWidth = 448;

/// Bước cắt ảnh bìa (khung 3:1) rồi tải lên, trong hộp thoại "Thông tin tài khoản".
///
/// Widget này sở hữu [image] và giải phóng nó khi rời màn.
class CoverCropStep extends ConsumerStatefulWidget {
  const CoverCropStep({
    super.key,
    required this.image,
    required this.onDone,
    required this.onClose,
  });

  final ui.Image image;

  /// Gọi sau khi tải lên xong hoặc khi người dùng huỷ — quay về màn thông tin.
  final VoidCallback onDone;
  final VoidCallback onClose;

  @override
  ConsumerState<CoverCropStep> createState() => _CoverCropStepState();
}

class _CoverCropStepState extends ConsumerState<CoverCropStep> {
  bool _busy = false;

  @override
  void dispose() {
    widget.image.dispose();
    super.dispose();
  }

  Future<void> _upload(CropSelection selection) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      final bytes = await renderCroppedImage(
        widget.image,
        selection,
        _coverOutputSize,
      );
      await ref
          .read(avatarRepositoryProvider)
          .uploadMyCover(bytes: bytes, filename: 'cover.png');
      ref.invalidate(meProvider);
      if (!mounted) return;
      AppToast.show(context, l10n.coverUpdated);
      widget.onDone();
    } catch (e) {
      if (mounted) {
        AppToast.show(context, l10n.errorUploadFailed(friendlyErrorMessage(e)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ImageCropView(
      title: AppLocalizations.of(context)!.coverUpdateTitle,
      image: widget.image,
      busy: _busy,
      onBack: widget.onDone,
      onClose: widget.onClose,
      onConfirm: _upload,
      aspectRatio: ProfileCover.aspectRatio,
      maxViewportWidth: _coverCropViewportWidth,
      mask: CropMask.rectangle,
    );
  }
}
