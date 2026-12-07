import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/app_toast.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/user_summary.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../profile/peer_profile_dialog.dart';
import '../../widgets/avatar_with_presence.dart';
import 'edit_nickname_dialog.dart';

/// Header hồ sơ đối tượng chat — Feature 013.
/// Avatar lớn (tròn) + tên hiển thị + @username + icon "đổi tên gợi nhớ"
/// (Feature 016 active).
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => PeerProfileDialog.show(context, peerId: peer.id),
              child: AvatarWithPresence(
                displayName: peer.displayName,
                seed: peer.id,
                avatar: peer.avatar,
                size: 80,
                isOnline: isOnline,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Row [ghost spacer | name | gap | edit button]: ghost spacer bên
          // trái cân với (gap + edit button) bên phải → tên căn giữa **thật**
          // theo trục Column center, không bị icon đẩy lệch trái như trước.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: _EditNicknameButton.size + 8),
              Flexible(
                child: Text(
                  peer.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _EditNicknameButton(
                enabled: canEditNickname,
                onTap: canEditNickname
                    ? () => _showEditNicknameDialog(context, ref)
                    : () => AppToast.show(context, l10n.needFirstMessage),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '@${peer.username}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          if (presenceText != null) ...[
            const SizedBox(height: 4),
            Text(
              presenceText!,
              style: TextStyle(
                fontSize: 12,
                // Xanh thương hiệu chỉ dành cho "đang hoạt động"; mốc truy cập
                // đã qua là thông tin phụ, không nên tranh sự chú ý.
                color: isOnline ? AppColors.brandBlue : AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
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
        color: AppColors.paneAltBg,
        shape: const CircleBorder(),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              Icons.edit_outlined,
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
