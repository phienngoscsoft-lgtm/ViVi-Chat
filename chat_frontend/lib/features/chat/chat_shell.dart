import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/responsive.dart';
import '../../services/auth_storage.dart';
import '../admin/admin_user_management_pane.dart';
import '../auth/forced_password_change_gate.dart';
import '../bookmarks/bookmarks_sidebar_pane.dart';
import '../license/license_banner.dart';
import '../profile/profile_state.dart';
import 'conversations_screen.dart';
import 'info/conversation_info_panel.dart';
import 'info/conversation_info_state.dart';
import 'info/storage_screen.dart';
import 'search/chat_search_pane.dart';
import 'search/chat_search_state.dart';
import 'state/active_peer_state.dart';
import 'state/sidebar_tab_state.dart';
import 'widgets/chat_panes_layout.dart';
import 'widgets/nav_rail.dart';
import '../auth/two_factor_setup_gate.dart';

/// Shell layout cho khu chat.
///
/// - Điện thoại (Android/iOS < 900px): một pane full màn, không nav rail;
///   panel thông tin mở route `/chat/:peerId/info` (xem router.dart).
/// - Còn lại: [ChatPanesLayout] sắp nav rail + danh sách + chat + panel theo
///   `paneLayoutOf`. Trên máy tính cửa sổ hẹp chỉ giảm số cột, không bao giờ
///   thành giao diện điện thoại; panel thiếu chỗ thì thành ngăn kéo phủ.
class ChatShell extends ConsumerWidget {
  const ChatShell({
    super.key,
    required this.child,
    required this.atConversationsRoot,
  });

  /// Widget của route con hiện tại (ChatScreen hoặc WelcomePane stub).
  final Widget child;

  /// `true` khi URL hiện tại là `/conversations` (chưa chọn peer).
  /// Quyết định pane nào hiển thị ở chế độ hẹp.
  final bool atConversationsRoot;

  Widget _buildSidebar(SidebarTab tab) {
    switch (tab) {
      case SidebarTab.bookmarks:
        return const BookmarksSidebarPane();
      case SidebarTab.admin:
        return const AdminUserManagementPane();
      case SidebarTab.documents:
      case SidebarTab.chat:
        return const ConversationsScreen();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Người vừa được admin đặt lại mật khẩu bị giữ ở màn đổi mật khẩu: mọi API
    // khác đằng nào cũng bị backend từ chối, hiện app ra chỉ gây bối rối.
    return ForcedPasswordChangeGate(
      // Feature 043: công ty bắt buộc 2FA mà người này chưa bật.
      child: TwoFactorSetupGate(child: _buildShell(context, ref)),
    );
  }

  Widget _buildShell(BuildContext context, WidgetRef ref) {
    final paneLayout = paneLayoutOf(context);
    if (paneLayout == PaneLayout.mobile) {
      // Điện thoại: 1 pane, không nav rail; panel thông tin là route riêng.
      return _withLicenseBanner(child);
    }
    final activePeer = ref.watch(activePeerStateProvider);

    // Tab admin chỉ hợp lệ với admin. State `sidebarTabProvider` là global và
    // sống qua các phiên đăng nhập, nên phải chặn ở đây: nếu admin đăng xuất
    // rồi user thường đăng nhập, tab admin sót lại KHÔNG được render pane admin.
    final rawTab = ref.watch(sidebarTabProvider);
    final currentTab =
        (rawTab == SidebarTab.admin && !ref.watch(isAdminProvider))
        ? SidebarTab.chat
        : rawTab;
    final isAdminTab = currentTab == SidebarTab.admin;

    return Scaffold(
      body: _withLicenseBanner(
        ChatPanesLayout(
          paneLayout: paneLayout,
          navRail: const NavRail(),
          sidebar: isAdminTab ? null : _buildSidebar(currentTab),
          content: isAdminTab ? const AdminUserManagementPane() : child,
          sidePanel: isAdminTab || atConversationsRoot || activePeer == null
              ? null
              : _openSidePanel(context, ref, activePeer),
          showSidebarInSinglePane: atConversationsRoot,
          onDismissSidePanel: () => closeSidePanels(ref),
        ),
      ),
    );
  }

  /// Nội dung panel đang mở, hoặc `null`. Tìm kiếm thắng nếu cả hai cùng bật
  /// (race) — ChatHeader vốn giữ hai panel loại trừ nhau (UX Zalo, feature 018).
  Widget? _openSidePanel(
    BuildContext context,
    WidgetRef ref,
    ActivePeer activePeer,
  ) {
    if (!sidePanelLivesInShell(context)) return null;
    // Tìm trong chat giờ là thanh ngay dưới đầu khung (kiểu Viber), không
    // chiếm cột bên phải nữa.
    if (ref.watch(infoPanelOpenProvider)) {
      return _InfoPaneContent(activePeer: activePeer);
    }
    return null;
  }

  /// Dải cảnh báo bản quyền nằm trên cùng, chung cho mọi layout. Banner tự ẩn
  /// khi license còn hạn nên không chiếm chỗ ở trạng thái bình thường.
  Widget _withLicenseBanner(Widget content) {
    return Column(
      children: [
        const LicenseBanner(),
        Expanded(child: content),
      ],
    );
  }
}

/// Cột 4 có 2 view: "Thông tin hội thoại" và "Kho lưu trữ".
/// Chuyển đổi qua [infoPanelViewProvider] — nút "Xem tất cả" trong panel
/// info chuyển view sang storage, nút back trong storage panel chuyển về info.
class _InfoPaneContent extends ConsumerWidget {
  const _InfoPaneContent({required this.activePeer});

  final ActivePeer activePeer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(infoPanelViewProvider);
    final child = switch (view) {
      InfoPanelView.info => ConversationInfoPanel(
        key: ValueKey('info_${activePeer.conversationId}_${activePeer.peerId}'),
        conversationId: activePeer.conversationId,
        peerId: activePeer.peerId,
        showCloseButton: true,
      ),
      InfoPanelView.storageMedia => StoragePanel(
        key: ValueKey('storage_media_${activePeer.conversationId}'),
        conversationId: activePeer.conversationId,
        peerId: activePeer.peerId,
        initialTab: StorageTab.media,
      ),
      InfoPanelView.storageFiles => StoragePanel(
        key: ValueKey('storage_files_${activePeer.conversationId}'),
        conversationId: activePeer.conversationId,
        peerId: activePeer.peerId,
        initialTab: StorageTab.files,
      ),
      InfoPanelView.storageLinks => StoragePanel(
        key: ValueKey('storage_links_${activePeer.conversationId}'),
        conversationId: activePeer.conversationId,
        peerId: activePeer.peerId,
        initialTab: StorageTab.links,
      ),
    };
    // AnimatedSwitcher cho mouse tracker (web) có 1 frame transition giữa
    // các view → MouseRegion của widget cũ được unmount sạch trước khi
    // widget mới mount, tránh assertion `mouse_tracker.dart:199` do
    // remount trong khi cursor đang hover.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 1),
      child: child,
    );
  }
}

/// Wrapper resolve myUserId từ auth_storage để truyền vào ChatSearchPane.
/// Tách thành ConsumerWidget để FutureBuilder không re-fetch mỗi rebuild
/// ChatShell.
class _SearchPaneHost extends ConsumerWidget {
  const _SearchPaneHost({required this.activePeer});

  final ActivePeer activePeer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myId = ref.watch(myUserIdProvider).valueOrNull ?? '';
    return ChatSearchPane(
      conversationId: activePeer.conversationId,
      peerId: activePeer.peerId,
      myUserId: myId,
    );
  }
}
