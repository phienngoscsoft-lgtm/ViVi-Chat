import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../call/start_call_action.dart';
import '../../profile/peer_profile_dialog.dart';
import '../../profile/widgets/viewable_profile_image.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import 'invite_group_modal.dart';
import '../state/conversations_notifier.dart';
import '../state/tags_notifier.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/conversation_summary.dart';
import '../info/conversation_info_state.dart';
import '../room/room_state.dart';
import '../search/chat_search_state.dart';
import 'avatar_with_presence.dart';
import 'conversation_tile.dart';
import '../../../l10n/app_localizations.dart';

/// Header pane phải khi đang ở trong một cuộc trò chuyện.
/// Style theo Zalo PC: avatar + tên + dòng trạng thái + 4 action icon
/// (phone, video, search, info).
///
/// Feature 013: icon `view_sidebar` chuyển trạng thái panel "Thông tin
/// hội thoại". Khi panel sống trong shell (`sidePanelLivesInShell`: cột 4 hoặc
/// ngăn kéo trên máy tính) → toggle provider. Android/iOS hẹp → push route.
/// Khi panel mở, icon hiển thị dạng button vuông bo góc với background
/// xanh pastel (style Zalo).
class ChatHeader extends ConsumerWidget {
  const ChatHeader({
    super.key,
    required this.peerId,
    required this.displayName,
    required this.presenceText,
    this.isOnline = false,
    this.isRoom = false,
    this.isSelfStore = false,
    this.avatar,
  });

  final String peerId;
  final String displayName;
  final String presenceText;
  final bool isOnline;

  /// Feature 014 — true khi đang chat trong ROOM. Ẩn icon "Thông tin hội
  /// thoại" vì panel info chưa hỗ trợ ROOM (US3 sẽ làm). Tránh leak info DM
  /// cũ khi user click icon.
  final bool isRoom;

  /// Feature 030 — true khi đang mở kho cá nhân "My Documents". Kho không có
  /// đối phương nên gọi thoại/video vô nghĩa; ẩn hẳn nút thay vì để người dùng
  /// bấm rồi nhận lỗi (FR-027).
  final bool isSelfStore;

  /// Feature 015 — Avatar đa-size để header render ảnh thật khi có. Truyền từ
  /// chat_screen (DM lấy peer.avatar, room lấy room.avatar).
  final Avatar? avatar;

  /// Cao như đầu khung chat của Viber desktop (~70px).
  static const double height = 72;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final infoOpen = ref.watch(infoPanelOpenProvider);
    final searchOpen = ref.watch(chatSearchOpenProvider);
    final canSideBySide = sidePanelLivesInShell(context);
    final infoActive = infoOpen && canSideBySide;
    final searchActive = searchOpen && canSideBySide;

    final assignedTagId = isRoom
        ? null
        : ref.watch(
            conversationsProvider.select(
              (asyncList) => asyncList.valueOrNull
                  ?.firstWhere(
                    (c) => c.peer?.id == peerId || c.conversationId == peerId,
                    orElse: () => const ConversationSummary(
                      conversationId: '',
                      lastMessage: LastMessagePreview(
                        id: '',
                        text: '',
                        ts: 0,
                        senderIsMe: false,
                      ),
                    ),
                  )
                  .assignedTagId,
            ),
          );
    final assignedTag = ref.watch(tagsByIdProvider)[assignedTagId];

    final isMobileLayout = usesMobileUi(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        // Ẩn các nút gọi điện (chưa phát triển) nếu chiều ngang khả dụng < 360 pixel
        final showCallIcons = availableWidth >= 360 && !isSelfStore;

        return Container(
          height: height,
          decoration: BoxDecoration(
            // Kiểu Viber: đầu khung chat nền trắng trên cả điện thoại, biểu
            // tượng tô màu chính, tên chữ tối.
            color: AppColors.paneBg,
            border: const Border(
              bottom: BorderSide(color: AppColors.divider, width: 1),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              if (isMobileLayout)
                IconButton(
                  tooltip: AppLocalizations.of(context)!.back,
                  icon: const Icon(
                    AppIcons.back,
                    size: 22,
                    color: AppColors.brandBlue,
                  ),
                  onPressed: () => context.go('/conversations'),
                )
              else if (paneLayoutOf(context) == PaneLayout.singlePane)
                IconButton(
                  tooltip: AppLocalizations.of(context)!.back,
                  icon: const Icon(AppIcons.back, size: 22),
                  onPressed: () => context.go('/conversations'),
                ),
              if (!isMobileLayout) ...[
                _buildHeaderAvatar(context),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        // Viber: tên hội thoại to, nét thường (không đậm).
                        fontSize: 18,
                        fontWeight: isMobileLayout
                            ? FontWeight.w500
                            : FontWeight.w400,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: _buildPresenceLine(
                            context,
                            ref,
                            canSideBySide: canSideBySide,
                            isMobileLayout: isMobileLayout,
                          ),
                        ),
                        if (assignedTag != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            '|',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.divider,
                            ),
                          ),
                          const SizedBox(width: 6),
                          TagIcon(
                            color: assignedTag.color,
                            size: const Size(14, 10),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              _HeaderIcon(
                icon: AppIcons.search,
                tooltip: isMobileLayout
                    ? AppLocalizations.of(context)!.search
                    : (searchActive
                          ? AppLocalizations.of(context)!.closeSearch
                          : AppLocalizations.of(context)!.search),
                active: isMobileLayout ? searchOpen : searchActive,
                color: isMobileLayout ? AppColors.brandBlue : null,
                onTap: () => _toggleSearchPane(context, ref, canSideBySide),
              ),
              // Viber: thêm người — nhóm mở danh sách thành viên, chat 1-1 mở
              // hộp "Thêm vào nhóm".
              if (!isMobileLayout && !isSelfStore)
                _HeaderIcon(
                  icon: AppIcons.addContact,
                  tooltip: isRoom
                      ? AppLocalizations.of(context)!.addMember
                      : AppLocalizations.of(context)!.inviteToGroup,
                  onTap: () => isRoom
                      ? _openMembersList(context, ref, canSideBySide)
                      : showDialog<void>(
                          context: context,
                          builder: (_) => InviteGroupModal(
                            contactName: displayName,
                            contactId: peerId,
                          ),
                        ),
                ),
              // Feature 017 — gọi thoại/video (FR-001).
              if (showCallIcons) ...[
                _HeaderIcon(
                  icon: AppIcons.voiceCall,
                  tooltip: AppLocalizations.of(context)!.voiceCallTooltip,
                  color: isMobileLayout ? AppColors.brandBlue : null,
                  onTap: () => _startCall(context, video: false),
                ),
                _HeaderIcon(
                  icon: AppIcons.videoCall,
                  tooltip: AppLocalizations.of(context)!.videoCallTooltip,
                  color: isMobileLayout ? AppColors.brandBlue : null,
                  onTap: () => _startCall(context, video: true),
                ),
              ],
              _HeaderIcon(
                icon: isMobileLayout
                    ? Icons.list
                    : (infoActive ? AppIcons.infoActive : AppIcons.info),
                tooltip: infoActive
                    ? AppLocalizations.of(context)!.closeConversationInfo
                    : (isRoom
                          ? AppLocalizations.of(context)!.groupInfo
                          : AppLocalizations.of(context)!.conversationInfo),
                active: infoActive,
                color: isMobileLayout ? AppColors.brandBlue : null,
                onTap: () => _toggleInfoPanel(context, ref, canSideBySide),
              ),
            ],
          ),
        );
      },
    );
  }

  void _toggleInfoPanel(
    BuildContext context,
    WidgetRef ref,
    bool canSideBySide,
  ) {
    if (canSideBySide) {
      // Wide: toggle inline panel — không đổi route. Exclusive với search.
      final cur = ref.read(infoPanelOpenProvider);
      ref.read(infoPanelOpenProvider.notifier).state = !cur;
      if (!cur) {
        ref.read(chatSearchOpenProvider.notifier).state = false;
        // Icon sidebar luôn mở màn tổng quan — reset các subview room còn lưu
        // (danh sách thành viên / quản lý nhóm) từ lần mở trước.
        ref.read(roomMembersListOpenProvider.notifier).state = false;
        ref.read(roomManageOpenProvider.notifier).state = false;
        ref.read(roomLeadersOpenProvider.notifier).state = false;
        ref.read(roomJoinRequestsOpenProvider.notifier).state = false;
      }
    } else {
      // Narrow: push route fullscreen.
      context.push('/chat/$peerId/info');
    }
  }

  /// Dòng trạng thái dưới tên hội thoại. Với ROOM, đây là "N thành viên" và
  /// bấm được → mở thẳng danh sách thành viên (giống Zalo: tap "N members"
  /// mở tab Members). Với DM chỉ là text trạng thái online thường.
  Widget _buildPresenceLine(
    BuildContext context,
    WidgetRef ref, {
    required bool canSideBySide,
    required bool isMobileLayout,
  }) {
    // Viber: "N thành viên" của nhóm màu chính (bấm được), trạng thái tin
    // nhắn riêng màu xám.
    final secondaryColor = isRoom
        ? AppColors.brandBlue
        : AppColors.textSecondary;
    final label = Text(
      presenceText,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 14, color: secondaryColor),
    );

    if (!isRoom) return label;

    return InkWell(
      onTap: () => _openMembersList(context, ref, canSideBySide),
      borderRadius: BorderRadius.circular(6),
      // Con trỏ dạng bàn tay khi rê chuột (web/desktop) để báo hiệu bấm được.
      mouseCursor: SystemMouseCursors.click,
      hoverColor: AppColors.brandBlue.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [Flexible(child: label)],
        ),
      ),
    );
  }

  /// Mở danh sách thành viên nhóm. Wide: mở panel info + chuyển thẳng vào
  /// subview danh sách thành viên (cột 4). Narrow: push route fullscreen
  /// `RoomMembersScreen`.
  void _openMembersList(
    BuildContext context,
    WidgetRef ref,
    bool canSideBySide,
  ) {
    if (canSideBySide) {
      ref.read(chatSearchOpenProvider.notifier).state = false;
      ref.read(roomManageOpenProvider.notifier).state = false;
      ref.read(roomLeadersOpenProvider.notifier).state = false;
      ref.read(roomJoinRequestsOpenProvider.notifier).state = false;
      ref.read(roomMembersListOpenProvider.notifier).state = true;
      ref.read(infoPanelOpenProvider.notifier).state = true;
    } else {
      context.push('/rooms/$peerId/members');
    }
  }

  /// Feature 018 — Toggle search pane. Exclusive với info panel ở wide-layout.
  /// Mobile layout: toggles inline search mode.
  void _toggleSearchPane(
    BuildContext context,
    WidgetRef ref,
    bool canSideBySide,
  ) {
    final cur = ref.read(chatSearchOpenProvider);
    ref.read(chatSearchOpenProvider.notifier).state = !cur;
    // Thanh tìm nằm trong khung chat (kiểu Viber) nên không cần đóng bảng Info.
    if (cur) {
      // Khi đóng search, dọn dẹp query và results
      ref.read(chatSearchProvider(peerId).notifier).clearAll();
      ref.read(activeSearchIndexProvider(peerId).notifier).state = -1;
    }
  }
}

extension _ChatHeaderAvatar on ChatHeader {
  /// DM → mở popup hồ sơ người đối diện; nhóm → xem to ảnh nhóm (nếu đã đặt);
  /// kho cá nhân → avatar tĩnh.
  Widget _buildHeaderAvatar(BuildContext context) {
    final image = AvatarWithPresence(
      displayName: displayName,
      seed: peerId,
      avatar: avatar,
      size: 48,
      isOnline: isOnline,
    );
    if (isSelfStore) return image;
    if (isRoom) {
      return ViewableProfileImage(
        url: ViewableProfileImage.avatarUrlOf(avatar),
        title: displayName,
        child: image,
      );
    }
    return _HeaderAvatar(
      onTap: () => PeerProfileDialog.show(context, peerId: peerId),
      child: image,
    );
  }
}

extension _ChatHeaderCall on ChatHeader {
  /// Feature 017 — bắt đầu cuộc gọi từ header (FR-001). DM truyền peerId,
  /// nhóm truyền conversationId; xong thì mở màn hình gọi.
  Future<void> _startCall(BuildContext context, {required bool video}) {
    return startCallAndOpenScreen(
      context,
      conversationId: isRoom ? peerId : null,
      peerId: isRoom ? null : peerId,
      video: video,
      peerName: displayName,
      peerAvatarUrl: avatar?.urlForSize(96),
    );
  }
}

/// Avatar ở header hội thoại 1-1 — bấm mở popup hồ sơ người đối diện.
class _HeaderAvatar extends StatelessWidget {
  const _HeaderAvatar({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: child),
    );
  }
}

/// Header action button — style Zalo PC. Khi `active=true`, button có
/// background xanh pastel + bo góc 8px (giống icon "info" khi panel mở).
class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final Color? color;

  static const double _size = 36;
  static const double _iconSize = 24;

  @override
  Widget build(BuildContext context) => _HoverTint(
    builder: (hovered) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Tooltip(
        message: tooltip,
        // Viber: biểu tượng 24 không nền, xám; rê chuột hoặc đang bật → tím.
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          hoverColor: Colors.transparent,
          onTap: onTap,
          child: SizedBox(
            width: _size,
            height: _size,
            child: Icon(
              icon,
              size: _iconSize,
              color:
                  color ??
                  (active || hovered
                      ? AppColors.brandBlue
                      : AppColors.chromeIcon),
            ),
          ),
        ),
      ),
    ),
  );
}

class _HoverTint extends StatefulWidget {
  const _HoverTint({required this.builder});

  final Widget Function(bool hovered) builder;

  @override
  State<_HoverTint> createState() => _HoverTintState();
}

class _HoverTintState extends State<_HoverTint> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: widget.builder(_hovered),
  );
}
