import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../chat/state/conversations_notifier.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/user_summary.dart';
import '../../../services/auth_storage.dart';
import '../../../l10n/app_localizations.dart';
import '../../chat/widgets/avatar_with_presence.dart';
import '../../profile/profile_state.dart';
import '../../../core/errors/user_facing_error.dart';

/// Một entry trả về khi user chọn sender — gói gọn id + tên hiển thị để chip
/// có thể render label trực tiếp mà không cần lookup ngược.
///
/// `null` (Navigator.pop không có argument) = user dismiss.
///
/// `SenderFilterResult.cleared` = bấm "Tất cả" → bỏ filter.
class SenderFilterResult {
  final String? senderId;
  final String? senderDisplayName;

  const SenderFilterResult({this.senderId, this.senderDisplayName});

  static const cleared = SenderFilterResult();
  bool get isCleared => senderId == null;
}

/// Mở dialog chọn người gửi để lọc kết quả tìm tin nhắn. Danh sách = "Tất cả"
/// + "Tôi" + các peer trong [conversationsProvider] (những người user đã có
/// cuộc DM gần đây).
Future<SenderFilterResult?> showSenderFilterDialog(
  BuildContext context, {
  String? currentSenderId,
}) {
  return showDialog<SenderFilterResult>(
    context: context,
    builder: (_) => SenderFilterDialog(currentSenderId: currentSenderId),
  );
}

/// Snapshot của user hiện tại — chỉ dùng nội bộ cho dialog để hiển thị tile "Tôi".
class _MeSnapshot {
  final String id;
  final String displayName;
  const _MeSnapshot(this.id, this.displayName);
}

class SenderFilterDialog extends ConsumerStatefulWidget {
  const SenderFilterDialog({super.key, this.currentSenderId});

  final String? currentSenderId;

  @override
  ConsumerState<SenderFilterDialog> createState() => _SenderFilterDialogState();
}

class _SenderFilterDialogState extends ConsumerState<SenderFilterDialog> {
  _MeSnapshot? _me;

  @override
  void initState() {
    super.initState();
    _loadMe();
  }

  Future<void> _loadMe() async {
    final storage = ref.read(authStorageProvider);
    final id = await storage.readUserId();
    final name = await storage.readUsername();
    if (!mounted || id == null) return;
    setState(() => _me = _MeSnapshot(id, name ?? ''));
  }

  @override
  Widget build(BuildContext context) {
    final convs = ref.watch(conversationsProvider);
    final myId = _me?.id;
    final myDisplay = (_me?.displayName != null && _me!.displayName.isNotEmpty)
        ? _me!.displayName
        : AppLocalizations.of(context)!.senderFilterMe;
    final currentSenderId = widget.currentSenderId;
    final l10n = AppLocalizations.of(context)!;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360, maxHeight: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  l10n.senderFilterTitle,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: AppColors.divider),
            Flexible(
              child: convs.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l10n.failedToLoad(friendlyErrorMessage(e))),
                ),
                data: (items) {
                  final peers = <UserSummary>[];
                  final seen = <String>{};
                  for (final c in items) {
                    // Feature 014 — filter ROOM (chỉ list peer của các DM).
                    final p = c.peerWithAvatar;
                    if (p != null && seen.add(p.id)) peers.add(p);
                  }
                  return ListView(
                    shrinkWrap: true,
                    children: [
                      _SenderTile(
                        label: l10n.all,
                        icon: Icons.public,
                        selected: currentSenderId == null,
                        onTap: () => Navigator.of(
                          context,
                        ).pop(SenderFilterResult.cleared),
                      ),
                      if (myId != null)
                        _SenderTile(
                          label: l10n.senderFilterMeWithDisplay(myDisplay),
                          avatarSeed: myId,
                          avatarName: myDisplay,
                          avatar: ref.watch(meProvider).valueOrNull?.avatar,
                          selected: currentSenderId == myId,
                          onTap: () => Navigator.of(context).pop(
                            SenderFilterResult(
                              senderId: myId,
                              senderDisplayName: l10n.senderFilterMeWithDisplay(
                                myDisplay,
                              ),
                            ),
                          ),
                        ),
                      const Divider(height: 1, color: AppColors.divider),
                      for (final p in peers)
                        _SenderTile(
                          label: p.displayName,
                          avatarSeed: p.id,
                          avatarName: p.displayName,
                          avatar: p.avatar,
                          selected: currentSenderId == p.id,
                          onTap: () => Navigator.of(context).pop(
                            SenderFilterResult(
                              senderId: p.id,
                              senderDisplayName: p.displayName,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.divider, width: 1),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SenderTile extends StatelessWidget {
  const _SenderTile({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.avatarSeed,
    this.avatarName,
    this.avatar,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final String? avatarSeed;
  final String? avatarName;
  final Avatar? avatar;

  @override
  Widget build(BuildContext context) {
    final leading = icon != null
        ? CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.brandBlueSoft,
            child: Icon(icon, size: 18, color: AppColors.brandBlue),
          )
        : AvatarWithPresence(
            displayName: avatarName ?? '',
            seed: avatarSeed ?? '',
            avatar: avatar,
            size: 36,
          );
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Container(
        color: selected ? AppColors.selected : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (selected)
              const Icon(Icons.check, size: 18, color: AppColors.brandBlue),
          ],
        ),
      ),
    );
  }
}
