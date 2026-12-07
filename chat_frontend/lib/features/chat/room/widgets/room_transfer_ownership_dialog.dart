import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/conversation_info.dart';
import '../../../../data/models/room.dart';
import '../room_state.dart';
import '../../widgets/avatar_with_presence.dart';
import '../../../../core/errors/user_facing_error.dart';
import '../../../../l10n/app_localizations.dart';

/// Feature 014 Option A — Dialog cho trưởng nhóm chọn thành viên thay
/// thế trước khi rời nhóm (Zalo strict). Trả `userId` của người được chọn,
/// `null` khi user huỷ.
/// [description] giải thích vì sao đang chọn người mới. Mặc định là ngữ cảnh
/// rời nhóm (nơi thao tác này bắt buộc); màn "Trưởng & phó nhóm" truyền câu
/// khác vì ở đó chuyển quyền là việc chủ động, không kèm rời nhóm.
Future<String?> showRoomTransferOwnershipDialog(
  BuildContext context, {
  required ConversationInfo info,
  String? description,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _Dialog(info: info, description: description),
  );
}

class _Dialog extends ConsumerStatefulWidget {
  const _Dialog({required this.info, this.description});
  final ConversationInfo info;
  final String? description;

  @override
  ConsumerState<_Dialog> createState() => _DialogState();
}

class _DialogState extends ConsumerState<_Dialog> {
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final membersAsync = ref.watch(
      roomMembersProvider(widget.info.conversationId),
    );
    final ownerId = widget.info.createdBy;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      actionsPadding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      title: Row(
        children: [
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.chooseNewOwner,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: AppLocalizations.of(context)!.close,
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        height: 380,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                widget.description ??
                    AppLocalizations.of(context)!.transferBeforeLeaving,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: membersAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      AppLocalizations.of(
                        context,
                      )!.loadFailedWith(friendlyErrorMessage(e)),
                      style: const TextStyle(color: AppColors.unreadRed),
                    ),
                  ),
                ),
                data: (members) {
                  // Loại owner hiện tại (= caller) khỏi danh sách chọn.
                  final pickable = members
                      .where((m) => m.userId != ownerId)
                      .toList();
                  if (pickable.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          AppLocalizations.of(context)!.noOneToTransferTo,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: pickable.length,
                    itemBuilder: (_, i) {
                      final m = pickable[i];
                      return _MemberRow(
                        member: m,
                        selected: _picked == m.userId,
                        onTap: () => setState(() => _picked = m.userId),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            backgroundColor: AppColors.paneAltBg,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          child: Text(AppLocalizations.of(context)!.cancel),
        ),
        FilledButton(
          onPressed: _picked == null
              ? null
              : () => Navigator.pop(context, _picked),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.brandBlue,
            disabledBackgroundColor: AppColors.brandBlue.withValues(
              alpha: 0.35,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          child: Text(AppLocalizations.of(context)!.continueAction),
        ),
      ],
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.selected,
    required this.onTap,
  });
  final RoomMember member;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            AvatarWithPresence(
              displayName: member.displayName,
              seed: member.userId,
              avatar: member.avatar,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    member.isAdmin
                        ? AppLocalizations.of(context)!.groupAdmin
                        : '@${member.username}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            _RadioCircle(selected: selected),
          ],
        ),
      ),
    );
  }
}

class _RadioCircle extends StatelessWidget {
  const _RadioCircle({required this.selected});
  final bool selected;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? AppColors.brandBlue : AppColors.textSecondary,
          width: 2,
        ),
      ),
      child: selected
          ? Center(
              child: Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: AppColors.brandBlue,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }
}
