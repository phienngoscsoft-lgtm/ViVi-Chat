import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../l10n/app_localizations.dart';

import '../../core/layout/responsive.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../data/conversation_repository.dart';
import 'state/conversations_notifier.dart';
import '../../data/models/avatar.dart';
import '../../data/models/conversation_summary.dart';
import 'chat_open_args.dart';
import '../../services/auth_storage.dart';
import '../connection/connection_status_banner.dart';
import '../global_search/global_search_pane.dart';
import '../global_search/global_search_state.dart';
import 'state/conversation_ui_state.dart';
import 'state/conversations_typing_notifier.dart';
import 'state/active_peer_state.dart';
import 'widgets/conversation_tile.dart';
import 'widgets/conversations_header.dart';
import 'widgets/add_conversation_modal.dart';
import '../profile/profile_state.dart';
import '../profile/account_info_modal.dart';
import '../profile/settings_dialog.dart';
import '../profile/change_password_dialog.dart';
// [TẠM ẨN Lịch làm việc & Nhiệm vụ] Bỏ comment cùng _buildMeItem bên dưới để hiện lại.
// import '../work/work_calendar_screen.dart';
import '../../data/auth_repository.dart';
import 'my_documents/my_documents_identity.dart';
import 'state/sidebar_tab_state.dart';
import 'widgets/avatar_with_presence.dart';
import '../../core/errors/user_facing_error.dart';
import '../profile/two_factor/two_factor_settings_dialog.dart';

class ConversationsScreen extends ConsumerStatefulWidget {
  const ConversationsScreen({super.key});

  @override
  ConsumerState<ConversationsScreen> createState() =>
      _ConversationsScreenState();
}

class _ConversationsScreenState extends ConsumerState<ConversationsScreen> {
  int _currentMobileTab = 0;

  /// Kích thước avatar trong bong bóng tin nhắn (khớp `_avatarSize` ở
  /// message_bubble). Dùng để precache đúng URL mà bong bóng sẽ yêu cầu — mọi
  /// size ≤ 96 px đều map về `mediumUrl` nên list/header/bubble chung một ảnh.
  static const double _bubbleAvatarSize = 28;

  @override
  Widget build(BuildContext context) {
    final searchOpen = ref.watch(searchPaneOpenProvider);
    final wide = !usesMobileUi(context);
    final showBottomNav = !wide && !searchOpen;
    final l10n = AppLocalizations.of(context)!;

    final unreadCount = ref.watch(totalUnreadCountProvider);

    Widget body;
    if (searchOpen) {
      body = _buildSearchPane(ref);
    } else if (wide) {
      body = _buildConversationsBody(context, ref);
    } else {
      body = switch (_currentMobileTab) {
        0 => _buildConversationsBody(context, ref),
        // [TẠM ẨN Danh bạ] Tab Danh bạ đã ẩn khỏi bottom nav bên dưới; các tab
        // sau dời index lên 1 (Khám phá 2→1, Nhật ký 3→2, Cá nhân 4→3). Bỏ
        // comment cả đây lẫn BottomNavigationBarItem tương ứng để bật lại.
        // 1 => _MockContactsScreen(
        //   onBackToMessages: () => setState(() => _currentMobileTab = 0),
        // ),
        1 => _MockDiscoveryScreen(
          onBackToMessages: () => setState(() => _currentMobileTab = 0),
        ),
        2 => _MockNewsfeedScreen(
          onBackToMessages: () => setState(() => _currentMobileTab = 0),
        ),
        3 => const _MockMeScreen(),
        _ => _buildConversationsBody(context, ref),
      };
    }

    // Đầu danh sách nền trắng (kiểu Viber) nên biểu tượng thanh trạng thái
    // luôn tối.
    const systemOverlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlayStyle,
      child: Scaffold(
        backgroundColor: AppColors.paneBg,
        body: wide || searchOpen ? SafeArea(child: body) : body,
        // Kiểu Viber: thanh tab trắng phẳng, vạch mảnh phía trên thay bóng đổ,
        // biểu tượng nét mảnh — tab đang chọn tô đặc màu chính.
        bottomNavigationBar: showBottomNav
            ? DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppColors.divider, width: 1),
                  ),
                ),
                child: BottomNavigationBar(
                  currentIndex: _currentMobileTab,
                  onTap: (index) {
                    setState(() {
                      _currentMobileTab = index;
                    });
                  },
                  type: BottomNavigationBarType.fixed,
                  selectedItemColor: AppColors.brandBlue,
                  unselectedItemColor: AppColors.textSecondary,
                  selectedFontSize: 11,
                  unselectedFontSize: 11,
                  iconSize: 26,
                  backgroundColor: AppColors.paneBg,
                  elevation: 0,
                  items: [
                    BottomNavigationBarItem(
                      icon: Badge(
                        label: Text('$unreadCount'),
                        isLabelVisible: unreadCount > 0,
                        backgroundColor: AppColors.unreadBadge,
                        child: const Icon(AppIcons.chats),
                      ),
                      activeIcon: Badge(
                        label: Text('$unreadCount'),
                        isLabelVisible: unreadCount > 0,
                        backgroundColor: AppColors.unreadBadge,
                        child: const Icon(AppIcons.chatsActive),
                      ),
                      label: l10n.messages,
                    ),
                    // [TẠM ẨN Danh bạ] Bỏ comment để hiện lại tab Danh bạ (nhớ
                    // khôi phục cả nhánh `case 1 => _MockContactsScreen` và dời
                    // lại index các tab trong switch ở trên).
                    // BottomNavigationBarItem(
                    //   icon: const Icon(Icons.contacts_outlined),
                    //   activeIcon: const Icon(Icons.contacts),
                    //   label: l10n.contacts,
                    // ),
                    BottomNavigationBarItem(
                      icon: const Icon(AppIcons.discover),
                      activeIcon: const Icon(AppIcons.discoverActive),
                      label: l10n.discover,
                    ),
                    BottomNavigationBarItem(
                      icon: const Icon(AppIcons.diary),
                      activeIcon: const Icon(AppIcons.diaryActive),
                      label: l10n.diary,
                    ),
                    BottomNavigationBarItem(
                      icon: const Icon(AppIcons.profile),
                      activeIcon: const Icon(AppIcons.profileActive),
                      label: l10n.personal,
                    ),
                  ],
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildSearchPane(WidgetRef ref) {
    return GlobalSearchPane(
      onClose: () => ref.read(searchPaneOpenProvider.notifier).state = false,
    );
  }

  Widget _buildConversationsBody(BuildContext context, WidgetRef ref) {
    final convs = ref.watch(conversationsProvider);
    final ui = ref.watch(conversationUiProvider);
    final myIdAsync = ref.watch(myUserIdProvider);

    return Column(
      children: [
        ConversationsHeader(
          onSearchTap: _openSearch,
          onAddFriend: () => _openAddFriend(context),
          onCreateGroup: () => context.push('/rooms/new'),
        ),
        // Đặt ngay dưới tiêu đề: đây là màn đầu tiên người dùng nhìn khi thấy
        // ứng dụng "đứng im", nên lý do phải xuất hiện ở đúng chỗ đó.
        const ConnectionStatusBanner(),
        Expanded(
          child: convs.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _ErrorView(
              error: e,
              onRetry: () => ref.invalidate(conversationsProvider),
            ),
            data: (items) {
              final visible = _filterAndSort(items, ui);
              if (visible.isEmpty) {
                return _EmptyState(
                  tab: ui.activeTab,
                  onFindFriend: () => _openAddFriend(context),
                );
              }
              return _ConversationsList(
                items: visible,
                ui: ui,
                myId: myIdAsync.valueOrNull,
                onTap: (c) {
                  final storeId = ref
                      .read(myDocumentsStoreIdProvider)
                      .valueOrNull;
                  final peerId = c.isRoom ? c.conversationId : c.chatKey;
                  if (c.isSelf || (storeId != null && peerId == storeId)) {
                    ref.read(sidebarTabProvider.notifier).state =
                        SidebarTab.documents;
                  } else {
                    ref.read(sidebarTabProvider.notifier).state =
                        SidebarTab.chat;
                  }
                  _openChat(
                    context,
                    peerId,
                    c.isRoom
                        ? (c.name ?? AppLocalizations.of(context)!.groupChat)
                        : (c.peer?.displayName ?? ''),
                    c.avatar,
                  );
                },
                selectedPeerId: _currentPeerId(context),
              );
            },
          ),
        ),
      ],
    );
  }

  String? _currentPeerId(BuildContext context) {
    final state = GoRouterState.of(context);
    if (state.matchedLocation.startsWith('/chat/')) {
      return state.pathParameters['peerId'];
    }
    return null;
  }

  void _openSearch() {
    ref.read(searchPaneOpenProvider.notifier).state = true;
  }

  Future<void> _openAddFriend(BuildContext context) async {
    await AddConversationModal.show(context);
    ref.read(conversationsProvider.notifier).triggerBackgroundSync();
  }

  void _openChat(
    BuildContext context,
    String peerId,
    String displayName,
    Avatar? avatar,
  ) {
    // Nạp sẵn ảnh avatar vào ImageCache (RAM) NGAY khi bấm, TRƯỚC khi mở
    // ChatScreen. Nhờ vậy khi bong bóng dựng lên, `CachedNetworkImageProvider`
    // cùng URL đã có completer sẵn trong bộ nhớ → hiển thị đồng bộ
    // (wasSynchronouslyLoaded = true), không còn "chữ cái → fade → ảnh".
    // Fire-and-forget: đã cache thì gần như tức thì; chưa cache thì tải nền,
    // không chặn việc mở chat.
    if (avatar != null) {
      precacheImage(
        CachedNetworkImageProvider(avatar.urlForSize(_bubbleAvatarSize)),
        context,
      );
    }
    // `go` thay vì `push` để ở chế độ wide, list bên trái không bị unmount
    // mỗi lần đổi peer. Ở chế độ hẹp `go` cũng hoạt động đúng vì có history.
    // `extra` truyền tên + avatar để ChatScreen hiện sẵn header ngay frame đầu.
    final args = ChatOpenArgs(displayName: displayName, avatar: avatar);
    if (!usesMobileUi(context)) {
      context.go('/chat/$peerId', extra: args);
    } else {
      context.push('/chat/$peerId', extra: args);
    }
  }
}

List<ConversationSummary> _filterAndSort(
  List<ConversationSummary> items,
  ConversationUiState ui,
) {
  // "Ưu tiên" hiện tại = tất cả; "Khác" chưa có OA → empty. Khi backend
  // gắn cờ OA trên `peer`, đổi filter ở đây mà không động phần UI khác.
  final filtered = items.where((item) {
    // 1. Loại bỏ các cuộc trò chuyện bị xóa/ẩn locally
    if (ui.hiddenConversations.contains(item.conversationId) ||
        (item.peer != null && ui.hiddenConversations.contains(item.peer!.id))) {
      return false;
    }

    // 2. Lọc theo trạng thái Chưa đọc
    if (ui.filterUnread) {
      final chatId = item.conversationId;
      final peerId = item.peer?.id;
      final unread =
          ui.unreadOverride[chatId] ??
          (peerId != null ? ui.unreadOverride[peerId] : null) ??
          item.unreadCount;
      if (unread == 0) {
        return false;
      }
    }

    // 3. Lọc theo thẻ phân loại hoạt động (hỗ trợ chọn nhiều thẻ)
    if (ui.selectedFilterTags.isNotEmpty) {
      final chatTag = item.assignedTagId;
      if (chatTag == null || !ui.selectedFilterTags.contains(chatTag)) {
        return false;
      }
    }

    final belongsToKhac = isConversationInKhac(item, ui);

    if (ui.activeTab == ConversationTab.uuTien) {
      return !belongsToKhac;
    } else {
      return belongsToKhac;
    }
  }).toList();

  // Feature 013 — sort theo server isPinned (per-user). Backend
  // đã sort sẵn (pinned_at DESC NULLS LAST, last_message_at DESC) nên ở đây
  // chỉ cần giữ thứ tự khi không có override.
  final sorted = [...filtered]
    ..sort((a, b) {
      final ap = a.isPinned;
      final bp = b.isPinned;
      if (ap != bp) return ap ? -1 : 1;
      return b.lastMessage.ts.compareTo(a.lastMessage.ts);
    });
  return sorted;
}

class _ConversationsList extends ConsumerWidget {
  const _ConversationsList({
    required this.items,
    required this.ui,
    required this.myId,
    required this.onTap,
    required this.selectedPeerId,
  });

  final List<ConversationSummary> items;
  final ConversationUiState ui;

  /// Cần để compute `dmKey` (sort 2 userId rồi nối) — match với key mà
  /// backend đặt trong payload `system:<myId>` event.
  final String? myId;
  final void Function(ConversationSummary) onTap;
  final String? selectedPeerId;

  /// Cùng quy ước với backend `ChannelNames.dmKey`: sort 2 userId lex,
  /// nối bằng `_`.
  String _dmKeyOf(String peerId) {
    final me = myId ?? '';
    return me.compareTo(peerId) <= 0 ? '${me}_$peerId' : '${peerId}_$me';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch typing state để re-build khi map đổi.
    final typingState = ref.watch(conversationsTypingProvider);

    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: items.length,
      itemBuilder: (context, i) {
        final raw = items[i];
        // Feature 014 — `chatId` = peer.id (DM) hoặc conversationId (ROOM).
        // Reuse cho route /chat/:peerId, dmKey + unread override, pin set,
        // selected highlight, và tra typing (DM theo dmKey, ROOM theo id).
        final chatId = raw.peer?.id ?? raw.conversationId;
        final unread = ui.unreadOverride[chatId] ?? raw.unreadCount;
        final c = raw.copyWith(unreadCount: unread);
        // Khóa tra typing: ROOM dùng conversationId, DM dùng dmKey (cặp user).
        final typingKey = c.isRoom
            ? c.conversationId
            : (myId == null ? null : _dmKeyOf(chatId));
        final typingUser = typingKey == null
            ? null
            : typingState.userTypingIn(typingKey);

        final isMoved =
            c.isMovedToKhac ||
            ui.movedToKhac.contains(c.conversationId) ||
            (c.peer != null && ui.movedToKhac.contains(c.peer!.id));

        final assignedTagId = c.assignedTagId;

        return ConversationTile(
          conversation: c,
          pinned: c.isPinned,
          selected: selectedPeerId == chatId,
          isTyping: typingUser != null,
          isMovedToKhac: isMoved,
          assignedTagId: assignedTagId,
          hasUnreadMention: ui.hasUnreadMention[chatId] ?? false,
          onAssignTag: (tag) => ref
              .read(conversationUiProvider.notifier)
              .assignTag(c.conversationId, tag),
          onTap: () {
            // Chụp số tin chưa đọc TRƯỚC khi markRead xoá badge, để ChatScreen
            // biết vị trí cần cuộn tới (tin chưa đọc đầu tiên). Ghi bằng cả
            // peerId lẫn conversationId để ChatScreen tra theo widget.peerId dù
            // là DM (u_) hay ROOM (c_).
            if (unread > 0) {
              ref.read(pendingUnreadSnapshotProvider.notifier).state = {
                ...ref.read(pendingUnreadSnapshotProvider),
                chatId: unread,
                c.conversationId: unread,
              };
            }
            ref.read(conversationUiProvider.notifier).markRead(chatId);
            onTap(c);
          },
          onTogglePin: () => ref
              .read(conversationUiProvider.notifier)
              .togglePin(c.conversationId, c.isPinned),
          onMarkRead: () =>
              ref.read(conversationUiProvider.notifier).markRead(chatId),
          onMarkUnread: () =>
              ref.read(conversationUiProvider.notifier).markUnread(chatId),
          onToggleMoveToKhac: () => ref
              .read(conversationUiProvider.notifier)
              .toggleMoveToKhac(chatId, !isMoved),
          onMute: (duration) => ref
              .read(conversationUiProvider.notifier)
              .muteConversation(c.conversationId, duration),
          // Ẩn chỉ có hiệu lực trên máy này (lưu vào SharedPreferences) — khác
          // hẳn Xóa bên dưới, vốn đồng bộ server và gỡ trên mọi thiết bị.
          onHide: () => ref
              .read(conversationUiProvider.notifier)
              .hideConversationLocally(chatId),
          onDelete: () async {
            final activePeer = ref.read(activePeerStateProvider);
            final isCurrentlyOpen =
                activePeer?.conversationId == c.conversationId;
            if (isCurrentlyOpen) {
              if (context.mounted) {
                context.go('/conversations');
              }
            }

            // Xóa hội thoại ở phía user: gỡ khỏi danh sách ngay rồi gọi server.
            // Thiết bị khác đồng bộ qua realtime conversation.deleted.
            ref
                .read(conversationsProvider.notifier)
                .removeConversationInMemory(c.conversationId);
            try {
              await ref
                  .read(conversationRepositoryProvider)
                  .deleteConversation(
                    conversationId: c.conversationId,
                    chatCacheId: chatId,
                  );
            } catch (_) {
              // Lỗi mạng: nền sync sau sẽ khôi phục hội thoại vào danh sách.
            }
          },
          onClearHistory: () async {
            // Xóa lịch sử phía user: gọi server + xóa cache tin nhắn, reset
            // preview trong danh sách. Các thiết bị khác cập nhật qua realtime.
            ref
                .read(conversationsProvider.notifier)
                .clearHistoryInMemory(c.conversationId);
            try {
              await ref
                  .read(conversationRepositoryProvider)
                  .clearConversationHistory(
                    conversationId: c.conversationId,
                    chatCacheId: chatId,
                  );
            } catch (_) {
              // Lỗi mạng: nền sync sau sẽ khôi phục trạng thái đúng.
            }
          },
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.tab, required this.onFindFriend});

  final ConversationTab tab;
  final VoidCallback onFindFriend;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOther = tab == ConversationTab.khac;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isOther ? Icons.inbox_outlined : Icons.forum_outlined,
              size: 64,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 16),
            Text(
              isOther ? l10n.emptyOtherConversations : l10n.emptyConversations,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
            if (!isOther) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onFindFriend,
                icon: const Icon(Icons.person_search, size: 18),
                label: Text(l10n.addConversation),
              ),
            ],
          ],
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
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              l10n.errLoadConversations(friendlyErrorMessage(error)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onRetry, child: Text(l10n.retry)),
          ],
        ),
      ),
    );
  }
}

// [TẠM ẨN Danh bạ] Màn Danh bạ đang tạm ẩn khỏi bottom nav — giữ lại để bật
// lại sau. `ignore: unused_element` để tránh warning khi chưa được tham chiếu.
// ignore: unused_element
class _MockContactsScreen extends StatelessWidget {
  const _MockContactsScreen({required this.onBackToMessages});

  final VoidCallback onBackToMessages;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _ComingSoonOverlay(
      featureName: l10n.contacts,
      icon: Icons.contacts_outlined,
      onClose: onBackToMessages,
      child: Column(
        children: [
          Container(
            color: AppColors.brandBlue,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: Colors.white70),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.mockContactsSearchHint,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.person_add_alt_1_outlined,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _buildActionTile(
                  Icons.person_add_alt_1,
                  Colors.blue,
                  l10n.mockContactsFriendRequests,
                ),
                _buildActionTile(
                  Icons.contacts,
                  Colors.orange,
                  l10n.mockContactsDeviceContacts,
                ),
                _buildActionTile(
                  Icons.group,
                  Colors.green,
                  l10n.mockContactsGroups,
                ),
                _buildActionTile(
                  Icons.campaign,
                  Colors.purple,
                  l10n.mockContactsOfficialAccount,
                ),
                const Divider(height: 1, color: AppColors.divider),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    l10n.mockContactsFriendList,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                _buildContactTile('Bố', l10n.mockContactsOnlineAgo(5), 'B'),
                _buildContactTile('Khang Dân', l10n.mockContactsActiveNow, 'K'),
                _buildContactTile('Mẹ', l10n.mockContactsActiveNow, 'M'),
                _buildContactTile(
                  'Bùi Văn Khánh',
                  l10n.mockContactsActiveNow,
                  'B',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile(IconData icon, Color color, String title) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 14,
          color: AppColors.textPrimary,
        ),
      ),
      trailing: const Icon(
        Icons.chevron_right,
        size: 18,
        color: AppColors.textSecondary,
      ),
      onTap: () {},
    );
  }

  Widget _buildContactTile(String name, String status, String initial) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: AppColors.brandBlueSoft,
        child: Text(
          initial,
          style: const TextStyle(
            color: AppColors.brandBlue,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      title: Text(
        name,
        style: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 14,
          color: AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        status,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      trailing: const Icon(
        Icons.phone_outlined,
        size: 18,
        color: AppColors.brandBlue,
      ),
    );
  }
}

class _MockDiscoveryScreen extends StatelessWidget {
  const _MockDiscoveryScreen({required this.onBackToMessages});

  final VoidCallback onBackToMessages;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _ComingSoonOverlay(
      featureName: l10n.discover,
      icon: Icons.explore_outlined,
      onClose: onBackToMessages,
      child: Column(
        children: [
          Container(
            color: AppColors.brandBlue,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: Colors.white70),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.mockDiscoverySearchHint,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  height: 140,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF00C6FF), Color(0xFF0072FF)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        l10n.mockDiscoveryMiniApps,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.mockDiscoveryMiniAppsDesc,
                        style: const TextStyle(
                          color: Color(0xE6FFFFFF),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  l10n.mockDiscoveryPopularServices,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 16),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 4,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 0.85,
                  children: [
                    _buildGridItem(
                      Icons.account_balance_wallet,
                      Colors.teal,
                      l10n.mockDiscoveryWallet,
                    ),
                    _buildGridItem(
                      Icons.gamepad,
                      Colors.orange,
                      l10n.mockDiscoveryEntertainment,
                    ),
                    _buildGridItem(
                      Icons.card_giftcard,
                      Colors.red,
                      l10n.mockDiscoveryGifts,
                    ),
                    _buildGridItem(
                      Icons.menu_book,
                      Colors.blue,
                      l10n.mockDiscoveryEducation,
                    ),
                    _buildGridItem(
                      Icons.flight,
                      Colors.indigo,
                      l10n.mockDiscoveryFlightTickets,
                    ),
                    _buildGridItem(
                      Icons.shopping_bag,
                      Colors.pink,
                      l10n.mockDiscoveryShopping,
                    ),
                    _buildGridItem(
                      Icons.gavel,
                      Colors.brown,
                      l10n.mockDiscoveryPublicServices,
                    ),
                    _buildGridItem(
                      Icons.favorite,
                      Colors.purple,
                      l10n.mockDiscoveryHealth,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGridItem(IconData icon, Color color, String label) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _MockNewsfeedScreen extends StatelessWidget {
  const _MockNewsfeedScreen({required this.onBackToMessages});

  final VoidCallback onBackToMessages;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _ComingSoonOverlay(
      featureName: l10n.diary,
      icon: Icons.history_toggle_off,
      onClose: onBackToMessages,
      child: Column(
        children: [
          Container(
            color: AppColors.brandBlue,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.diary,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Icon(Icons.post_add, color: Colors.white),
                    const SizedBox(width: 16),
                    const Icon(Icons.notifications_none, color: Colors.white),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: AppColors.brandBlue,
                        child: Icon(Icons.person, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.hover,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            l10n.mockNewsfeedStatusHint,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(
                  height: 8,
                  thickness: 8,
                  color: AppColors.divider,
                ),
                _buildFeedPost(
                  context,
                  'Khang Dân',
                  l10n.mockNewsfeedOneHourAgo,
                  l10n.mockNewsfeedPost1,
                  'https://picsum.photos/600/400?random=1',
                ),
                const Divider(
                  height: 8,
                  thickness: 8,
                  color: AppColors.divider,
                ),
                _buildFeedPost(
                  context,
                  'Bùi Văn Khánh',
                  l10n.mockNewsfeedFiveHoursAgo,
                  l10n.mockNewsfeedPost2,
                  'https://picsum.photos/600/400?random=2',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedPost(
    BuildContext context,
    String author,
    String time,
    String content,
    String imageUrl,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.brandBlueSoft,
                child: Text(
                  author[0],
                  style: const TextStyle(
                    color: AppColors.brandBlue,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    author,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    time,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            content,
            style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              imageUrl,
              height: 200,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                height: 150,
                color: Colors.grey.shade200,
                child: const Icon(Icons.image, color: Colors.grey),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.favorite_border,
                size: 20,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                l10n.mockNewsfeedLike,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 24),
              const Icon(
                Icons.chat_bubble_outline,
                size: 20,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                l10n.mockNewsfeedComment,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MockMeScreen extends ConsumerWidget {
  const _MockMeScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meAsync = ref.watch(meProvider);
    final l10n = AppLocalizations.of(context)!;

    return meAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text(l10n.loadingPersonalInfo)),
      data: (user) {
        return Column(
          children: [
            Container(
              color: AppColors.brandBlue,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.personal,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.settings, color: Colors.white),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => SettingsDialog.show(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  InkWell(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    onTap: () => AccountInfoModal.show(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 20,
                      ),
                      color: Colors.white,
                      child: Row(
                        children: [
                          AvatarWithPresence(
                            displayName: user.displayName,
                            seed: user.id,
                            avatar: user.avatar,
                            size: 50,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.displayName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  l10n.viewProfile,
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: AppColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(
                    height: 8,
                    thickness: 8,
                    color: AppColors.divider,
                  ),
                  _buildMeItem(
                    Icons.badge_outlined,
                    Colors.blue,
                    l10n.hrInfo,
                    l10n.hrInfoDesc,
                    onTap: () => AccountInfoModal.show(context),
                  ),
                  _buildMeItem(
                    MyDocumentsIdentity.icon,
                    MyDocumentsIdentity.accent,
                    l10n.personalDrive,
                    l10n.personalDriveDesc,
                    onTap: () => openMyDocuments(context, ref),
                  ),
                  // [TẠM ẨN Lịch làm việc & Nhiệm vụ] Bỏ comment (kèm import ở
                  // đầu file) để hiện lại mục Công việc trong tab "Tôi".
                  // _buildMeItem(
                  //   Icons.calendar_today_outlined,
                  //   Colors.deepPurple,
                  //   l10n.workCalendar,
                  //   l10n.workCalendarDesc,
                  //   onTap: () => Navigator.of(context).push(
                  //     MaterialPageRoute(
                  //       builder: (_) => const WorkCalendarScreen(),
                  //     ),
                  //   ),
                  // ),
                  const Divider(
                    height: 8,
                    thickness: 8,
                    color: AppColors.divider,
                  ),
                  // Tài khoản LDAP đổi mật khẩu ở hệ thống của công ty (feature 041).
                  if (!user.isLdapAccount)
                    _buildMeItem(
                      Icons.security_outlined,
                      Colors.green,
                      l10n.accountSecurity,
                      l10n.accountSecurityDesc,
                      onTap: () => ChangePasswordDialog.show(context),
                    ),
                  _buildMeItem(
                    Icons.verified_user_outlined,
                    Colors.teal,
                    l10n.twoFactorTitle,
                    l10n.twoFactorDescription,
                    onTap: () => TwoFactorSettingsDialog.show(context),
                  ),
                  _buildMeItem(
                    Icons.settings_outlined,
                    Colors.grey,
                    l10n.settings,
                    l10n.systemSettingsDesc,
                    onTap: () => SettingsDialog.show(context),
                  ),
                  const Divider(
                    height: 8,
                    thickness: 8,
                    color: AppColors.divider,
                  ),
                  ListTile(
                    leading: const Icon(Icons.logout, color: Colors.red),
                    title: Text(
                      l10n.logout,
                      style: const TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    onTap: () async {
                      final confirmed = await showDialog<String>(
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
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.unreadRed,
                              ),
                              child: Text(l10n.logout),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == 'logout' && context.mounted) {
                        await ref.read(authRepositoryProvider).logout();
                        if (context.mounted) context.go('/login');
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMeItem(
    IconData icon,
    Color color,
    String title,
    String subtitle, {
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 14,
          color: AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      trailing: const Icon(
        Icons.chevron_right,
        size: 18,
        color: AppColors.textSecondary,
      ),
      onTap: onTap ?? () {},
    );
  }
}

class _ComingSoonOverlay extends StatelessWidget {
  final Widget child;
  final String featureName;
  final IconData icon;
  final VoidCallback onClose;

  const _ComingSoonOverlay({
    required this.child,
    required this.featureName,
    required this.icon,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
              child: Container(
                color: Colors.black.withValues(alpha: 0.3),
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 320),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 15,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.brandBlueSoft,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            icon,
                            color: AppColors.brandBlue,
                            size: 36,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          l10n.comingSoonFeatureTitle(featureName),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l10n.comingSoonFeatureDesc,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: onClose,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.brandBlue,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: Text(
                              l10n.comingSoonBackToMessages,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
