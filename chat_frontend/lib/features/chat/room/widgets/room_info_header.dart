import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/user_facing_error.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_icons.dart';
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

  /// Cao bằng khối đầu bảng Info của tin nhắn riêng — hai bảng chuyển qua lại
  /// không bị giật chiều cao.
  static const double heroHeight = 245;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(roomSettingsProvider(info.conversationId));
    final canEditProfile = info.amIAdmin || settings.allowMemberEditProfile;
    final displayName = info.name ?? l10n.groupChat;
    final memberCount = info.memberCount;
    // Kiểu Viber: ảnh nhóm phủ hết bề ngang, tên chữ trắng đè góc dưới trái,
    // các nút tròn trắng ở góc dưới phải.
    return SizedBox(
      height: heroHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _RoomHeroImage(info: info, displayName: displayName),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.55, 1],
                  colors: [Color(0x00000000), Color(0x8C000000)],
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16 + (_HeroRoundButton.size + 8) * 2,
            bottom: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textInverse,
                    height: 1.2,
                  ),
                ),
                if (memberCount != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    l10n.membersCount(memberCount),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.onBubbleMeSolidMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (canEditProfile)
            Positioned(
              right: 12,
              bottom: 14,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _HeroRoundButton(
                    icon: AppIcons.camera,
                    tooltip: l10n.changeGroupPhoto,
                    onTap: () => RoomAvatarModal.show(
                      context,
                      roomId: info.conversationId,
                      roomName: info.name ?? l10n.group,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _HeroRoundButton(
                    icon: AppIcons.edit,
                    tooltip: l10n.renameGroup,
                    onTap: () => _renameRoom(context, ref),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Ảnh nhóm cỡ lớn phủ khối đầu bảng. Nhóm đã đặt ảnh: bấm để xem to. Nhóm
/// chưa đặt ảnh: ảnh ghép từ thành viên đặt giữa nền nhạt (không mở được vì
/// không phải một ảnh thật).
class _RoomHeroImage extends StatelessWidget {
  const _RoomHeroImage({required this.info, required this.displayName});

  static const double _composedAvatarSize = 120;

  final ConversationInfo info;
  final String displayName;

  @override
  Widget build(BuildContext context) {
    final url = ViewableProfileImage.avatarUrlOf(info.avatar);
    final centered = ColoredBox(
      color: AppColors.brandBlueSoft,
      child: Center(
        child: info.avatar != null
            ? AvatarWithPresence(
                displayName: displayName,
                seed: info.conversationId,
                avatar: info.avatar,
                size: _composedAvatarSize,
              )
            : GroupAvatar(
                members: [
                  for (final member
                      in info.topMembers ?? const <RoomInfoMember>[])
                    (
                      userId: member.userId,
                      displayName: member.displayName,
                      avatar: member.avatar,
                    ),
                ],
                size: _composedAvatarSize,
              ),
      ),
    );
    if (info.avatar == null) return centered;
    return ViewableProfileImage(
      url: url,
      title: displayName,
      child: url == null
          ? centered
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, _) => centered,
              errorWidget: (_, _, _) => centered,
            ),
    );
  }
}

/// Nút tròn trắng đè lên góc dưới phải ảnh nhóm (đổi ảnh, đổi tên).
class _HeroRoundButton extends StatelessWidget {
  const _HeroRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  static const double size = 32;

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.paneBg,
        shape: const CircleBorder(),
        elevation: 1,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, size: 17, color: AppColors.textPrimary),
          ),
        ),
      ),
    );
  }
}
