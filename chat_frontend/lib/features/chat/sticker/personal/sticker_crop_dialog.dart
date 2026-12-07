import 'package:flutter/material.dart';

import '../../../../core/layout/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../l10n/app_localizations.dart';
import 'personal_sticker_errors.dart';
import 'sticker_crop_rect.dart';
import 'sticker_crop_view.dart';
import 'sticker_image_preparation.dart';

/// Gửi sticker đã chuẩn bị lên máy chủ. Trả `true` để đóng bước cắt (xong, hoặc
/// lỗi mà thử lại cũng vô ích), `false` để giữ bước cắt mở cho người dùng thử lại.
typedef StickerSubmitHandler = Future<bool> Function(PreparedSticker prepared);

/// Feature 039 — Bước cắt ảnh trước khi tạo sticker (FR-005/006).
///
/// Điện thoại: màn toàn màn hình; máy tính / web: hộp thoại. Bước cắt ở mở trong
/// lúc chuẩn bị + tải lên để người dùng thấy đang xử lý (FR-011), và để còn thử
/// lại khi mạng hỏng mà không phải chọn ảnh lại từ đầu.
Future<void> showStickerCropDialog(
  BuildContext context, {
  required StickerSource source,
  required StickerSubmitHandler onSubmit,
}) {
  final content = _StickerCropDialogContent(source: source, onSubmit: onSubmit);
  if (usesMobileUi(context)) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => content),
    );
  }
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => content,
  );
}

class _StickerCropDialogContent extends StatefulWidget {
  const _StickerCropDialogContent({
    required this.source,
    required this.onSubmit,
  });

  final StickerSource source;
  final StickerSubmitHandler onSubmit;

  @override
  State<_StickerCropDialogContent> createState() =>
      _StickerCropDialogContentState();
}

class _StickerCropDialogContentState extends State<_StickerCropDialogContent> {
  static const double _desktopWidth = 560;
  static const double _desktopHeight = 600;

  late StickerCropRect _crop = StickerCropRect.initialFor(widget.source.size);
  bool _submitting = false;

  Future<void> _submit() async {
    setState(() => _submitting = true);
    var shouldClose = false;
    try {
      final prepared = await prepareStickerUpload(widget.source, _crop);
      shouldClose = await widget.onSubmit(prepared);
    } catch (error) {
      if (mounted) AppToast.show(context, personalStickerErrorMessage(error));
    }
    if (!mounted) return;
    if (shouldClose) {
      Navigator.of(context).pop();
    } else {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cropArea = Padding(
      padding: const EdgeInsets.all(12),
      child: StickerCropView(
        image: widget.source.preview,
        crop: _crop,
        onChanged: _submitting
            ? (_) {}
            : (next) => setState(() => _crop = next),
      ),
    );
    final hint = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        _submitting
            ? l10n.personalStickerProcessing
            : l10n.personalStickerCropHint,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
      ),
    );

    if (usesMobileUi(context)) {
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.personalStickerCreate),
          actions: [_buildCreateButton(l10n)],
        ),
        body: SafeArea(
          child: Column(
            children: [
              hint,
              if (widget.source.isAnimated) const _AnimatedSourceNotice(),
              Expanded(child: cropArea),
            ],
          ),
        ),
      );
    }
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: _desktopWidth,
        height: _desktopHeight,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.personalStickerCreate,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            hint,
            if (widget.source.isAnimated) const _AnimatedSourceNotice(),
            Expanded(child: cropArea),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: 8),
                  _buildCreateButton(l10n),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateButton(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: FilledButton(
        onPressed: _submitting ? null : _submit,
        child: _submitting
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(l10n.personalStickerCreateAction),
      ),
    );
  }
}

/// Báo trước rằng ảnh động sẽ thành sticker đứng yên — để người dùng không tưởng
/// là lỗi khi sticker tạo xong không chuyển động.
class _AnimatedSourceNotice extends StatelessWidget {
  const _AnimatedSourceNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.brandBlueSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 18, color: AppColors.brandBlue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.personalStickerAnimatedNotice,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
