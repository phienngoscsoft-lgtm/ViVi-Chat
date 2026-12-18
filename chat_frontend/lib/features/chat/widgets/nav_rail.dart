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
import '../../profile/two_factor/two_factor_settings_dialog.dart';

/// Rail điều hướng bên trái — cột module, nền trắng như cột trái của Viber.
/// Hiện chỉ "Tin nhắn" hoạt động; các icon còn lại là placeholder mock
/// để giữ đúng cảm giác layout, sẽ kích hoạt khi có feature tương ứng.
class NavRail extends ConsumerWidget {
  const NavRail({super.key});

  static const double width = 64;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch conversations to calculate total unread badge dynamically
    final unreadCount = ref.watch(totalUnreadCountProvider);

    final activeTab = ref.watch(sidebarTabProvider);
    final l10n = AppLocalizations.of(context)!;

    // Top group: avatar + Tin nhắn + Danh bạ.
    final topItems = <Widget>[
      const SizedBox(height: 12),
      const _UserAvatarButton(),
      const SizedBox(height: 8),
      const _Divider(),
      const SizedBox(height: 8),
      _RailIcon(
        icon: activeTab == SidebarTab.chat
            ? AppIcons.chatsActive
            : AppIcons.chats,
        tooltip: l10n.messages,
        active: activeTab == SidebarTab.chat,
        onTap: () {
          ref.read(sidebarTabProvider.notifier).state = SidebarTab.chat;
          _returnToChatTab(context);
        },
        badgeCount: unreadCount,
      ),
      // [TẠM ẨN Danh bạ] Bỏ comment để hiện lại icon Danh bạ trên rail.
      // _RailIcon(
      //   icon: AppIcons.contacts,
      //   tooltip: l10n.contactsComingSoon,
      //   onTap: () => _showComingSoon(context, l10n.contactsComingSoon),
      // ),
    ];
    // Bottom group: bookmarks + folder + settings.
    final bottomItems = <Widget>[
      if (ref.watch(isAdminProvider))
        _RailIcon(
          icon: AppIcons.admin,
          tooltip: AppLocalizations.of(context)!.adminScreenTitle,
          active: activeTab == SidebarTab.admin,
          // Không điều hướng: cột nội dung tự đổi sang pane quản lý, còn URL
          // giữ nguyên hội thoại đang mở để lúc quay lại tab Tin nhắn vẫn thấy
          // đúng cuộc trò chuyện đó.
          onTap: () =>
              ref.read(sidebarTabProvider.notifier).state = SidebarTab.admin,
        ),
      _RailIcon(
        icon: AppIcons.saved,
        tooltip: l10n.importantMessages,
        active: activeTab == SidebarTab.bookmarks,
        onTap: () {
          if (!usesMobileUi(context)) {
            ref.read(sidebarTabProvider.notifier).state = SidebarTab.bookmarks;
          } else {
            context.push('/bookmarks');
          }
        },
      ),
      // Feature 030 — Kho cá nhân thay chỗ "Tủ file (sắp có)": đây chính là
      // thứ placeholder đó hứa hẹn.
      _RailIcon(
        icon: MyDocumentsIdentity.icon,
        tooltip: MyDocumentsIdentity.title,
        active: activeTab == SidebarTab.documents,
        onTap: () => openMyDocuments(context, ref),
      ),
      // [TẠM ẨN Lịch làm việc & Nhiệm vụ] Bỏ comment (kèm import ở đầu file)
      // để hiện lại icon Công việc trên rail.
      // _RailIcon(
      //   icon: AppIcons.work,
      //   tooltip: l10n.workCalendar,
      //   onTap: () => Navigator.of(
      //     context,
      //   ).push(MaterialPageRoute(builder: (_) => const WorkCalendarScreen())),
      // ),
      _RailIcon(
        icon: AppIcons.settings,
        tooltip: l10n.settings,
        onTap: () => SettingsDialog.show(context),
      ),
      const SizedBox(height: 8),
    ];

    return Container(
      width: width,
      color: AppColors.railBg,
      child: SafeArea(
        right: false,
        // Khi viewport đủ cao: Spacer đẩy bottom group xuống đáy (UX Zalo PC).
        // Khi viewport thấp (vd cửa sổ thu nhỏ): SingleChildScrollView cho phép
        // cuộn dọc — IntrinsicHeight + ConstrainedBox(minHeight=viewport) đảm
        // bảo Spacer vẫn hoạt động khi đủ chỗ.
        child: LayoutBuilder(
          builder: (context, viewport) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: viewport.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [...topItems, const Spacer(), ...bottomItems],
                  ),
                ),
              ),
            );
          },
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
            customBorder: const CircleBorder(),
            onTap: () => _showProfileMenu(context, ref, user),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: AppColors.paneAltBg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: AvatarWithPresence(
                displayName: user.displayName,
                seed: user.id,
                avatar: user.avatar,
                size: 36,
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
          Offset(button.size.width + 8, 0),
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

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 32, height: 1, color: AppColors.divider);
  }
}

class _RailIcon extends StatelessWidget {
  const _RailIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final int badgeCount;

  static const double _activeTileSize = 44;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        child: SizedBox(
          width: NavRail.width,
          height: 52,
          child: Center(
            // Mục đang chọn là một ô bo tròn nền nhạt quanh biểu tượng, như nút
            // thư mục đang chọn của Viber — không dùng vạch dọc ở mép.
            child: Container(
              width: _activeTileSize,
              height: _activeTileSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? AppColors.railActiveBg : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    icon,
                    color: active
                        ? AppColors.railIcon
                        : AppColors.railIconMuted,
                    size: 24,
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -6,
                      top: -4,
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
        border: Border.all(color: AppColors.railBg, width: 1.5),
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
