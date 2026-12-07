import 'package:flutter/material.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/avatar.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'avatar_with_presence.dart';
import 'emoji_image.dart';
import '../../../core/l10n/current_l10n.dart';

/// Một người đã thả biểu cảm lên tin nhắn — view-model cho badge/sheet, đã tra
/// sẵn tên và ảnh đại diện từ danh sách thành viên.
class ReactionUser {
  const ReactionUser({
    required this.userId,
    required this.displayName,
    required this.emoji,
    this.avatar,
    this.isMe = false,
  });

  final String userId;
  final String displayName;
  final String emoji;
  final Avatar? avatar;

  /// Chính người đang xem — hiển thị "Bạn" và đứng đầu danh sách.
  final bool isMe;

  /// Tên hiển thị trong danh sách.
  String getLabel(AppLocalizations l10n) => isMe ? l10n.you : displayName;
  String get label => isMe ? currentL10n().you : displayName;
}

/// Tên hiển thị trong tooltip hover (desktop) — cắt bớt khi quá dài để tooltip
/// không phủ kín màn hình.
String? reactionUsersTooltip(
  List<ReactionUser> users, {
  int maxLines = 6,
  AppLocalizations? l10n,
}) {
  if (users.isEmpty) return null;
  final youText = (l10n ?? currentL10n()).you;
  if (users.length <= maxLines) {
    return users.map((u) => u.isMe ? youText : u.displayName).join('\n');
  }
  final shown = users
      .take(maxLines)
      .map((u) => u.isMe ? youText : u.displayName)
      .toList();
  final moreText = (l10n ?? currentL10n()).andMoreUsers(
    users.length - maxLines,
  );
  return '${shown.join('\n')}\n$moreText';
}

/// Mở danh sách đầy đủ người đã thả biểu cảm.
Future<void> showReactionUsers(BuildContext context, List<ReactionUser> users) {
  if (users.isEmpty) return Future.value();

  final content = _ReactionUsersList(users: users);
  if (!usesMobileUi(context)) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360, maxHeight: 480),
          child: content,
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => SafeArea(child: content),
  );
}

class _ReactionUsersList extends StatelessWidget {
  const _ReactionUsersList({required this.users});

  final List<ReactionUser> users;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            l10n.reactionsTitle(users.length),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: users.length,
            itemBuilder: (_, index) => _ReactionUserRow(user: users[index]),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _ReactionUserRow extends StatelessWidget {
  const _ReactionUserRow({required this.user});

  final ReactionUser user;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          AvatarWithPresence(
            displayName: user.displayName,
            seed: user.userId,
            avatar: user.avatar,
            size: 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              user.getLabel(l10n),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          EmojiImage(emoji: user.emoji, size: 20),
        ],
      ),
    );
  }
}
