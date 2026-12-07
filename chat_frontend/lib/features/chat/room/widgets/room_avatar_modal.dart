import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../data/avatar_repository.dart';
import '../../../../data/models/avatar.dart';
import '../../info/conversation_info_state.dart';
import '../../state/conversations_notifier.dart';
import '../../../profile/avatar_edit_flow.dart';
import '../room_state.dart';
import '../../../../core/errors/user_facing_error.dart';
import '../../../../l10n/app_localizations.dart';

/// Feature 015 US2 — Modal "Đổi ảnh nhóm". Ai mở được là việc của nơi gọi:
/// quản trị viên, hoặc thành viên thường khi nhóm bật cờ cho đổi tên & ảnh
/// (Feature 029) — backend kiểm lại quyền ở mỗi lần gọi.
///
/// Reuse [AvatarEditFlow] (cùng picker + crop UX với avatar user) — chỉ khác
/// callback upload/delete gọi vào endpoint room avatar.
///
/// Modal mở thẳng vào picker view; back-arrow trong crop view tự pop về picker
/// (handled bởi AvatarEditFlow). Nút X đóng modal.
///
/// Sau upload/delete: làm mới ngay phía người vừa đổi, không đợi round-trip
/// Centrifugo (xem [_refreshAfterChange]). Các thành viên khác nhận event qua
/// kênh `chat:room:<roomId>` (xem `AvatarChannelPublisher`).
class RoomAvatarModal extends ConsumerWidget {
  const RoomAvatarModal._({required this.roomId, required this.roomName});

  final String roomId;
  final String roomName;

  static Future<void> show(
    BuildContext context, {
    required String roomId,
    required String roomName,
  }) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => RoomAvatarModal._(roomId: roomId, roomName: roomName),
    );
  }

  /// Ảnh nhóm nằm ở ba nơi: thông tin nhóm, đầu panel Thông tin và danh sách
  /// hội thoại. [avatar] null = vừa xoá ảnh.
  void _refreshAfterChange(WidgetRef ref, Avatar? avatar) {
    ref.invalidate(roomInfoProvider(roomId));
    ref.invalidate(conversationInfoProvider(roomId));
    ref
        .read(conversationsProvider.notifier)
        .handleAvatarUpdated(roomId, true, avatar);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Lấy avatar hiện tại từ roomInfoProvider; modal show empty state nếu
    // room chưa có avatar.
    final roomAsync = ref.watch(roomInfoProvider(roomId));

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Material(
          color: AppColors.paneBg,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: roomAsync.when(
            loading: () => const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                AppLocalizations.of(
                  context,
                )!.groupLoadFailed(friendlyErrorMessage(e)),
              ),
            ),
            data: (room) => AvatarEditFlow(
              currentAvatar: room.avatar,
              headerTitle: AppLocalizations.of(context)!.groupAvatar,
              emptyStateText: AppLocalizations.of(
                context,
              )!.groupNamedNoAvatar(roomName),
              deleteConfirmTitle: AppLocalizations.of(
                context,
              )!.groupAvatarDeleteTitle,
              deleteConfirmMessage: AppLocalizations.of(
                context,
              )!.groupAvatarDeleteBodyAll,
              onUpload: (bytes) async {
                final avatar = await ref
                    .read(avatarRepositoryProvider)
                    .uploadRoomAvatar(
                      roomId: roomId,
                      bytes: bytes,
                      filename: 'avatar.png',
                    );
                _refreshAfterChange(ref, avatar);
              },
              onDelete: () async {
                await ref
                    .read(avatarRepositoryProvider)
                    .deleteRoomAvatar(roomId);
                _refreshAfterChange(ref, null);
              },
              onClose: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ),
    );
  }
}
