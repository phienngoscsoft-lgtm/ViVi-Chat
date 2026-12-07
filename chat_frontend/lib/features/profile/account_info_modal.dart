import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/app_localizations.dart';

import '../../core/widgets/app_toast.dart';
import '../../core/theme/app_colors.dart';
import '../../data/avatar_repository.dart';
import '../../data/models/profile_cover.dart';
import '../../data/models/user.dart';
import '../chat/widgets/avatar_with_presence.dart';
import 'avatar_edit_flow.dart';
import 'cover_crop_step.dart';
import 'profile_state.dart';
import '../../core/errors/user_facing_error.dart';
import 'widgets/pick_image_for_crop.dart';
import 'widgets/profile_cover_band.dart';
import 'widgets/viewable_profile_image.dart';

/// Feature 015 — Modal "Thông tin tài khoản" 3-step (lấy cảm hứng Zalo PC):
///
/// 1. **info** — Cover + avatar (có icon camera) + thông tin cá nhân.
/// 2. **editAvatar** — [AvatarEditFlow] (picker + crop).
/// 3. **editProfile** — Form chỉnh sửa thông tin cá nhân.
/// 4. **editCover** — [CoverCropStep] cắt ảnh bìa 3:1 vừa chọn rồi tải lên.
///
/// Mở bằng [show]. Đóng bằng nút X hoặc bấm ra ngoài.
class AccountInfoModal extends ConsumerStatefulWidget {
  const AccountInfoModal._();

  static Future<void> show(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => const AccountInfoModal._(),
    );
  }

  @override
  ConsumerState<AccountInfoModal> createState() => _AccountInfoModalState();
}

enum _View { info, editAvatar, editProfile, editCover }

class _AccountInfoModalState extends ConsumerState<AccountInfoModal> {
  _View _view = _View.info;

  /// Ảnh vừa chọn làm ảnh bìa, chờ cắt — [CoverCropStep] sở hữu và giải phóng nó.
  ui.Image? _pendingCover;

  void _goEditAvatar() => setState(() => _view = _View.editAvatar);
  void _goInfo() => setState(() {
    _view = _View.info;
    _pendingCover = null;
  });
  void _goEditProfile() => setState(() => _view = _View.editProfile);

  Future<void> _changeCover() async {
    final image = await pickImageForCrop(context);
    if (image == null) return;
    if (!mounted) {
      image.dispose();
      return;
    }
    setState(() {
      _pendingCover = image;
      _view = _View.editCover;
    });
  }

  Future<void> _removeCover() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.coverRemoveConfirmTitle),
        content: Text(l10n.coverRemoveConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.unreadRed),
            child: Text(l10n.coverRemove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(avatarRepositoryProvider).deleteMyCover();
      ref.invalidate(meProvider);
      if (mounted) AppToast.show(context, l10n.coverRemoved);
    } catch (e) {
      if (mounted) {
        AppToast.show(context, l10n.errorDeleteFailed(friendlyErrorMessage(e)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Material(
          color: AppColors.paneBg,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: _buildView(),
        ),
      ),
    );
  }

  Widget _buildView() {
    final l10n = AppLocalizations.of(context)!;
    switch (_view) {
      case _View.info:
        return _AccountInfoView(
          onClose: () => Navigator.of(context).pop(),
          onTapAvatarCamera: _goEditAvatar,
          onTapEditProfile: _goEditProfile,
          onChangeCover: _changeCover,
          onRemoveCover: _removeCover,
        );
      case _View.editCover:
        return CoverCropStep(
          image: _pendingCover!,
          onDone: _goInfo,
          onClose: () => Navigator.of(context).pop(),
        );
      case _View.editAvatar:
        // Truy cập meProvider để lấy avatar hiện tại + invalidate sau upload.
        final meAsync = ref.watch(meProvider);
        return meAsync.when(
          loading: () => const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l10n.errorLoadingProfile(friendlyErrorMessage(e))),
          ),
          data: (user) => AvatarEditFlow(
            currentAvatar: user.avatar,
            onUpload: (bytes) async {
              await ref
                  .read(avatarRepositoryProvider)
                  .uploadUserAvatar(bytes: bytes, filename: 'avatar.png');
              ref.invalidate(meProvider);
            },
            onDelete: () async {
              await ref.read(avatarRepositoryProvider).deleteUserAvatar();
              ref.invalidate(meProvider);
            },
            onBack: _goInfo,
            onClose: () => Navigator.of(context).pop(),
          ),
        );
      case _View.editProfile:
        final meAsync = ref.watch(meProvider);
        return meAsync.when(
          loading: () => const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l10n.errorLoadingProfile(friendlyErrorMessage(e))),
          ),
          data: (user) => _ProfileEditView(
            user: user,
            onBack: _goInfo,
            onClose: () => Navigator.of(context).pop(),
          ),
        );
    }
  }
}

// ════════════════════════════════════════════════════════════════════════════
// View 1 — Thông tin tài khoản (cover + avatar + thông tin cá nhân)
// ════════════════════════════════════════════════════════════════════════════

class _AccountInfoView extends ConsumerWidget {
  const _AccountInfoView({
    required this.onClose,
    required this.onTapAvatarCamera,
    required this.onTapEditProfile,
    required this.onChangeCover,
    required this.onRemoveCover,
  });

  final VoidCallback onClose;
  final VoidCallback onTapAvatarCamera;
  final VoidCallback onTapEditProfile;
  final VoidCallback onChangeCover;
  final VoidCallback onRemoveCover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meAsync = ref.watch(meProvider);
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AvatarFlowHeader(title: l10n.accountInfo, onClose: onClose),
        meAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 80),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l10n.errorLoadingProfile(friendlyErrorMessage(e)),
              textAlign: TextAlign.center,
            ),
          ),
          data: (user) => _infoBody(context, user),
        ),
      ],
    );
  }

  Widget _infoBody(BuildContext context, AppUser user) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CoverWithAvatar(
          user: user,
          onTapCamera: onTapAvatarCamera,
          onChangeCover: onChangeCover,
          onRemoveCover: onRemoveCover,
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Text(
                user.displayName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: l10n.editNicknameTooltip,
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: onTapEditProfile,
                splashRadius: 18,
              ),
            ],
          ),
        ),
        const Divider(height: 24, thickness: 8, color: AppColors.paneAltBg),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.hrInfo,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              _InfoRow(
                label: l10n.staffId,
                value:
                    'NV-${user.id.hashCode.abs().toString().padLeft(5, '0').substring(0, 5)}',
              ),
              _InfoRow(
                label: l10n.department,
                value:
                    user.department ??
                    (user.username.toLowerCase().contains('admin')
                        ? l10n.deptBoardOfDirectors
                        : l10n.deptSoftwareDev),
              ),
              _InfoRow(
                label: l10n.jobTitle,
                value:
                    user.jobTitle ??
                    (user.username.toLowerCase().contains('admin')
                        ? l10n.titleCto
                        : l10n.titleSoftwareEngineer),
              ),
              _InfoRow(
                label: l10n.workEmail,
                value: user.workEmail ?? '${user.username}@company.com',
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1, color: AppColors.divider),
        InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTapEditProfile,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.edit_outlined, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    l10n.update,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CoverWithAvatar extends StatelessWidget {
  const _CoverWithAvatar({
    required this.user,
    required this.onTapCamera,
    required this.onChangeCover,
    required this.onRemoveCover,
  });

  final AppUser user;
  final VoidCallback onTapCamera;
  final VoidCallback onChangeCover;
  final VoidCallback onRemoveCover;

  static const double _avatarSize = 92;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Ảnh bìa lưu đúng 3:1 — giữ đúng tỉ lệ để không bị cắt thêm lần nữa.
        final coverHeight = constraints.maxWidth / ProfileCover.aspectRatio;
        return _buildStack(coverHeight);
      },
    );
  }

  Widget _buildStack(double coverHeight) {
    return SizedBox(
      height: coverHeight + _avatarSize / 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: coverHeight,
            child: ViewableProfileImage(
              url: ViewableProfileImage.coverUrlOf(user.cover),
              title: user.displayName,
              child: ProfileCoverBand(cover: user.cover),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: _CoverMenuButton(
              hasCover: user.cover != null,
              onChangeCover: onChangeCover,
              onRemoveCover: onRemoveCover,
            ),
          ),
          Positioned(
            left: 20,
            top: coverHeight - _avatarSize / 2,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ViewableProfileImage(
                  url: ViewableProfileImage.avatarUrlOf(user.avatar),
                  title: user.displayName,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.paneBg,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.paneBg, width: 4),
                    ),
                    child: AvatarWithPresence(
                      displayName: user.displayName,
                      seed: user.id,
                      avatar: user.avatar,
                      size: _avatarSize,
                    ),
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: _CameraButton(onTap: onTapCamera),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _CoverAction { change, remove }

/// Nút góc ảnh bìa. Chưa có ảnh bìa → bấm là chọn ảnh luôn; đã có → menu
/// Đổi / Gỡ (kiểu Zalo).
class _CoverMenuButton extends StatelessWidget {
  const _CoverMenuButton({
    required this.hasCover,
    required this.onChangeCover,
    required this.onRemoveCover,
  });

  final bool hasCover;
  final VoidCallback onChangeCover;
  final VoidCallback onRemoveCover;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const icon = _CoverButtonFace();
    if (!hasCover) {
      return Tooltip(
        message: l10n.coverChange,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onChangeCover,
          child: icon,
        ),
      );
    }
    return PopupMenuButton<_CoverAction>(
      tooltip: l10n.coverChange,
      onSelected: (action) => switch (action) {
        _CoverAction.change => onChangeCover(),
        _CoverAction.remove => onRemoveCover(),
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _CoverAction.change,
          child: Text(l10n.coverChange),
        ),
        PopupMenuItem(
          value: _CoverAction.remove,
          child: Text(l10n.coverRemove),
        ),
      ],
      child: icon,
    );
  }
}

/// Mặt nút máy ảnh nền tối mờ — nổi được trên cả ảnh bìa sáng lẫn tối.
class _CoverButtonFace extends StatelessWidget {
  const _CoverButtonFace();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: const BoxDecoration(
        color: Colors.black45,
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.photo_camera_outlined,
        size: 18,
        color: Colors.white,
      ),
    );
  }
}

class _CameraButton extends StatelessWidget {
  const _CameraButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.paneAltBg,
      shape: const CircleBorder(),
      elevation: 1,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: AppColors.paneAltBg,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.paneBg, width: 2),
          ),
          child: const Icon(
            Icons.photo_camera_outlined,
            size: 16,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// View 3 — Form chỉnh sửa thông tin cá nhân
// ════════════════════════════════════════════════════════════════════════════

class _ProfileEditView extends ConsumerStatefulWidget {
  const _ProfileEditView({
    required this.user,
    required this.onBack,
    required this.onClose,
  });

  final AppUser user;
  final VoidCallback onBack;
  final VoidCallback onClose;

  @override
  ConsumerState<_ProfileEditView> createState() => _ProfileEditViewState();
}

class _ProfileEditViewState extends ConsumerState<_ProfileEditView> {
  late final TextEditingController _displayNameController;
  late final TextEditingController _departmentController;
  late final TextEditingController _jobTitleController;
  late final TextEditingController _workEmailController;

  final _formKey = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _displayNameController = TextEditingController(
      text: widget.user.displayName,
    );
    _departmentController = TextEditingController(
      text: widget.user.department ?? '',
    );
    _jobTitleController = TextEditingController(
      text: widget.user.jobTitle ?? '',
    );
    _workEmailController = TextEditingController(
      text: widget.user.workEmail ?? '',
    );
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _departmentController.dispose();
    _jobTitleController.dispose();
    _workEmailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _busy = true);
    try {
      final updateProfile = ref.read(updateProfileProvider);
      await updateProfile(
        displayName: _displayNameController.text.trim(),
        department: _departmentController.text.trim().isEmpty
            ? null
            : _departmentController.text.trim(),
        jobTitle: _jobTitleController.text.trim().isEmpty
            ? null
            : _jobTitleController.text.trim(),
        workEmail: _workEmailController.text.trim().isEmpty
            ? null
            : _workEmailController.text.trim(),
      );
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        AppToast.show(context, l10n.updateProfileSuccess);
        widget.onBack();
      }
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        AppToast.show(
          context,
          l10n.updateProfileFailed(friendlyErrorMessage(e)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AvatarFlowHeader(
            title: l10n.updateProfileTitle,
            onClose: widget.onClose,
            onBack: widget.onBack,
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _displayNameController,
                  decoration: InputDecoration(
                    labelText: l10n.displayNameRequired,
                    border: const OutlineInputBorder(),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return l10n.displayNameEmptyError;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _departmentController,
                  decoration: InputDecoration(
                    labelText: l10n.department,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _jobTitleController,
                  decoration: InputDecoration(
                    labelText: l10n.jobTitle,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _workEmailController,
                  decoration: InputDecoration(
                    labelText: l10n.workEmail,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Divider(height: 1, thickness: 1, color: AppColors.divider),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy ? null : widget.onBack,
                  style: TextButton.styleFrom(
                    backgroundColor: AppColors.hover,
                    foregroundColor: AppColors.textPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                  child: Text(l10n.cancel),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brandBlue,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(l10n.doneLabel),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
