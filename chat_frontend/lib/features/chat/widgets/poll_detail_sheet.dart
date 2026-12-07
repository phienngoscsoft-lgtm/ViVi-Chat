import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/poll.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'avatar_with_presence.dart';

/// Feature 026 — một người trong màn "Chi tiết bình chọn", đã tra sẵn tên và
/// ảnh đại diện từ danh sách thành viên hội thoại.
class PollVoter {
  const PollVoter({
    required this.userId,
    required this.displayName,
    this.avatar,
    this.isMe = false,
    this.hasLeft = false,
  });

  final String userId;
  final String displayName;
  final Avatar? avatar;

  /// Chính người đang xem — hiển thị "Bạn" và luôn đứng đầu nhóm (FR-007b).
  final bool isMe;

  /// Không còn là thành viên hội thoại nhưng phiếu vẫn được giữ (FR-015).
  final bool hasLeft;

  /// Tên hiển thị trong danh sách.
  String label(AppLocalizations l10n) {
    if (isMe) return l10n.you;
    if (hasLeft) return l10n.pollUserLeftGroup;
    return displayName;
  }
}

/// Một nhóm trong màn chi tiết: những người đã chọn cùng một phương án.
class PollDetailGroup {
  const PollDetailGroup({
    required this.optionId,
    required this.title,
    required this.voters,
  });

  final String optionId;
  final String title;
  final List<PollVoter> voters;
}

/// Dựng danh sách nhóm cho màn chi tiết theo
/// `specs/026-room-poll/data-model.md` mục 4.
List<PollDetailGroup> buildPollDetailGroups({
  required Poll poll,
  required List<PollVoter> Function(List<String> userIds) resolveVoters,
}) {
  final ranked = <({PollOption option, int position})>[];
  for (var i = 0; i < poll.options.length; i++) {
    final option = poll.options[i];
    if (option.voterIds.isEmpty) {
      continue;
    }
    ranked.add((option: option, position: i));
  }
  ranked.sort((a, b) {
    final byVotes = b.option.voterIds.length.compareTo(
      a.option.voterIds.length,
    );
    return byVotes != 0 ? byVotes : a.position.compareTo(b.position);
  });

  return [
    for (final entry in ranked)
      PollDetailGroup(
        optionId: entry.option.id,
        title: entry.option.text,
        voters: _meFirst(resolveVoters(entry.option.voterIds)),
      ),
  ];
}

List<PollVoter> _meFirst(List<PollVoter> voters) {
  final index = voters.indexWhere((v) => v.isMe);
  if (index <= 0) return voters;
  return [voters[index], ...voters.where((v) => !v.isMe)];
}

int totalPollSelections(Poll poll) =>
    poll.options.fold(0, (sum, option) => sum + option.voterIds.length);

class PollDetailList extends StatelessWidget {
  const PollDetailList({
    super.key,
    required this.poll,
    required this.resolveVoters,
  });

  final Poll poll;
  final List<PollVoter> Function(List<String> userIds) resolveVoters;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final groups = buildPollDetailGroups(
      poll: poll,
      resolveVoters: resolveVoters,
    );

    if (groups.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Text(
          l10n.pollNoVotersYet,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      shrinkWrap: true,
      itemCount: groups.length,
      itemBuilder: (_, index) => _groupSection(context, groups[index]),
    );
  }

  Widget _groupSection(BuildContext context, PollDetailGroup group) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${group.title} (${group.voters.length})',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < group.voters.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(child: _voterTile(context, group.voters[i])),
                  const SizedBox(width: 16),
                  Expanded(
                    child: i + 1 < group.voters.length
                        ? _voterTile(context, group.voters[i + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _voterTile(BuildContext context, PollVoter voter) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        AvatarWithPresence(
          displayName: voter.displayName,
          seed: voter.userId,
          avatar: voter.avatar,
          size: 38,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            voter.label(l10n),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              color: voter.hasLeft
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
              fontStyle: voter.hasLeft ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ),
      ],
    );
  }
}
