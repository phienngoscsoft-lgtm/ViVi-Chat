import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/app_localizations.dart';

import '../../core/widgets/app_toast.dart';
import '../../core/theme/app_colors.dart';
import '../../data/api_client.dart' show ApiException;
import '../../data/avatar_repository.dart';
import '../../data/models/avatar.dart';
import '../../core/errors/user_facing_error.dart';
import 'widgets/flow_header.dart';
import 'widgets/image_crop_view.dart';
import 'widgets/pick_image_for_crop.dart';

// Nhiều nơi vẫn lấy thanh tiêu đề hồ sơ từ file này.
export 'widgets/flow_header.dart' show AvatarFlowHeader;

/// Avatar xuất ra vuông 512×512 — bằng cỡ lớn nhất backend tạo.
const Size _avatarOutputSize = Size(512, 512);

/// Khung cắt avatar tối đa 320px — vừa hộp thoại 480px.
const double _avatarCropViewportWidth = 320;

/// Feature 015 — Flow 2 bước (picker + crop) dùng chung cho avatar user và
/// avatar nhóm. Caller cung cấp callback [onUpload]/[onDelete] để gắn vào
/// repository tương ứng (user → uploadUserAvatar, room → uploadRoomAvatar).
///
/// - View **picker**: nút "Tải lên từ máy tính" + section "Ảnh đại diện hiện
///   tại" (empty state hoặc avatar hiện hành + nút "Xoá ảnh").
/// - View **crop**: preview tròn + slider zoom + 2 nút "Hủy"/"Cập nhật".
///   Confirm → crop client-side ra PNG 512×512 → gọi [onUpload].
///
/// Sau upload thành công → flow tự gọi [onClose]. Sau delete → ở lại view
/// picker (empty state), user tự đóng modal.
class AvatarEditFlow extends ConsumerStatefulWidget {
  const AvatarEditFlow({
    super.key,
    required this.currentAvatar,
    this.currentAvatarBytes,
    required this.onUpload,
    required this.onDelete,
    required this.onClose,
    this.onBack,
    this.headerTitle,
    this.emptyStateText,
    this.deleteConfirmTitle,
    this.deleteConfirmMessage,
  });

  final Avatar? currentAvatar;
  final Uint8List? currentAvatarBytes;

  /// Async upload — flow truyền bytes PNG vuông 512×512.
  final Future<void> Function(Uint8List bytes) onUpload;

  /// Async delete — flow gọi sau khi user confirm dialog.
  final Future<void> Function() onDelete;

  /// Đóng modal cha (X button + sau upload thành công).
  final VoidCallback onClose;

  /// Back button trên header picker view. Null = hide back arrow (modal chỉ
  /// có 1 entry point, không cần back). Trên crop view luôn show back → picker.
  final VoidCallback? onBack;

  final String? headerTitle;
  final String? emptyStateText;
  final String? deleteConfirmTitle;
  final String? deleteConfirmMessage;

  @override
  ConsumerState<AvatarEditFlow> createState() => _AvatarEditFlowState();
}

enum _SubView { picker, crop }

class _AvatarEditFlowState extends ConsumerState<AvatarEditFlow> {
  _SubView _view = _SubView.picker;
  ui.Image? _decodedImage;
  bool _busy = false;

  Future<void> _pickAndGoCrop() async {
    final decoded = await pickImageForCrop(context);
    if (decoded == null || !mounted) return;
    setState(() {
      _decodedImage?.dispose();
      _decodedImage = decoded;
      _view = _SubView.crop;
    });
  }

  Future<void> _confirmCrop(CropSelection selection) async {
    final l10n = AppLocalizations.of(context)!;
    final image = _decodedImage;
    if (image == null) return;
    setState(() => _busy = true);
    try {
      final cropped = await renderCroppedImage(
        image,
        selection,
        _avatarOutputSize,
      );
      await widget.onUpload(cropped);
      if (mounted) {
        _toast(l10n.toastAvatarUpdated);
        widget.onClose();
      }
    } catch (e) {
      _toast(l10n.errorUploadFailed(_messageOf(e)), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.deleteConfirmTitle ?? l10n.deleteAvatarConfirmTitle),
        content: Text(
          widget.deleteConfirmMessage ?? l10n.deleteAvatarConfirmMessage,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.unreadRed),
            child: Text(l10n.deleteAvatarBtn),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await widget.onDelete();
      if (mounted) _toast(l10n.toastAvatarDeleted);
    } catch (e) {
      _toast(l10n.errorDeleteFailed(_messageOf(e)), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectPreset(String url) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      final bytes = await ref
          .read(avatarRepositoryProvider)
          .fetchPresetBytes(url);
      await widget.onUpload(bytes);
      if (mounted) {
        _toast(l10n.toastAvatarUpdated);
        widget.onClose();
      }
    } on AvatarPresetException catch (e) {
      _toast(l10n.errorLoadPresetFailed(e.statusCode), isError: true);
    } catch (e) {
      _toast(
        l10n.errorLoadPresetGeneric(friendlyErrorMessage(e)),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _messageOf(Object e) => friendlyErrorMessage(e);

  void _toast(String message, {bool isError = false}) {
    if (!mounted) return;
    AppToast.show(context, message);
  }

  @override
  void dispose() {
    _decodedImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final titleVal = widget.headerTitle ?? l10n.updateAvatarTitle;
    final emptyTextVal = widget.emptyStateText ?? l10n.avatarEmptyStateText;

    Widget child;
    switch (_view) {
      case _SubView.picker:
        child = _PickerView(
          title: titleVal,
          emptyStateText: emptyTextVal,
          currentAvatar: widget.currentAvatar,
          currentAvatarBytes: widget.currentAvatarBytes,
          busy: _busy,
          onBack: widget.onBack,
          onClose: widget.onClose,
          onUpload: _pickAndGoCrop,
          onDelete: _confirmDelete,
          onSelectPreset: _selectPreset,
        );
        break;
      case _SubView.crop:
        child = ImageCropView(
          title: titleVal,
          image: _decodedImage!,
          busy: _busy,
          onBack: () => setState(() => _view = _SubView.picker),
          onClose: widget.onClose,
          onConfirm: _confirmCrop,
          aspectRatio: 1,
          maxViewportWidth: _avatarCropViewportWidth,
          mask: CropMask.circle,
        );
        break;
    }
    return Stack(
      children: [
        child,
        if (_busy)
          Positioned.fill(
            child: Container(
              color: Colors.black26,
              child: const Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Picker view
// ════════════════════════════════════════════════════════════════════════════

/// Ô thay thế khi một ảnh mẫu tải hỏng (thường là dicebear trả 429).
///
/// Vẫn bấm được, và bấm sẽ tải lại ảnh một lần nữa qua [_selectPreset] — lần đó
/// chỉ xin MỘT ảnh nên thường qua được giới hạn tần suất đã chặn cả lưới. Nếu
/// vẫn hỏng thì người dùng nhận toast nêu rõ mã lỗi.
class _PresetPlaceholder extends StatelessWidget {
  const _PresetPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.paneAltBg,
      child: const Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          size: 20,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _PresetItem {
  final String seed;
  final String bgColor;
  const _PresetItem(this.seed, this.bgColor);

  String get url =>
      'https://api.dicebear.com/7.x/icons/png?seed=$seed&backgroundColor=$bgColor';
}

const List<_PresetItem> _presets = [
  _PresetItem('home', 'c1ebd0'),
  _PresetItem('heart', 'fbcad6'),
  _PresetItem('users', 'ebd3f8'),
  _PresetItem('terminal', 'faedd2'),
  _PresetItem('coffee', 'd1e9ff'),
  _PresetItem('briefcase', 'fef3c7'),
  _PresetItem('compass', 'd1fae5'),
  _PresetItem('smile', 'e0e7ff'),
  _PresetItem('activity', 'ffedd5'),
  _PresetItem('book', 'fee2e2'),
  _PresetItem('award', 'd1fae5'),
  _PresetItem('camera', 'fef3c7'),
];

class _PickerView extends StatelessWidget {
  const _PickerView({
    required this.title,
    required this.emptyStateText,
    required this.currentAvatar,
    this.currentAvatarBytes,
    required this.busy,
    required this.onBack,
    required this.onClose,
    required this.onUpload,
    required this.onDelete,
    required this.onSelectPreset,
  });

  final String title;
  final String emptyStateText;
  final Avatar? currentAvatar;
  final Uint8List? currentAvatarBytes;
  final bool busy;
  final VoidCallback? onBack;
  final VoidCallback onClose;
  final VoidCallback onUpload;
  final VoidCallback onDelete;
  final ValueChanged<String> onSelectPreset;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Header cố định trên đỉnh; phần còn lại cuộn được để dialog không bị
    // tràn ("BOTTOM OVERFLOWED") trên màn hình thấp — Dialog đã giới hạn
    // chiều cao theo màn hình.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AvatarFlowHeader(title: title, onClose: onClose, onBack: onBack),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: busy ? null : onUpload,
                      icon: const Icon(Icons.image_outlined),
                      label: Text(l10n.uploadFromComputer),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brandBlueSoft,
                        foregroundColor: AppColors.brandBlue,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    l10n.avatarPresetLibrary,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                        ),
                    itemCount: _presets.length,
                    itemBuilder: (context, index) {
                      final preset = _presets[index];
                      return InkWell(
                        mouseCursor: WidgetStateMouseCursor.clickable,
                        onTap: busy ? null : () => onSelectPreset(preset.url),
                        borderRadius: BorderRadius.circular(40),
                        child: Container(
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                          ),
                          clipBehavior: Clip.antiAlias,
                          // Ảnh mẫu nằm ở dịch vụ ngoài (dicebear) và cả lưới
                          // xin 12 ảnh cùng lúc, nên rất dễ ăn 429 "hỏi nhiều
                          // quá". Cache đĩa để lần mở sau không gọi mạng lại,
                          // và errorBuilder để một ảnh hỏng chỉ mất một ô chứ
                          // không đổ stack trace đỏ ra log.
                          child: Image(
                            image: CachedNetworkImageProvider(preset.url),
                            fit: BoxFit.cover,
                            frameBuilder:
                                (
                                  context,
                                  child,
                                  frame,
                                  wasSynchronouslyLoaded,
                                ) {
                                  if (wasSynchronouslyLoaded || frame != null) {
                                    return child;
                                  }
                                  return const Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  );
                                },
                            errorBuilder: (context, error, stackTrace) =>
                                const _PresetPlaceholder(),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    l10n.currentAvatarTitle,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _gallery(context),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _gallery(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final avatar = currentAvatar;
    final bytes = currentAvatarBytes;
    if (avatar == null && bytes == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                color: AppColors.hover,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.person,
                size: 56,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              emptyStateText,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          ClipOval(
            child: bytes != null
                ? Image.memory(bytes, width: 96, height: 96, fit: BoxFit.cover)
                // CachedNetworkImageProvider để dùng chung cache đĩa với mọi
                // nơi khác (cùng URL 128px) — mở màn hồ sơ không tải lại ảnh.
                : Image(
                    image: CachedNetworkImageProvider(avatar!.urlForSize(96)),
                    width: 96,
                    height: 96,
                    fit: BoxFit.cover,
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.currentAvatarTitle,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : onDelete,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text(l10n.deleteAvatarBtn),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.unreadRed,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
