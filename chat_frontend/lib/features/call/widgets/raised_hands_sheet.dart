import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/avatar.dart';
import '../../../services/call_media_service.dart';
import '../../chat/widgets/avatar_with_presence.dart';
import '../call_controller.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 021 — Panel liệt kê người đang giơ tay theo thứ tự thời gian (FR-011).
/// Reactive: nội dung tự cập nhật khi có người giơ/hạ tay hoặc rời cuộc gọi.
Future<void> showRaisedHandsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF1D3038),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _RaisedHandsSheet(),
  );
}

class _RaisedHandsSheet extends ConsumerWidget {
  const _RaisedHandsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hands = ref.watch(
      callControllerProvider.select((s) => s.raisedHands),
    );
    final media = ref.read(callMediaServiceProvider);
    // Ánh xạ identity → tên hiển thị từ các ô hiện tại (tránh tên cũ).
    final tiles = <String, CallTileInfo>{
      for (final tile in media.remoteParticipants()) tile.identity: tile,
      if (media.localTile() != null)
        media.localTile()!.identity: media.localTile()!,
    };

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('✋', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Text(
                  AppLocalizations.of(context)!.handsRaisedCount(hands.length),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (hands.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  AppLocalizations.of(context)!.noRaisedHands,
                  style: TextStyle(color: Colors.white70),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: hands.length,
                  itemBuilder: (context, index) {
                    final hand = hands[index];
                    final tile = tiles[hand.identity];
                    final name = tile == null
                        ? hand.identity
                        : (tile.isLocal
                              ? AppLocalizations.of(context)!.you
                              : tile.name);
                    final avatarUrl = tile?.avatarUrl;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: AvatarWithPresence(
                        displayName: name,
                        seed: hand.identity,
                        avatar: avatarUrl != null
                            ? Avatar.singleUrl(avatarUrl)
                            : null,
                        size: 40,
                      ),
                      title: Text(
                        name,
                        style: const TextStyle(color: Colors.white),
                      ),
                      trailing: Text(
                        '#${index + 1}',
                        style: const TextStyle(color: Colors.white54),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
