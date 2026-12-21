import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../data/auth_repository.dart';
import '../../../data/models/user.dart';
import '../../profile/account_info_modal.dart';
import '../../profile/profile_state.dart';
import '../../profile/settings_dialog.dart';
import '../../profile/change_password_dialog.dart';
// [TẠM ẨN Lịch làm việc & Nhiệm vụ] Bỏ comment cùng _RailIcon bên dưới để hiện lại.
// import '../../work/work_calendar_screen.dart';
import '../my_documents/my_documents_identity.dart';
import '../state/conversation_ui_state.dart';
import '../state/sidebar_tab_state.dart';
import 'avatar_with_presence.dart';
import 'add_conversation_modal.dart';
import '../state/conversations_notifier.dart';
import '../../global_search/global_search_state.dart';
import '../../profile/two_factor/two_factor_settings_dialog.dart';

/// Đầu cột trái kiểu Viber desktop — thay cho thanh dọc bên trái (Viber không
/// có thanh dọc). Hai hàng:
/// 1. ảnh đại diện ▾ (menu tài khoản) · ô tìm kiếm · nút soạn tin;
/// 2. hàng nút tròn chuyển mục: Tin nhắn · Tin đánh dấu · Kho cá nhân · Quản trị.
///
/// Nằm trên cùng cột danh sách ở mọi mục, nên luôn có đường quay về Tin nhắn.
class NavRail extends ConsumerWidget {
  const NavRail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(totalUnreadCountProvider);
    final activeTab = ref.watch(sidebarTabProvider);
    final l10n = AppLocalizations.of(context)!;

    return Container(
      color: AppColors.paneBg,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const _UserAvatarButton(),
              const SizedBox(width: 8),
              Expanded(child: _SearchPill(label: l10n.search)),
              const SizedBox(width: 8),
              const _ComposeButton(),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _SectionButton(
                icon: AppIcons.chatsActive,
                tooltip: l10n.messages,
                active: activeTab == SidebarTab.chat,
                badgeCount: unreadCount,
                onTap: () {
                  ref.read(sidebarTabProvider.notifier).state = SidebarTab.chat;
                  _returnToChatTab(context);
                },
              ),
              _SectionButton(
                icon: AppIcons.bookmarked,
                tooltip: l10n.importantMessages,
                active: activeTab == SidebarTab.bookmarks,
                onTap: () {
                  if (!usesMobileUi(context)) {
                    ref.read(sidebarTabProvider.notifier).state =
                        SidebarTab.bookmarks;
                  } else {
                    context.push('/bookmarks');
                  }
                },
              ),
              _SectionButton(
                icon: MyDocumentsIdentity.icon,
                tooltip: MyDocumentsIdentity.title,
                active: activeTab == SidebarTab.documents,
                onTap: () => openMyDocuments(context, ref),
              ),
              if (ref.watch(isAdminProvider))
                _SectionButton(
                  icon: AppIcons.admin,
                  tooltip: l10n.adminScreenTitle,
                  active: activeTab == SidebarTab.admin,
                  // Không điều hướng: cột nội dung tự đổi sang pane quản lý,
                  // URL giữ nguyên hội thoại đang mở.
                  onTap: () => ref.read(sidebarTabProvider.notifier).state =
                      SidebarTab.admin,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ô tìm kiếm dạng viên thuốc xám ở đầu cột — bấm mở pane tìm kiếm toàn cục
/// (luôn đưa về mục Tin nhắn trước, vì pane tìm kiếm nằm trong mục đó).
class _SearchPill extends ConsumerWidget {
  const _SearchPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Material(
      color: AppColors.paneAltBg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          ref.read(sidebarTabProvider.notifier).state = SidebarTab.chat;
          _returnToChatTab(context);
          ref.read(searchPaneOpenProvider.notifier).state = true;
        },
        child: SizedBox(
          height: 34,
          child: Row(
            children: [
              const SizedBox(width: 12),
              const Icon(
                AppIcons.search,
                size: 18,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nút soạn tin tròn xám (biểu tượng bút trên giấy, màu chính) — mở menu
/// "Thêm bạn / Tạo nhóm" như nút soạn tin mới của Viber.
class _ComposeButton extends ConsumerWidget {
  const _ComposeButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: WidgetStateProperty.all(AppColors.paneBg),
        elevation: WidgetStateProperty.all(8),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(vertical: 6),
        ),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      builder: (context, controller, _) => _RoundIconButton(
        icon: AppIcons.compose,
        tooltip: l10n.addConversation,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
      ),
      menuChildren: [
        _composeItem(
          icon: AppIcons.addContact,
          label: l10n.addFriend,
          onPressed: () async {
            await AddConversationModal.show(context);
            ref.read(conversationsProvider.notifier).triggerBackgroundSync();
          },
        ),
        _composeItem(
          icon: AppIcons.addGroup,
          label: l10n.createGroup,
          onPressed: () => context.push('/rooms/new'),
        ),
      ],
    );
  }

  Widget _composeItem({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return MenuItemButton(
      onPressed: onPressed,
      style: MenuItemButton.styleFrom(
        minimumSize: const Size(200, 36),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      leadingIcon: Icon(icon, size: 18, color: AppColors.textPrimary),
      child: Text(
        label,
        style: const TextStyle(fontSize: 13.5, color: AppColors.textPrimary),
      ),
    );
  }
}

/// Nút tròn 34px nền xám nhạt, biểu tượng màu chính.
class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.paneAltBg,
        shape: const CircleBorder(),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 19, color: AppColors.brandBlue),
          ),
        ),
      ),
    );
  }
}

/// Quay lại tab Tin nhắn mà không làm mất cuộc trò chuyện đang mở.
///
/// Người dùng thường rẽ sang Tin nhắn đánh dấu / Quản lý nhân viên rồi quay
/// về; `go('/conversations')` vô điều kiện sẽ thay route `/chat/:peerId` bằng
/// màn chào mừng, khiến họ phải tự tìm lại hội thoại. Chỉ đưa về danh sách khi
/// URL thật sự chưa trỏ tới hội thoại nào.
void _returnToChatTab(BuildContext context) {
  final path = GoRouter.of(context).state.uri.path;
  if (path.startsWith('/chat/')) return;
  context.go('/conversations');
}

// ignore: unused_element
void _showComingSoon(BuildContext context, String message) {
  AppToast.show(context, message);
}

Future<void> _showLogoutSheet(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context)!;
  final choice = await showDialog<String>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.54),
    builder: (ctx) => AlertDialog(
      title: Text(l10n.logout),
      content: Text(l10n.logoutConfirm),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(null),
          child: Text(l10n.close),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop('logout'),
          style: TextButton.styleFrom(foregroundColor: AppColors.unreadRed),
          child: Text(l10n.logout),
        ),
      ],
    ),
  );
  if (choice == 'logout' && context.mounted) {
    await ref.read(authRepositoryProvider).logout();
    if (context.mounted) context.go('/login');
  }
}

enum _ProfileMenuAction { profile, settings, changePassword, twoFactor, logout }

class _UserAvatarButton extends ConsumerWidget {
  const _UserAvatarButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Feature 015 — Tap mở popup menu quản lý thông tin cá nhân (Zalo-style)
    final meAsync = ref.watch(meProvider);
    final l10n = AppLocalizations.of(context)!;

    return meAsync.when(
      loading: () => _buildAvatarPlaceholder('?'),
      error: (err, stack) => _buildAvatarPlaceholder('?'),
      data: (user) {
        return Tooltip(
          message: l10n.accountInfo,
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: () => _showProfileMenu(context, ref, user),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              height: 34,
              padding: const EdgeInsets.fromLTRB(3, 3, 6, 3),
              decoration: BoxDecoration(
                color: AppColors.paneAltBg,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AvatarWithPresence(
                    displayName: user.displayName,
                    seed: user.id,
                    avatar: user.avatar,
                    size: 28,
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    AppIcons.dropdownFilled,
                    size: 14,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAvatarPlaceholder(String initial) {
    return Container(
      width: 36,
      height: 36,
      decoration: const BoxDecoration(
        color: AppColors.paneAltBg,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    );
  }

  Future<void> _showProfileMenu(
    BuildContext context,
    WidgetRef ref,
    AppUser user,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final RenderBox button = context.findRenderObject()! as RenderBox;
    final RenderBox overlay =
        Navigator.of(
              context,
              rootNavigator: true,
            ).overlay!.context.findRenderObject()!
            as RenderBox;

    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(
          Offset(0, button.size.height + 6),
          ancestor: overlay,
        ),
        button.localToGlobal(
          button.size.bottomRight(Offset.zero),
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );

    final picked = await showMenu<_ProfileMenuAction>(
      context: context,
      useRootNavigator: true,
      position: position,
      color: AppColors.paneBg,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 220),
      items: [
        PopupMenuItem<_ProfileMenuAction>(
          enabled: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4.0),
            child: Text(
              user.displayName,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<_ProfileMenuAction>(
          value: _ProfileMenuAction.profile,
          height: 40,
          child: Row(
            children: [
              const Icon(
                AppIcons.profile,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 12),
              Text(
                l10n.myProfile,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem<_ProfileMenuAction>(
          value: _ProfileMenuAction.settings,
          height: 40,
          child: Row(
            children: [
              const Icon(
                AppIcons.settings,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 12),
              Text(
                l10n.settings,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        // Tài khoản LDAP đổi mật khẩu ở hệ thống của công ty (feature 041).
        if (!user.isLdapAccount)
          PopupMenuItem<_ProfileMenuAction>(
            value: _ProfileMenuAction.changePassword,
            height: 40,
            child: Row(
              children: [
                const Icon(
                  AppIcons.lock,
                  size: 18,
                  color: AppColors.textPrimary,
                ),
                const SizedBox(width: 12),
                Text(
                  l10n.changePassword,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        PopupMenuItem<_ProfileMenuAction>(
          value: _ProfileMenuAction.twoFactor,
          height: 40,
          child: Row(
            children: [
              const Icon(
                AppIcons.verified,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 12),
              Text(
                l10n.twoFactorTitle,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<_ProfileMenuAction>(
          value: _ProfileMenuAction.logout,
          height: 40,
          child: Row(
            children: [
              const Icon(AppIcons.logout, size: 18, color: AppColors.unreadRed),
              const SizedBox(width: 12),
              Text(
                l10n.logout,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.unreadRed,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (picked == null || !context.mounted) return;

    switch (picked) {
      case _ProfileMenuAction.profile:
        await AccountInfoModal.show(context);
        break;
      case _ProfileMenuAction.settings:
        await SettingsDialog.show(context);
        break;
      case _ProfileMenuAction.changePassword:
        await ChangePasswordDialog.show(context);
        break;
      case _ProfileMenuAction.twoFactor:
        await TwoFactorSettingsDialog.show(context);
        break;
      case _ProfileMenuAction.logout:
        await _showLogoutSheet(context, ref);
        break;
    }
  }
}

/// Nút tròn chuyển mục ở hàng thứ hai đầu cột. Đang chọn: tròn đặc màu
/// chính, biểu tượng trắng. Không chọn: tròn xám nhạt, biểu tượng màu chính.
class _SectionButton extends StatelessWidget {
  const _SectionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.badgeCount = 0,
  });

  static const double size = 34;

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: active ? AppColors.brandBlue : AppColors.paneAltBg,
          shape: const CircleBorder(),
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: active ? AppColors.textInverse : AppColors.brandBlue,
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -6,
                      top: -5,
                      child: _UnreadBadge(count: badgeCount),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final label = count > 99 ? '99+' : '$count';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      decoration: BoxDecoration(
        color: AppColors.unreadBadge,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.paneBg, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
      ),
    );
  }
}
