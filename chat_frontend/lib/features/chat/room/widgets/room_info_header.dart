import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/user_facing_error.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/models/conversation_info.dart';
import '../../../../data/room_repository.dart';
import '../../../../l10n/app_localizations.dart';
import '../../info/conversation_info_state.dart';
import '../../state/conversations_notifier.dart';
import '../../widgets/avatar_with_presence.dart';
import '../room_settings_provider.dart';
import '../../../profile/widgets/viewable_profile_image.dart';
import 'group_avatar.dart';
import 'room_avatar_modal.dart';
import 'room_edit_name_dialog.dart';

/// Đầu panel thông tin nhóm: ảnh nhóm, tên nhóm và lối vào đổi hai thứ đó.
///
/// Feature 029 (FR-009) — tên và ảnh nhóm đi chung cờ `allowMemberEditProfile`:
/// quản trị viên luôn đổi được, thành viên thường chỉ thấy lối vào khi cờ bật.
/// Lối vào đổi ảnh phải nằm ngay ở đây vì thành viên thường không vào được màn
/// "Quản lý nhóm". Backend tự kiểm quyền; ẩn nút chỉ để khỏi bấm rồi nhận 403.
class RoomInfoHeader extends ConsumerWidget {
  const RoomInfoHeader({super.key, required this.info});

  final ConversationInfo info;

  Future<void> _renameRoom(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final current = info.name ?? '';
    final newName = await showRoomEditNameDialog(context, currentName: current);
    if (newName == null) return;
    try {
      await ref
          .read(roomRepositoryProvider)
          .updateRoom(info.conversationId, name: newName);
      ref.invalidate(conversationInfoProvider(info.conversationId));
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (context.mounted) AppToast.show(context, l10n.renameGroupSuccess);
    } catch (e) {
      if (context.mounted) {
        AppToast.show(context, l10n.renameGroupFailed(friendlyErrorMessage(e)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(roomSettingsProvider(info.conversationId));
    final canEditProfile = info.amIAdmin || settings.allowMemberEditProfile;
    final displayName = info.name ?? l10n.groupChat;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      child: Column(
        children: [
          _RoomAvatar(
            info: info,
            displayName: displayName,
            onChangePhoto: canEditProfile
                ? () => RoomAvatarModal.show(
                    context,
                    roomId: info.conversationId,
                    roomName: info.name ?? l10n.group,
                  )
                : null,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(width: 36), // ghost spacer balance icon edit
              Flexible(
                child: Text(
                  displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              if (canEditProfile)
                _EditNameButton(onTap: () => _renameRoom(context, ref))
              else
                const SizedBox(width: 32),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoomAvatar extends StatelessWidget {
  const _RoomAvatar({
    required this.info,
    required this.displayName,
    required this.onChangePhoto,
  });

  static const double _size = 80;

  final ConversationInfo info;
  final String displayName;

  /// null = người xem không được đổi ảnh: chỉ hiện ảnh, không có nút máy ảnh.
  final VoidCallback? onChangePhoto;

  @override
  Widget build(BuildContext context) {
    final avatar = info.avatar != null
        // Bấm ảnh nhóm → xem to như mọi ảnh khác. Ảnh ghép từ avatar thành
        // viên (nhóm chưa đặt ảnh) không phải một ảnh thật nên không mở.
        ? ViewableProfileImage(
            url: ViewableProfileImage.avatarUrlOf(info.avatar),
            title: displayName,
            child: AvatarWithPresence(
              displayName: displayName,
              seed: info.conversationId,
              avatar: info.avatar,
              size: _size,
            ),
          )
        : GroupAvatar(
            members: [
              for (final member in info.topMembers ?? const <RoomInfoMember>[])
                (
                  userId: member.userId,
                  displayName: member.displayName,
                  avatar: member.avatar,
                ),
            ],
            size: _size,
          );
    final changePhoto = onChangePhoto;
    if (changePhoto == null) return avatar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -4,
          bottom: -4,
          child: _ChangePhotoButton(onTap: changePhoto),
        ),
      ],
    );
  }
}

/// Nút máy ảnh đè góc dưới-phải ảnh nhóm — cùng kiểu với nút đổi ảnh ở hồ sơ
/// cá nhân để người dùng nhận ra ngay.
class _ChangePhotoButton extends StatelessWidget {
  const _ChangePhotoButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: AppLocalizations.of(context)!.changeGroupPhoto,
      child: Material(
        color: AppColors.paneAltBg,
        shape: const CircleBorder(
          side: BorderSide(color: AppColors.paneBg, width: 2),
        ),
        elevation: 1,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: const Padding(
            padding: EdgeInsets.all(7),
            child: Icon(
              Icons.photo_camera_outlined,
              size: 16,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _EditNameButton extends StatelessWidget {
  const _EditNameButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: AppLocalizations.of(context)!.renameGroup,
      child: Material(
        color: AppColors.paneAltBg,
        shape: const CircleBorder(),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: const SizedBox(
            width: 28,
            height: 28,
            child: Icon(
              Icons.edit_outlined,
              size: 14,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
