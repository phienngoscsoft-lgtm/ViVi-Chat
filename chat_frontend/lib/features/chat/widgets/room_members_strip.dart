import 'package:flutter/material.dart';

import '../../../data/models/avatar.dart';
import 'avatar_with_presence.dart';

class RoomMembersStrip extends StatelessWidget {
  const RoomMembersStrip({super.key, required this.members});
  final List<({String userId, String displayName, Avatar? avatar})> members;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) return const SizedBox.shrink();
    final shown = members.take(4).toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          AvatarWithPresence(
            displayName: shown[i].displayName,
            seed: shown[i].userId,
            avatar: shown[i].avatar,
            size: 32,
          ),
        ],
      ],
    );
  }
}
