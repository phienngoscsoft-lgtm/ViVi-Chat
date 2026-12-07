import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/layout/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../info/conversation_info_state.dart';
import '../../search/chat_search_state.dart';
import '../room_state.dart';
import '../../../../l10n/app_localizations.dart';

/// Feature 037 — Dải báo "N yêu cầu tham gia đang chờ duyệt" trong khung chat
/// nhóm (FR-009).
///
/// Chỉ trưởng/phó nhóm thấy, chỉ khi có yêu cầu. Thành viên thường không nạp
/// danh sách chờ ở đây — dải này không dành cho họ. Số đếm tự cập nhật nhờ
/// global listener invalidate [roomJoinRequestsProvider] khi có sự kiện
/// `room.join_request.*`.
class RoomJoinRequestBanner extends ConsumerWidget {
  const RoomJoinRequestBanner({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final amIAdmin =
        ref.watch(conversationInfoProvider(roomId)).valueOrNull?.amIAdmin ??
        false;
    if (!amIAdmin) return const SizedBox.shrink();

    final pendingCount =
        ref.watch(roomJoinRequestsProvider(roomId)).valueOrNull?.length ?? 0;
    if (pendingCount == 0) return const SizedBox.shrink();

    return Material(
      color: AppColors.brandBlue.withValues(alpha: 0.08),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => _openJoinRequests(context, ref),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              const Icon(
                Icons.person_add_alt_1_outlined,
                size: 20,
                color: AppColors.brandBlue,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppLocalizations.of(
                    context,
                  )!.joinRequestsPending(pendingCount),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const Text(
                'Xem',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.brandBlue,
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.brandBlue,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Mở thẳng danh sách duyệt, đặt chồng trên màn Quản lý nhóm để back quay
  /// về đó. Panel bên cạnh (wide) và màn thông tin riêng (mobile) đọc cùng bộ
  /// cờ subview nên chỉ khác bước mở.
  void _openJoinRequests(BuildContext context, WidgetRef ref) {
    // Hai subview này được ưu tiên hiển thị trước danh sách duyệt, còn sót thì
    // sẽ che mất nó.
    ref.read(roomMembersListOpenProvider.notifier).state = false;
    ref.read(roomBlockedOpenProvider.notifier).state = false;
    ref.read(roomManageOpenProvider.notifier).state = true;
    ref.read(roomJoinRequestsOpenProvider.notifier).state = true;

    if (sidePanelLivesInShell(context)) {
      ref.read(chatSearchOpenProvider.notifier).state = false;
      ref.read(infoPanelOpenProvider.notifier).state = true;
    } else {
      context.push('/chat/$roomId/info');
    }
  }
}
