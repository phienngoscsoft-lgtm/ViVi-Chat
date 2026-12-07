import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/errors/user_facing_error.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/api_client.dart';
import '../../../../data/models/conversation_info.dart';
import '../../../../data/models/room_join_request.dart';
import '../../../../data/room_repository.dart';
import '../../widgets/avatar_with_presence.dart';
import '../room_state.dart';
import '../../../../core/l10n/current_l10n.dart';
import '../../../../l10n/app_localizations.dart';

/// Mã lỗi server trả khi quản trị viên khác đã xử lý yêu cầu trước (FR-015).
const _alreadyHandledCode = 'JOIN_REQUEST_ALREADY_HANDLED';

/// Feature 037 — Subview "Duyệt thành viên": hàng chờ duyệt, mở từ mục cùng tên
/// trong màn Quản lý nhóm hoặc từ dải báo trong khung chat.
class RoomJoinRequestsView extends ConsumerWidget {
  const RoomJoinRequestsView({super.key, required this.info});

  final ConversationInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = info.conversationId;
    final requestsAsync = ref.watch(roomJoinRequestsProvider(roomId));

    return Container(
      color: AppColors.paneBg,
      child: Column(
        children: [
          _Header(
            onBack: () =>
                ref.read(roomJoinRequestsOpenProvider.notifier).state = false,
          ),
          Expanded(
            child: requestsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _ErrorView(
                error: error,
                onRetry: () => ref.invalidate(roomJoinRequestsProvider(roomId)),
              ),
              data: (requests) => requests.isEmpty
                  ? const _EmptyView()
                  : _RequestList(
                      roomId: roomId,
                      canDecide: info.amIAdmin,
                      requests: requests,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: AppColors.paneBg,
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          IconButton(
            tooltip: AppLocalizations.of(context)!.back,
            icon: const Icon(Icons.arrow_back, size: 22),
            onPressed: onBack,
          ),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.reviewMembers,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 48), // Cân với nút back để tiêu đề ở giữa
        ],
      ),
    );
  }
}

class _RequestList extends ConsumerWidget {
  const _RequestList({
    required this.roomId,
    required this.canDecide,
    required this.requests,
  });

  final String roomId;
  final bool canDecide;
  final List<RoomJoinRequest> requests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        Text(
          AppLocalizations.of(context)!.pendingApprovalCount(requests.length),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        for (final request in requests)
          _RequestRow(
            request: request,
            canDecide: canDecide,
            onApprove: () => _decide(context, ref, request, approve: true),
            onReject: () => _decide(context, ref, request, approve: false),
          ),
      ],
    );
  }

  /// Duyệt hoặc từ chối, rồi nạp lại danh sách cho khớp server — kể cả khi lỗi,
  /// vì lỗi hay gặp nhất là quản trị viên khác đã xử lý trước (FR-015).
  Future<void> _decide(
    BuildContext context,
    WidgetRef ref,
    RoomJoinRequest request, {
    required bool approve,
  }) async {
    final repository = ref.read(roomRepositoryProvider);
    try {
      if (approve) {
        await repository.approveJoinRequest(roomId, request.userId);
      } else {
        await repository.rejectJoinRequest(roomId, request.userId);
      }
      if (!context.mounted) return;
      AppToast.show(
        context,
        approve
            ? AppLocalizations.of(context)!.joinApproved(request.displayName)
            : AppLocalizations.of(context)!.joinRejected(request.displayName),
      );
    } catch (error) {
      if (!context.mounted) return;
      if (error is ApiException && error.code == _alreadyHandledCode) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.joinRequestAlreadyHandled,
        );
      } else {
        showErrorToast(
          context,
          error,
          action: approve
              ? AppLocalizations.of(context)!.approveFailed
              : AppLocalizations.of(context)!.rejectFailed,
        );
      }
    } finally {
      // Màn đã đóng thì thôi: sự kiện realtime cũng sẽ làm global listener nạp
      // lại, còn dùng ref sau khi widget huỷ là ném lỗi.
      if (context.mounted) {
        ref.invalidate(roomJoinRequestsProvider(roomId));
        if (approve) ref.invalidate(roomMembersProvider(roomId));
      }
    }
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({
    required this.request,
    required this.canDecide,
    required this.onApprove,
    required this.onReject,
  });

  final RoomJoinRequest request;
  final bool canDecide;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.divider, width: 0.5),
        ),
      ),
      child: Row(
        children: [
          AvatarWithPresence(
            displayName: request.displayName,
            seed: request.userId,
            avatar: request.avatar,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _subtitle(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (canDecide) ...[
            const SizedBox(width: 8),
            _DecisionButton(
              label: AppLocalizations.of(context)!.decline,
              onPressed: onReject,
              primary: false,
            ),
            // Tài khoản đã khoá không duyệt được (FR-020) — chỉ còn từ chối
            // để dọn danh sách.
            if (request.accountActive) ...[
              const SizedBox(width: 8),
              _DecisionButton(
                label: AppLocalizations.of(context)!.approve,
                onPressed: onApprove,
              ),
            ],
          ],
        ],
      ),
    );
  }

  String _subtitle() {
    final time = DateFormat(
      'HH:mm dd/MM/yyyy',
    ).format(request.requestedAt.toLocal());
    final proposer = request.requestedByName;
    final origin = proposer == null
        ? time
        : currentL10n().joinRequestAddedBy(proposer, time);
    return request.accountActive
        ? origin
        : currentL10n().joinRequestAccountLocked(origin);
  }
}

class _DecisionButton extends StatelessWidget {
  const _DecisionButton({
    required this.label,
    required this.onPressed,
    this.primary = true,
  });

  final String label;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
    const textStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
    if (primary) {
      return ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.brandBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: padding,
          shape: shape,
        ),
        onPressed: onPressed,
        child: Text(label, style: textStyle),
      );
    }
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        side: const BorderSide(color: AppColors.divider),
        padding: padding,
        shape: shape,
      ),
      onPressed: onPressed,
      child: Text(label, style: textStyle),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          AppLocalizations.of(context)!.noJoinRequests,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            height: 1.45,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppLocalizations.of(
              context,
            )!.loadListFailed(friendlyErrorMessage(error)),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.danger),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: onRetry,
            child: Text(AppLocalizations.of(context)!.retry),
          ),
        ],
      ),
    );
  }
}
