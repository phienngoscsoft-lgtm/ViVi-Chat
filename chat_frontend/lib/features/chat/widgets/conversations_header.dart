import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../l10n/app_localizations.dart';
import '../state/conversation_ui_state.dart';
import '../state/tags_notifier.dart';
import '../tags/manage_tags_dialog.dart';
import '../my_documents/my_documents_identity.dart';
import '../../../core/utils/tag_localization.dart';
import '../../../data/models/user_tag.dart';
import '../../profile/profile_state.dart';

/// Header pane danh sách: search + 2 action icon + tabs Ưu tiên/Khác + phân loại.
class ConversationsHeader extends ConsumerWidget {
  const ConversationsHeader({
    super.key,
    required this.onSearchTap,
    required this.onAddFriend,
    required this.onCreateGroup,
  });

  final VoidCallback onSearchTap;
  final VoidCallback onAddFriend;
  final VoidCallback onCreateGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTab = ref.watch(
      conversationUiProvider.select((s) => s.activeTab),
    );
    final l10n = AppLocalizations.of(context)!;
    final tags = ref.watch(tagsProvider).valueOrNull ?? const <UserTag>[];

    if (usesMobileUi(context)) {
      final menuItemStyle = ButtonStyle(
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.hovered)) {
            return AppColors.hover;
          }
          return Colors.white;
        }),
        foregroundColor: WidgetStateProperty.all(AppColors.textPrimary),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        elevation: WidgetStateProperty.all(0),
        alignment: Alignment.centerLeft,
        shape: WidgetStateProperty.all(
          const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      );

      const menuTextStyle = TextStyle(
        fontSize: 14,
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w400,
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Kiểu Viber: đầu danh sách nền trắng, ô tìm kiếm xám nhạt bo tròn.
          Container(
            color: AppColors.paneBg,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: onSearchTap,
                          child: AbsorbPointer(
                            child: TextField(
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 15,
                              ),
                              decoration: InputDecoration(
                                hintText: l10n.search,
                                hintStyle: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 15,
                                ),
                                prefixIcon: const Icon(
                                  AppIcons.search,
                                  size: 20,
                                  color: AppColors.textSecondary,
                                ),
                                filled: true,
                                fillColor: AppColors.paneAltBg,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  borderSide: BorderSide.none,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  borderSide: BorderSide.none,
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    MenuAnchor(
                      style: MenuStyle(
                        minimumSize: WidgetStateProperty.all(
                          const Size(200, 0),
                        ),
                        maximumSize: WidgetStateProperty.all(
                          const Size(240, double.infinity),
                        ),
                        backgroundColor: WidgetStateProperty.all(Colors.white),
                        elevation: WidgetStateProperty.all(6),
                        padding: WidgetStateProperty.all(EdgeInsets.zero),
                        shape: WidgetStateProperty.all(
                          RoundedRectangleBorder(
                            side: const BorderSide(
                              color: AppColors.divider,
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      builder: (context, controller, child) {
                        return IconButton(
                          icon: const Icon(
                            AppIcons.add,
                            size: 26,
                            color: AppColors.brandBlue,
                          ),
                          onPressed: () {
                            if (controller.isOpen) {
                              controller.close();
                            } else {
                              controller.open();
                            }
                          },
                        );
                      },
                      menuChildren: [
                        MenuItemButton(
                          style: menuItemStyle,
                          onPressed: onAddFriend,
                          child: Row(
                            children: [
                              const Icon(
                                AppIcons.addContact,
                                size: 18,
                                color: AppColors.textPrimary,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                AppLocalizations.of(context)!.addFriend,
                                style: menuTextStyle,
                              ),
                            ],
                          ),
                        ),
                        MenuItemButton(
                          style: menuItemStyle,
                          onPressed: onCreateGroup,
                          child: Row(
                            children: [
                              const Icon(
                                AppIcons.addGroup,
                                size: 18,
                                color: AppColors.textPrimary,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                AppLocalizations.of(context)!.createGroup,
                                style: menuTextStyle,
                              ),
                            ],
                          ),
                        ),
                        // [TẠM ẨN Truyền file] Bỏ comment để hiện lại mục
                        // "Truyền file" trong menu "+".
                        // MenuItemButton(
                        //   style: menuItemStyle,
                        //   onPressed: () => _showComingSoon(
                        //     context,
                        //     "Truyền file (My Documents)",
                        //   ),
                        //   child: Row(
                        //     children: [
                        //       const Icon(
                        //         Icons.cloud_queue_outlined,
                        //         size: 18,
                        //         color: AppColors.textPrimary,
                        //       ),
                        //       const SizedBox(width: 12),
                        //       const Text("Truyền file", style: menuTextStyle),
                        //     ],
                        //   ),
                        // ),
                        MenuItemButton(
                          style: menuItemStyle,
                          onPressed: () => openMyDocuments(context, ref),
                          child: Row(
                            children: [
                              const Icon(
                                MyDocumentsIdentity.icon,
                                size: 18,
                                color: AppColors.textPrimary,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                AppLocalizations.of(context)!.personalDrive,
                                style: menuTextStyle,
                              ),
                            ],
                          ),
                        ),
                        if (ref.watch(isAdminProvider))
                          MenuItemButton(
                            style: menuItemStyle,
                            onPressed: () => context.push('/admin/users'),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.manage_accounts_outlined,
                                  size: 18,
                                  color: AppColors.textPrimary,
                                ),
                                SizedBox(width: 12),
                                Text(
                                  AppLocalizations.of(
                                    context,
                                  )!.adminScreenTitle,
                                  style: menuTextStyle,
                                ),
                              ],
                            ),
                          ),
                        // [TẠM ẨN Thiết bị đăng nhập] Bỏ comment để hiện lại
                        // mục "Thiết bị đăng nhập" trong menu "+".
                        // MenuItemButton(
                        //   style: menuItemStyle,
                        //   onPressed: () =>
                        //       _showComingSoon(context, "Thiết bị đăng nhập"),
                        //   child: Row(
                        //     children: [
                        //       const Icon(
                        //         Icons.computer_outlined,
                        //         size: 18,
                        //         color: AppColors.textPrimary,
                        //       ),
                        //       const SizedBox(width: 12),
                        //       const Text(
                        //         "Thiết bị đăng nhập",
                        //         style: menuTextStyle,
                        //       ),
                        //     ],
                        //   ),
                        // ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _TabButton(
                  label: l10n.tabPriority,
                  active: activeTab == ConversationTab.uuTien,
                  activeColor: AppColors.textPrimary,
                  onTap: () => ref
                      .read(conversationUiProvider.notifier)
                      .setTab(ConversationTab.uuTien),
                ),
                const SizedBox(width: 24),
                _TabButton(
                  label: l10n.tabOther,
                  active: activeTab == ConversationTab.khac,
                  activeColor: AppColors.textPrimary,
                  unreadCount: ref.watch(otherUnreadCountProvider),
                  showAsDot: true,
                  onTap: () => ref
                      .read(conversationUiProvider.notifier)
                      .setTab(ConversationTab.khac),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          color: AppColors.paneBg,
          child: Row(
            children: [
              Expanded(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: onSearchTap,
                    child: AbsorbPointer(
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: l10n.search,
                          prefixIcon: const Icon(
                            AppIcons.search,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: l10n.addConversation,
                icon: const Icon(AppIcons.addContact, size: 22),
                color: AppColors.textPrimary,
                onPressed: onAddFriend,
              ),
              IconButton(
                tooltip: l10n.createGroup,
                icon: const Icon(AppIcons.addGroup, size: 22),
                color: AppColors.textPrimary,
                onPressed: onCreateGroup,
              ),
            ],
          ),
        ),
        Container(
          color: AppColors.paneBg,
          padding: const EdgeInsets.fromLTRB(12, 2, 8, 10),
          child: Row(
            children: [
              // Kiểu Viber: Tất cả · Chưa đọc · từng thẻ phân loại như thư
              // mục · Khác (tin từ người lạ) · nút + quản lý thẻ. Cuộn ngang
              // khi nhiều thẻ.
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: _buildFolderChips(context, ref, tags)),
                ),
              ),
              MenuAnchor(
                style: MenuStyle(
                  minimumSize: WidgetStateProperty.all(const Size(180, 0)),
                  maximumSize: WidgetStateProperty.all(
                    const Size(220, double.infinity),
                  ),
                  backgroundColor: WidgetStateProperty.all(Colors.white),
                  elevation: WidgetStateProperty.all(6),
                  padding: WidgetStateProperty.all(EdgeInsets.zero),
                  shape: WidgetStateProperty.all(
                    RoundedRectangleBorder(
                      side: const BorderSide(
                        color: AppColors.divider,
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                builder: (context, controller, child) {
                  return IconButton(
                    tooltip: l10n.options,
                    icon: const Icon(AppIcons.more, size: 20),
                    color: AppColors.textSecondary,
                    onPressed: () {
                      if (controller.isOpen) {
                        controller.close();
                      } else {
                        controller.open();
                      }
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  );
                },
                menuChildren: [
                  MenuItemButton(
                    style: ButtonStyle(
                      padding: WidgetStateProperty.all(
                        const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      backgroundColor: WidgetStateProperty.resolveWith<Color?>((
                        states,
                      ) {
                        if (states.contains(WidgetState.hovered)) {
                          return AppColors.hover;
                        }
                        return Colors.white;
                      }),
                      foregroundColor: WidgetStateProperty.all(
                        AppColors.textPrimary,
                      ),
                      overlayColor: WidgetStateProperty.all(Colors.transparent),
                      elevation: WidgetStateProperty.all(0),
                      alignment: Alignment.centerLeft,
                      shape: WidgetStateProperty.all(
                        const RoundedRectangleBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                    ),
                    onPressed: () => _confirmMarkAllAsRead(context, ref),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.mark_chat_read_outlined,
                          size: 18,
                          color: AppColors.textPrimary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.markAsRead,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        // Không kẻ vạch dưới đầu danh sách: như Viber, các vùng tách nhau bằng
        // khoảng trắng chứ không bằng đường kẻ.
      ],
    );
  }

  static const double _chipGap = 8;

  Future<void> _confirmMarkAllAsRead(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          l10n.confirm,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          l10n.confirmMarkAllAsRead,
          style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              l10n.cancelCaps,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            child: Text(
              l10n.markAllAsReadCaps,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final activeTab = ref.read(conversationUiProvider).activeTab;
      await ref
          .read(conversationUiProvider.notifier)
          .markAllAsRead(tab: activeTab);
    }
  }
}

// ignore: unused_element
void _showComingSoon(BuildContext context, String label) {
  final l10n = AppLocalizations.of(context)!;
  AppToast.show(context, l10n.featureComingSoon(label));
}

/// Chip lọc hình viên thuốc ở đầu danh sách (bản máy tính). Đang chọn: nền
/// xanh rất nhạt + viền màu thương hiệu; chưa chọn: nền xám nhạt, không viền.
/// Hàng chip thư mục kiểu Viber. Trạng thái lọc vẫn là [conversationUiProvider]
/// cũ nên chỉ đổi cách chọn, không đổi cách lọc.
List<Widget> _buildFolderChips(
  BuildContext context,
  WidgetRef ref,
  List<UserTag> tags,
) {
  final l10n = AppLocalizations.of(context)!;
  final ui = ref.watch(conversationUiProvider);
  final notifier = ref.read(conversationUiProvider.notifier);
  final isOtherTab = ui.activeTab == ConversationTab.khac;
  const gap = SizedBox(width: ConversationsHeader._chipGap);
  return [
    _FilterChip(
      label: l10n.all,
      selected:
          !isOtherTab && !ui.filterUnread && ui.selectedFilterTags.isEmpty,
      onTap: () {
        notifier.setTab(ConversationTab.uuTien);
        notifier.clearAllFilters();
      },
    ),
    gap,
    _FilterChip(
      label: l10n.unread,
      selected: ui.filterUnread,
      onTap: () => notifier.setFilterUnread(!ui.filterUnread),
    ),
    for (final tag in tags) ...[
      gap,
      _FilterChip(
        label: getLocalizedTagName(context, tag.name),
        selected: ui.selectedFilterTags.contains(tag.id),
        onTap: () => notifier.toggleFilterTag(tag.id),
      ),
    ],
    gap,
    _FilterChip(
      label: l10n.tabOther,
      selected: isOtherTab,
      showUnreadDot: ref.watch(otherUnreadCountProvider) > 0,
      onTap: () => notifier.setTab(
        isOtherTab ? ConversationTab.uuTien : ConversationTab.khac,
      ),
    ),
    gap,
    _AddFolderButton(
      tooltip: l10n.manageTags,
      onTap: () => ManageTagsDialog.show(context),
    ),
  ];
}

/// Nút + tròn cuối hàng chip (Viber: tạo thư mục) — ở đây mở quản lý thẻ.
class _AddFolderButton extends StatelessWidget {
  const _AddFolderButton({required this.tooltip, required this.onTap});

  final String tooltip;
  final VoidCallback onTap;

  static const double _size = 28;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.paneAltBg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: const SizedBox(
            width: _size,
            height: _size,
            child: Icon(AppIcons.add, size: 16, color: AppColors.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.showUnreadDot = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Chấm nhỏ ở góc trên phải khi nhóm này có tin chưa đọc.
  final bool showUnreadDot;

  static const double _height = 28;
  static const double _unreadDotSize = 8;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? AppColors.brandBlue : AppColors.textPrimary;
    final chip = Material(
      color: selected ? AppColors.chipSelectedBg : AppColors.paneAltBg,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.brandBlue : Colors.transparent,
        ),
      ),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: _height,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!showUnreadDot) return chip;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        chip,
        Positioned(
          top: -1,
          right: -1,
          child: Container(
            width: _unreadDotSize,
            height: _unreadDotSize,
            decoration: BoxDecoration(
              color: AppColors.unreadBadge,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.paneBg, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.active,
    required this.onTap,
    this.activeColor,
    this.unreadCount = 0,
    this.showAsDot = false,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color? activeColor;
  final int unreadCount;
  final bool showAsDot;

  @override
  Widget build(BuildContext context) {
    final finalActiveColor = activeColor ?? AppColors.brandBlue;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: unreadCount > 0,
              label: showAsDot
                  ? null
                  : Text(unreadCount > 99 ? '99+' : unreadCount.toString()),
              smallSize: 8,
              backgroundColor: AppColors.unreadRed,
              offset: showAsDot ? const Offset(12, -2) : const Offset(8, -4),
              child: Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? finalActiveColor : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 2,
              width: 28,
              color: active ? finalActiveColor : Colors.transparent,
            ),
          ],
        ),
      ),
    );
  }
}
