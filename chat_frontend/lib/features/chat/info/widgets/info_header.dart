import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/app_toast.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../data/models/user_summary.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../profile/peer_profile_dialog.dart';
import '../../../profile/widgets/viewable_profile_image.dart';
import '../../widgets/avatar_with_presence.dart';
import 'edit_nickname_dialog.dart';

/// Header hồ sơ đối tượng chat — Feature 013, dạng khối ảnh lớn kiểu Viber:
/// ảnh đại diện phủ ngang + tên, @username, trạng thái chữ trắng + nút "đổi
/// tên gợi nhớ" (Feature 016).
class InfoHeader extends ConsumerWidget {
  const InfoHeader({
    super.key,
    required this.conversationId,
    required this.peer,
    this.isOnline = false,
    this.presenceText,
    this.canEditNickname = true,
  });

  final String conversationId;
  final UserSummary peer;
  final bool isOnline;

  /// Feature 036 — dòng trạng thái đầy đủ: "Đang hoạt động" hoặc
  /// "Truy cập N phút trước". null = không hiện dòng nào (nhóm, kho cá nhân).
  final String? presenceText;

  /// False khi hội thoại chưa tồn tại phía server (DM chưa có tin nhắn) — tên
  /// gợi nhớ lưu theo conversationId nên chưa lưu được; xem
  /// `ConversationInfo.hasRealConversation`.
  final bool canEditNickname;

  void _showEditNicknameDialog(BuildContext context, WidgetRef ref) {
    editNicknameWithFeedback(
      context,
      ref,
      conversationId: conversationId,
      targetUserId: peer.id,
      currentName: peer.displayName,
    );
  }

  /// Cao của khối ảnh đầu bảng, như Viber desktop (~245px).
  static const double heroHeight = 245;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final subtitle = ['@${peer.username}', ?presenceText].join(' · ');
    // Kiểu Viber: ảnh đại diện phủ hết bề ngang, tên chữ trắng đè lên góc
    // dưới trái, nút phụ ở góc dưới phải. Bấm vào ảnh mở hồ sơ.
    return SizedBox(
      height: heroHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => PeerProfileDialog.show(context, peerId: peer.id),
              child: _HeroImage(peer: peer),
            ),
          ),
          // Dải tối mờ dần ở đáy để chữ trắng đọc được trên mọi ảnh.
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
            right: 16 + _EditNicknameButton.size + 8,
            bottom: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  peer.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textInverse,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.onBubbleMeSolidMuted,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 12,
            bottom: 14,
            child: _EditNicknameButton(
              enabled: canEditNickname,
              onTap: canEditNickname
                  ? () => _showEditNicknameDialog(context, ref)
                  : () => AppToast.show(context, l10n.needFirstMessage),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ảnh đại diện cỡ lớn phủ khối đầu bảng; chưa có ảnh thì nền màu riêng của
/// người đó kèm chữ cái đầu to.
class _HeroImage extends StatelessWidget {
  const _HeroImage({required this.peer});

  final UserSummary peer;

  static const double _presetAvatarSize = 150;

  @override
  Widget build(BuildContext context) {
    final url = ViewableProfileImage.avatarUrlOf(peer.avatar);
    final fallback = ColoredBox(
      color: AvatarWithPresence.colorForSeed(peer.id),
      child: Center(
        child: Text(
          peer.displayName.isEmpty
              ? '?'
              : peer.displayName.characters.first.toUpperCase(),
          style: const TextStyle(
            fontSize: 96,
            fontWeight: FontWeight.w600,
            color: AppColors.textInverse,
          ),
        ),
      ),
    );
    // Ảnh đại diện dạng hình có sẵn (không có URL ảnh chụp): vẽ to ở giữa
    // trên nền nhạt thay vì mất hẳn ảnh người đó chọn.
    if (url == null && peer.avatar != null) {
      return ColoredBox(
        color: AppColors.brandBlueSoft,
        child: Center(
          child: AvatarWithPresence(
            displayName: peer.displayName,
            seed: peer.id,
            avatar: peer.avatar,
            size: _presetAvatarSize,
          ),
        ),
      );
    }
    if (url == null) return fallback;
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (_, _) => fallback,
      errorWidget: (_, _, _) => fallback,
    );
  }
}

/// Button tròn cạnh tên peer — style Zalo (Feature 013).
/// Background `paneAltBg` (xám nhạt), 28×28px, icon edit 14px. Tap → toast
/// (feature 016 sẽ thay logic).
class _EditNicknameButton extends StatelessWidget {
  const _EditNicknameButton({required this.onTap, this.enabled = true});

  /// Kích thước button — public để [InfoHeader] dùng làm ghost spacer cân
  /// đối xứng giúp tên căn giữa thật sự.
  static const double size = 28;

  final VoidCallback onTap;

  /// False = làm mờ + tooltip đổi thành lý do chưa dùng được; vẫn bấm được để
  /// [onTap] giải thích, không để nút "chết" không phản hồi.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Tooltip(
      message: enabled ? l10n.editNicknameTooltip : l10n.needFirstMessage,
      child: Material(
        // Nút tròn trắng nổi trên ảnh (góc dưới phải khối đầu bảng).
        color: AppColors.paneBg,
        shape: const CircleBorder(),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              AppIcons.edit,
              size: 14,
              color: enabled
                  ? AppColors.textSecondary
                  : AppColors.textSecondary.withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
    );
  }
}
