import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/auth_storage.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/tag_localization.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/conversation_summary.dart';
import '../../../data/models/user_tag.dart';
import '../../../l10n/app_localizations.dart';
import '../state/conversation_ui_state.dart';
import '../state/tags_notifier.dart';
import '../tags/manage_tags_dialog.dart';
import 'conversation_action_dialogs.dart';
import 'conversation_tile.dart' show TagIcon;
import 'invite_group_modal.dart';

/// Bảng tùy chọn cho một hội thoại trên mobile (tham chiếu Zalo — nút "Thêm"
/// trong hàng vuốt). Bốn mục đầu theo đúng thứ tự Zalo; phần dưới là các hành
/// động riêng của app.
///
/// Xóa và Đánh dấu chưa đọc KHÔNG có ở đây — chúng đã là nút riêng trong hàng
/// vuốt, đưa vào lần nữa chỉ làm bảng dài thêm.
class ConversationOptionsSheet extends ConsumerWidget {
  const ConversationOptionsSheet({
    super.key,
    required this.conversation,
    required this.pinned,
    required this.isMovedToKhac,
    required this.assignedTagId,
    required this.onTogglePin,
    required this.onToggleMoveToKhac,
    required this.onMute,
    required this.onHide,
    required this.onAssignTag,
    required this.onClearHistory,
  });

  final ConversationSummary conversation;
  final bool pinned;
  final bool isMovedToKhac;
  final String? assignedTagId;
  final VoidCallback onTogglePin;
  final VoidCallback onToggleMoveToKhac;
  final void Function(int?) onMute;
  final VoidCallback onHide;
  final void Function(String?) onAssignTag;
  final VoidCallback onClearHistory;

  static Future<void> show(
    BuildContext context, {
    required ConversationSummary conversation,
    required bool pinned,
    required bool isMovedToKhac,
    required String? assignedTagId,
    required VoidCallback onTogglePin,
    required VoidCallback onToggleMoveToKhac,
    required void Function(int?) onMute,
    required VoidCallback onHide,
    required void Function(String?) onAssignTag,
    required VoidCallback onClearHistory,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => ConversationOptionsSheet(
        conversation: conversation,
        pinned: pinned,
        isMovedToKhac: isMovedToKhac,
        assignedTagId: assignedTagId,
        onTogglePin: onTogglePin,
        onToggleMoveToKhac: onToggleMoveToKhac,
        onMute: onMute,
        onHide: onHide,
        onAssignTag: onAssignTag,
        onClearHistory: onClearHistory,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final isMuted = conversation.isMutedNow();

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _SheetGrabber(),
          _SheetTitle(l10n.conversationOptions),
          const Divider(height: 1, color: AppColors.divider),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                _OptionRow(
                  icon: pinned ? Icons.push_pin : Icons.push_pin_outlined,
                  label: pinned ? l10n.unpin : l10n.pin,
                  onTap: () => _closeThen(context, onTogglePin),
                ),
                if (isMuted)
                  _OptionRow(
                    icon: Icons.notifications_active_outlined,
                    label: l10n.unmuteNotification,
                    onTap: () => _closeThen(context, () {
                      onMute(null);
                      AppToast.show(context, l10n.toastMuteOff);
                    }),
                  )
                else
                  _OptionRow(
                    icon: Icons.notifications_off_outlined,
                    label: l10n.muteNotification,
                    hasSubmenu: true,
                    onTap: () => _openMuteDurationSheet(context),
                  ),
                _OptionRow(
                  icon: Icons.swap_horiz,
                  label: isMovedToKhac ? l10n.moveToPriority : l10n.moveToOther,
                  onTap: () => _closeThen(context, onToggleMoveToKhac),
                ),
                Builder(
                  builder: (context) {
                    final uiState = ref.watch(conversationUiProvider);
                    final isHidden =
                        uiState.hiddenConversations.contains(
                          conversation.conversationId,
                        ) ||
                        (conversation.peer != null &&
                            uiState.hiddenConversations.contains(
                              conversation.peer!.id,
                            ));

                    if (isHidden) {
                      return _OptionRow(
                        icon: Icons.visibility_outlined,
                        label: l10n.unhideConversation,
                        onTap: () async {
                          final confirm =
                              await showUnhideConversationConfirmDialog(
                                context,
                              );
                          if (!context.mounted || !confirm) return;
                          await ref
                              .read(conversationUiProvider.notifier)
                              .unhideConversationLocally(
                                conversation.conversationId,
                              );
                          if (conversation.peer != null) {
                            await ref
                                .read(conversationUiProvider.notifier)
                                .unhideConversationLocally(
                                  conversation.peer!.id,
                                );
                          }
                          if (!context.mounted) return;
                          _closeThen(context, () {
                            AppToast.show(context, l10n.toastUnhideSuccess);
                          });
                        },
                      );
                    }

                    return _OptionRow(
                      icon: Icons.visibility_off_outlined,
                      label: l10n.hideConversation,
                      onTap: () async {
                        final hidden = await showHideConversationPinDialog(
                          context,
                          ref.read(currentAccountIdProvider),
                        );
                        if (!context.mounted) return;
                        if (hidden) {
                          _closeThen(context, () {
                            onHide();
                            AppToast.show(context, l10n.toastHideSuccess);
                          });
                        }
                      },
                    );
                  },
                ),
                const Divider(height: 1, color: AppColors.divider),
                _OptionRow(
                  icon: Icons.label_outline,
                  label: l10n.classify,
                  hasSubmenu: true,
                  onTap: () => _openClassifySheet(context, ref, l10n),
                ),
                if (!conversation.isRoom && conversation.peer != null)
                  _OptionRow(
                    icon: Icons.group_add_outlined,
                    label: l10n.inviteToGroup,
                    onTap: () {
                      Navigator.pop(context);
                      showDialog<void>(
                        context: context,
                        builder: (_) => InviteGroupModal(
                          contactName:
                              conversation.peer?.displayName ??
                              l10n.strangerLabel,
                          contactId: conversation.peer?.id,
                        ),
                      );
                    },
                  ),
                _OptionRow(
                  icon: Icons.auto_delete_outlined,
                  label: l10n.autoDeleteMessages,
                  hasSubmenu: true,
                  onTap: () => _openAutoDeleteSheet(context, l10n),
                ),
                _OptionRow(
                  icon: Icons.cleaning_services_outlined,
                  label: l10n.clearChatHistoryMenu,
                  onTap: () async {
                    final confirmed = await showClearHistoryConfirmDialog(
                      context,
                    );
                    if (!context.mounted) return;
                    if (confirmed) {
                      _closeThen(context, () {
                        onClearHistory();
                        AppToast.show(context, l10n.toastClearHistorySuccess);
                      });
                    }
                  },
                ),
                const Divider(height: 1, color: AppColors.divider),
                _OptionRow(
                  icon: Icons.report_problem_outlined,
                  label: l10n.reportViolationMenu,
                  onTap: () async {
                    final confirmed = await showReportConversationConfirmDialog(
                      context,
                    );
                    if (!context.mounted) return;
                    if (confirmed) {
                      _closeThen(context, () {
                        AppToast.show(context, l10n.reportViolationSuccess);
                      });
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Đóng bảng trước rồi mới chạy hành động — toast hiện đè lên bảng đang trượt
  /// xuống trông rối, và người dùng cần thấy ngay kết quả trên danh sách.
  void _closeThen(BuildContext context, VoidCallback action) {
    Navigator.pop(context);
    action();
  }

  Future<void> _openMuteDurationSheet(BuildContext context) async {
    final chosen = await showMuteDurationSheet(context);
    if (chosen == null || !context.mounted) return;

    _closeThen(context, () {
      onMute(chosen.minutes);
      AppToast.show(context, chosen.toastMessage);
    });
  }

  Future<void> _openClassifySheet(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final tags = ref.read(tagsProvider).valueOrNull ?? const <UserTag>[];

    final chosen = await _showOptionSubSheet<UserTag?>(
      context,
      title: l10n.classify,
      itemBuilder: (sheetContext) => [
        for (final tag in tags)
          _OptionRow(
            leading: TagIcon(color: tag.color),
            label: getLocalizedTagName(context, tag.name),
            trailing: assignedTagId == tag.id
                ? const Icon(Icons.check, size: 18, color: AppColors.brandBlue)
                : null,
            onTap: () => Navigator.pop(sheetContext, tag),
          ),
        const Divider(height: 1, color: AppColors.divider),
        _OptionRow(
          label: l10n.manageTags,
          onTap: () {
            Navigator.pop(sheetContext);
            ManageTagsDialog.show(context);
          },
        ),
      ],
    );
    if (chosen == null || !context.mounted) return;

    // Chạm lại thẻ đang gán = gỡ gán, giống menu trên desktop.
    final isRemoving = assignedTagId == chosen.id;
    _closeThen(context, () {
      onAssignTag(isRemoving ? null : chosen.id);
      AppToast.show(
        context,
        isRemoving
            ? l10n.assignedTagRemoved
            : l10n.assignedTagAdded(getLocalizedTagName(context, chosen.name)),
      );
    });
  }

  Future<void> _openAutoDeleteSheet(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    // Chưa có backend cho tự xóa — giữ đúng hành vi của menu desktop hiện tại
    // (chỉ báo toast) để hai lối vào không nói hai điều khác nhau.
    final options = <(String, String)>[
      (l10n.noAutoDelete, l10n.toastAutoDeleteOff),
      (l10n.autoDelete1d, l10n.toastAutoDelete1d),
      (l10n.autoDelete7d, l10n.toastAutoDelete7d),
      (l10n.autoDelete30d, l10n.toastAutoDelete30d),
    ];

    final chosen = await _showOptionSubSheet<(String, String)>(
      context,
      title: l10n.autoDeleteMessages,
      itemBuilder: (sheetContext) => [
        for (final option in options)
          _OptionRow(
            label: option.$1,
            onTap: () => Navigator.pop(sheetContext, option),
          ),
      ],
    );
    if (chosen == null || !context.mounted) return;

    _closeThen(context, () => AppToast.show(context, chosen.$2));
  }
}

/// Thời hạn tắt thông báo người dùng vừa chọn. [minutes] = -1 nghĩa là vĩnh
/// viễn; [toastMessage] là câu báo tương ứng để nơi gọi hiển thị.
typedef MuteDurationChoice = ({int minutes, String toastMessage});

/// Bảng chọn thời hạn tắt thông báo. Dùng chung cho bảng "Tùy chọn" (nút Thêm
/// khi vuốt) và menu nhấn giữ — hai lối vào phải cho cùng danh sách mốc.
///
/// Trả về null khi người dùng đóng bảng mà không chọn. Hàm KHÔNG tự gọi
/// `onMute` để nơi gọi tự quyết thứ tự đóng bảng / hiện toast.
Future<MuteDurationChoice?> showMuteDurationSheet(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final durations = <({int minutes, String label, String toastMessage})>[
    (minutes: 60, label: l10n.mute1h, toastMessage: l10n.toastMute1h),
    (minutes: 240, label: l10n.mute4h, toastMessage: l10n.toastMute4h),
    (minutes: 480, label: l10n.mute8h, toastMessage: l10n.toastMute8h),
    (minutes: -1, label: l10n.muteForever, toastMessage: l10n.toastMuteForever),
  ];

  final chosen = await _showOptionSubSheet<MuteDurationChoice>(
    context,
    title: l10n.muteNotification,
    itemBuilder: (sheetContext) => [
      for (final duration in durations)
        _OptionRow(
          label: duration.label,
          onTap: () => Navigator.pop(sheetContext, (
            minutes: duration.minutes,
            toastMessage: duration.toastMessage,
          )),
        ),
    ],
  );
  return chosen;
}

/// Bảng con cho các mục có nhiều lựa chọn (thời hạn tắt thông báo, thẻ…).
Future<T?> _showOptionSubSheet<T>(
  BuildContext context, {
  required String title,
  required List<Widget> Function(BuildContext) itemBuilder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _SheetGrabber(),
          _SheetTitle(title),
          const Divider(height: 1, color: AppColors.divider),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: itemBuilder(sheetContext),
            ),
          ),
        ],
      ),
    ),
  );
}

class _SheetGrabber extends StatelessWidget {
  const _SheetGrabber();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 4,
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.divider,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.onTap,
    this.icon,
    this.leading,
    this.trailing,
    this.hasSubmenu = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  /// Widget thay cho [icon] khi cần vẽ riêng (vd hình thẻ phân loại).
  final Widget? leading;

  final Widget? trailing;

  /// Mục mở bảng con — hiện mũi tên để người dùng biết còn lựa chọn phía sau.
  final bool hasSubmenu;

  @override
  Widget build(BuildContext context) {
    final leadingWidget =
        leading ??
        (icon == null
            ? null
            : Icon(icon, size: 22, color: AppColors.textPrimary));

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            if (leadingWidget != null) ...[
              SizedBox(width: 26, child: Center(child: leadingWidget)),
              const SizedBox(width: 16),
            ],
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            ?trailing,
            if (hasSubmenu)
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textSecondary,
              ),
          ],
        ),
      ),
    );
  }
}
