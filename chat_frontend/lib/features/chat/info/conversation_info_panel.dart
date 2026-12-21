import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/layout/responsive.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../services/auth_storage.dart';
import '../../../core/widgets/app_toast.dart';
import '../state/sender_profiles_state.dart';
import 'widgets/edit_nickname_dialog.dart';
import 'widgets/clear_chat_history_tile.dart';
import '../widgets/avatar_with_presence.dart';
import '../../../data/models/conversation_info.dart';
import '../../../data/models/user_summary.dart';
import 'widgets/mute_duration_sheet.dart';
import '../search/chat_search_state.dart';
import '../widgets/video_poster.dart';
import 'conversation_board_view.dart';
import 'conversation_info_state.dart';
import 'reminder_board_view.dart';
import 'media_item_viewer.dart';
import 'media_thumb_action_handler.dart';
import 'widgets/file_list_preview.dart';
import 'widgets/info_header.dart';
import 'widgets/change_background_dialog.dart';
import 'widgets/info_quick_actions.dart';
import 'widgets/info_section.dart';
import 'widgets/link_list_preview.dart';
import 'widgets/media_grid.dart';
import 'widgets/media_thumb_image.dart';
import '../room/room_state.dart';
import '../state/presence_text.dart';
import '../state/user_presence_state.dart';
import '../room/widgets/room_info_body.dart';
import '../room/widgets/room_manage_view.dart';
import '../room/widgets/room_leaders_view.dart';
import '../room/widgets/room_members_list_view.dart';
import '../room/widgets/room_blocked_view.dart';
import '../room/widgets/room_join_requests_view.dart';
import '../../profile/peer_profile_dialog.dart';
import '../my_documents/my_documents_identity.dart';
import '../my_documents/storage_usage_card.dart';
import '../../../core/errors/user_facing_error.dart';

/// Widget panel "Thông tin hội thoại" — Feature 013.
///
/// Hiển thị: Header bar (tiêu đề + nút đóng) + InfoHeader (avatar/name/@username)
/// + 3 action nhanh (mute/pin/group) + 3 section collapsible (Ảnh-Video / File
/// / Link). Tự fetch dữ liệu qua các Riverpod provider trong
/// [conversation_info_state.dart].
///
/// [showCloseButton]: true cho wide-layout side-by-side (panel cần tự render
/// nút X đóng); false cho mobile fullscreen route (đã có Scaffold AppBar).
class ConversationInfoPanel extends ConsumerWidget {
  const ConversationInfoPanel({
    super.key,
    required this.conversationId,
    required this.peerId,
    this.showCloseButton = false,
  });

  final String conversationId;
  final String peerId;
  final bool showCloseButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final infoAsync = ref.watch(conversationInfoProvider(conversationId));
    // Nạp sẵn hồ sơ người gửi cho lưới ảnh: API media chỉ trả senderId, viewer
    // fullscreen cần tên + avatar.
    ref.watch(senderProfilesProvider(conversationId));
    final manageOpen = ref.watch(roomManageOpenProvider);
    final membersListOpen = ref.watch(roomMembersListOpenProvider);
    final leadersOpen = ref.watch(roomLeadersOpenProvider);
    final blockedOpen = ref.watch(roomBlockedOpenProvider);
    final joinRequestsOpen = ref.watch(roomJoinRequestsOpenProvider);
    final reminderOpen = ref.watch(reminderBoardOpenProvider);
    final boardOpen = ref.watch(conversationBoardOpenProvider);
    final inSubview =
        manageOpen ||
        membersListOpen ||
        leadersOpen ||
        blockedOpen ||
        joinRequestsOpen ||
        reminderOpen ||
        boardOpen;
    final isMobile = usesMobileUi(context);

    // Feature 014 US2 — Khi đang ở subview (Quản lý nhóm / Danh sách
    // thành viên), subview render header back riêng → bypass _PanelHeader
    // outer.
    // Kiểu Viber: không có thanh tiêu đề — ảnh lớn nằm sát mép trên, nút ✕
    // tròn đè lên góc phải ảnh.
    return Container(
      color: AppColors.paneBg,
      child: Stack(
        children: [
          Positioned.fill(
            child: Column(
              children: [
                Expanded(
                  child: infoAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => _ErrorView(
                      error: e,
                      onRetry: () => ref.invalidate(
                        conversationInfoProvider(conversationId),
                      ),
                    ),
                    data: (info) {
                      // Subview "Nhắc hẹn" — mở trong panel cho cả DM lẫn nhóm.
                      if (reminderOpen) {
                        return ReminderBoardView(
                          conversationId: conversationId,
                          peerId: peerId,
                        );
                      }
                      // Feature 027 — subview "Bảng tin hội thoại" (ghim + bình chọn).
                      if (boardOpen) {
                        return ConversationBoardView(
                          conversationId: conversationId,
                          peerId: peerId,
                          isRoom: info.isRoom,
                          myUserId:
                              ref.read(myUserIdProvider).valueOrNull ?? '',
                          // Quản trị viên nhóm xoá được ghi chú của người khác.
                          canModerate: info.myRole == 'admin',
                        );
                      }
                      // Feature 014 — Branch ROOM/DM: ROOM render RoomInfoBody
                      // (header composite + 4 quick actions + section "Thành viên"
                      // + 3 section media/file/link reuse). DM giữ logic feature
                      // 013 với InfoHeader peer + 3 quick actions.
                      final mediaSection = _MediaSectionContainer(
                        conversationId: conversationId,
                        peerId: peerId,
                        totalCount: info.mediaCount,
                      );
                      final filesSection = _FilesSectionContainer(
                        conversationId: conversationId,
                        peerId: peerId,
                        totalCount: info.fileCount,
                      );
                      final linksSection = _LinksSectionContainer(
                        conversationId: conversationId,
                        peerId: peerId,
                        totalCount: info.linkCount,
                      );

                      // Feature 030 (FR-021) — Kho cá nhân: hiển thị thêm mục Nhắc hẹn cá nhân
                      // bên cạnh 3 mục kho lưu trữ.
                      if (info.isSelfStore) {
                        return ListView(
                          padding: const EdgeInsets.only(bottom: 24),
                          children: [
                            const _SelfStoreInfoHeader(),
                            // Feature 031 (FR-006) — Dung lượng kho ngay dưới tiêu đề.
                            const StorageUsageCard(dense: true),
                            Container(
                              color: Colors.white,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _OptionRow(
                                    icon: Icons.alarm,
                                    title: AppLocalizations.of(
                                      context,
                                    )!.appointment,
                                    showChevron: true,
                                    onTap: () =>
                                        ref
                                                .read(
                                                  reminderBoardOpenProvider
                                                      .notifier,
                                                )
                                                .state =
                                            true,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            mediaSection,
                            filesSection,
                            linksSection,
                          ],
                        );
                      }

                      if (info.isRoom) {
                        // Priority: members list > manage > info body.
                        if (membersListOpen) {
                          return RoomMembersListView(info: info);
                        }
                        if (blockedOpen) {
                          return RoomBlockedView(info: info);
                        }
                        // Feature 037 — mở chồng lên màn Quản lý nhóm như subview
                        // trưởng/phó nhóm: đóng thì quay về đó.
                        if (joinRequestsOpen) {
                          return RoomJoinRequestsView(info: info);
                        }
                        // Đặt TRƯỚC manageOpen: subview này mở chồng lên màn Quản lý
                        // nhóm, đóng nó phải quay về đó chứ không về thẳng info.
                        if (leadersOpen) {
                          return RoomLeadersView(info: info);
                        }
                        if (manageOpen) {
                          return RoomManageView(info: info);
                        }
                        return RoomInfoBody(
                          info: info,
                          conversationId: conversationId,
                          mediaSection: mediaSection,
                          filesSection: filesSection,
                          linksSection: linksSection,
                        );
                      }

                      final l10n = AppLocalizations.of(context)!;
                      final peer = info.peer;
                      if (peer == null) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              l10n.errNoPeerData,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }
                      if (isMobile) {
                        return Container(
                          color: const Color(0xFFF4F5F7),
                          child: ListView(
                            padding: EdgeInsets.zero,
                            children: [
                              // Khối 1: Header + 4 Quick Actions (nền trắng)
                              Container(
                                color: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 24,
                                ),
                                child: Column(
                                  children: [
                                    GestureDetector(
                                      onTap: () => PeerProfileDialog.show(
                                        context,
                                        peerId: peer.id,
                                      ),
                                      child: AvatarWithPresence(
                                        displayName: peer.displayName,
                                        seed: peer.id,
                                        avatar: peer.avatar,
                                        size: 88,
                                        isOnline: false, // Ẩn chấm xanh online
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      peer.displayName,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black,
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    _MobileQuickActions(
                                      info: info,
                                      peerId: peerId,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: 8,
                              ), // Dải ngăn cách xám 8px
                              // Khối 2: Nhóm tùy chọn 1 (nền trắng)
                              Container(
                                color: Colors.white,
                                child: Column(
                                  children: [
                                    _OptionRow(
                                      icon: Icons.edit_outlined,
                                      title: l10n.changeAlias,
                                      enabled: info.hasRealConversation,
                                      onTap: info.hasRealConversation
                                          ? () =>
                                                _showEditNicknameDialogInPanel(
                                                  context,
                                                  ref,
                                                  info,
                                                  peer,
                                                )
                                          : () => AppToast.show(
                                              context,
                                              l10n.needFirstMessage,
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: 8,
                              ), // Dải ngăn cách xám 8px
                              Container(
                                color: Colors.white,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        12,
                                        16,
                                        4,
                                      ),
                                      child: Text(
                                        l10n.conversationBoard,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    _OptionRow(
                                      icon: Icons.alarm,
                                      title: l10n.reminderBoard,
                                      showChevron: true,
                                      onTap: () =>
                                          ref
                                                  .read(
                                                    reminderBoardOpenProvider
                                                        .notifier,
                                                  )
                                                  .state =
                                              true,
                                    ),
                                    _OptionRow(
                                      icon: Icons.description_outlined,
                                      title: l10n.pinnedNotesPolls,
                                      showChevron: true,
                                      onTap: () =>
                                          ref
                                                  .read(
                                                    conversationBoardOpenProvider
                                                        .notifier,
                                                  )
                                                  .state =
                                              true,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: 8,
                              ), // Dải ngăn cách xám 8px
                              // Khối 3: Nhóm tùy chọn 2 - Media (nền trắng)
                              MobileStorageShortcut(
                                conversationId: conversationId,
                                peerId: peerId,
                                totalCount:
                                    info.mediaCount +
                                    info.fileCount +
                                    info.linkCount,
                              ),
                              const SizedBox(
                                height: 8,
                              ), // Dải ngăn cách xám 8px
                              // Khối 4: Nhóm tùy chọn 3 - Nhóm chung (nền trắng)
                              Container(
                                color: Colors.white,
                                child: Column(
                                  children: [
                                    _OptionRow(
                                      icon: Icons.group_add_outlined,
                                      title: l10n.createGroupWith(
                                        peer.displayName,
                                      ),
                                      showChevron: true,
                                      onTap: () {
                                        final query = (peer.id.isNotEmpty)
                                            ? '?seedPeerId=${peer.id}'
                                            : '';
                                        context.push('/rooms/new$query');
                                      },
                                    ),
                                    const Divider(
                                      height: 1,
                                      indent: 50,
                                      color: Color(0xFFEEEEEE),
                                    ),
                                    _OptionRow(
                                      icon: Icons.person_add_alt_1_outlined,
                                      title:
                                          'Add ${peer.displayName} to groups',
                                      showChevron: true,
                                      onTap: () {
                                        AppToast.show(
                                          context,
                                          AppLocalizations.of(
                                            context,
                                          )!.featureInDevelopmentPlain,
                                        );
                                      },
                                    ),
                                    const Divider(
                                      height: 1,
                                      indent: 50,
                                      color: Color(0xFFEEEEEE),
                                    ),
                                    _OptionRow(
                                      icon: Icons.groups_outlined,
                                      title: 'View groups in common (1)',
                                      showChevron: true,
                                      onTap: () {
                                        AppToast.show(
                                          context,
                                          AppLocalizations.of(
                                            context,
                                          )!.featureInDevelopmentPlain,
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              ClearChatHistoryTile(
                                conversationId: conversationId,
                                chatCacheId: peerId,
                              ),
                              const SizedBox(height: 32), // Padding dưới cùng
                            ],
                          ),
                        );
                      }
                      return ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          InfoHeader(
                            conversationId: conversationId,
                            peer: peer,
                            isOnline: ref.watch(
                              userPresenceProvider.select(
                                (presence) => presence.isOnline(peer.id),
                              ),
                            ),
                            presenceText: presenceLabel(
                              ref.watch(
                                userPresenceProvider.select(
                                  (presence) => presence.presenceOf(peer.id),
                                ),
                              ),
                              AppLocalizations.of(context)!,
                              serverNow: ref
                                  .read(userPresenceProvider.notifier)
                                  .serverNow,
                            ),
                            canEditNickname: info.hasRealConversation,
                          ),
                          InfoQuickActions(info: info),
                          const SizedBox(height: 8),
                          Container(
                            color: Colors.white,
                            child: _OptionRow(
                              icon: Icons.alarm,
                              title: AppLocalizations.of(context)!.appointment,
                              showChevron: true,
                              // Mở subview ngay trong panel (xem nhánh `reminderOpen`
                              // ở đầu build) — giống DM mobile và nhóm. Trước đây
                              // push route `/chat/:peerId/info/reminders`, route này
                              // chưa từng được khai báo trong router nên rơi vào màn
                              // lỗi của go_router.
                              onTap: () =>
                                  ref
                                          .read(
                                            reminderBoardOpenProvider.notifier,
                                          )
                                          .state =
                                      true,
                            ),
                          ),
                          const SizedBox(height: 8),
                          mediaSection,
                          filesSection,
                          linksSection,
                          const SizedBox(height: 8),
                          ClearChatHistoryTile(
                            conversationId: conversationId,
                            chatCacheId: peerId,
                          ),
                          const SizedBox(height: 24),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          if (!inSubview && !isMobile && showCloseButton)
            Positioned(
              top: 10,
              right: 10,
              child: _HeroCloseButton(
                onClose: () =>
                    ref.read(infoPanelOpenProvider.notifier).state = false,
              ),
            ),
        ],
      ),
    );
  }
}

/// Nút ✕ tròn mờ đè lên góc phải ảnh lớn đầu bảng Info.
class _HeroCloseButton extends StatelessWidget {
  const _HeroCloseButton({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: AppLocalizations.of(context)!.close,
      child: Material(
        color: const Color(0x33000000),
        shape: const CircleBorder(),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onClose,
          child: const SizedBox(
            width: 30,
            height: 30,
            child: Icon(AppIcons.close, size: 18, color: AppColors.textInverse),
          ),
        ),
      ),
    );
  }
}

// ─── Section containers ────────────────────────────────────────────────

class _MediaSectionContainer extends ConsumerWidget {
  const _MediaSectionContainer({
    required this.conversationId,
    required this.peerId,
    required this.totalCount,
  });

  final String conversationId;
  final String peerId;
  final int totalCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final key = '$conversationId::media';
    final expanded = ref.watch(sectionExpandedProvider(key));
    final mediaAsync = ref.watch(conversationMediaProvider(conversationId));
    return InfoSection(
      title: l10n.mediaPhotosVideos,
      icon: Icons.photo_library_outlined,
      expanded: expanded,
      onToggle: () =>
          ref.read(sectionExpandedProvider(key).notifier).state = !expanded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          mediaAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                l10n.errLoadMedia(friendlyErrorMessage(e)),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            data: (page) {
              final myId = ref.watch(myUserIdProvider).valueOrNull;
              return MediaGrid(
                items: page.items,
                // Tap thumbnail → xem ngay fullscreen (giống Kho lưu trữ).
                // Muốn nhảy về tin gốc thì dùng menu "⋯" → "Xem tin nhắn gốc".
                onTap: (m) => openMediaItemViewer(
                  context,
                  items: page.items,
                  tapped: m,
                  headerTitle: l10n.mediaPhotosVideos,
                  senderProfiles:
                      ref
                          .read(senderProfilesProvider(conversationId))
                          .valueOrNull ??
                      const {},
                ),
                myUserId: myId,
                onAction: myId == null
                    ? null
                    : (m, a) => handleMediaThumbAction(
                        context: context,
                        ref: ref,
                        action: a,
                        item: m,
                        peerId: peerId,
                        myUserId: myId,
                      ),
              );
            },
          ),
          // Luôn hiện "View all" khi có ≥1 mục để vào Kho lưu trữ dùng
          // search/lọc (Sender/Time), kể cả khi ít ảnh.
          if (totalCount > 0)
            _ViewAllButton(
              label: l10n.viewAll,
              onTap: () => _openStorage(
                context,
                ref,
                view: InfoPanelView.storageMedia,
                mobilePath: '/chat/$peerId/info/media',
                conversationId: conversationId,
              ),
            ),
        ],
      ),
    );
  }
}

class _FilesSectionContainer extends ConsumerWidget {
  const _FilesSectionContainer({
    required this.conversationId,
    required this.peerId,
    required this.totalCount,
  });

  final String conversationId;
  final String peerId;
  final int totalCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final key = '$conversationId::files';
    final expanded = ref.watch(sectionExpandedProvider(key));
    final filesAsync = ref.watch(conversationFilesProvider(conversationId));
    return InfoSection(
      title: l10n.mediaFiles,
      icon: Icons.insert_drive_file_outlined,
      expanded: expanded,
      onToggle: () =>
          ref.read(sectionExpandedProvider(key).notifier).state = !expanded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          filesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                l10n.errLoadFiles(friendlyErrorMessage(e)),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            data: (page) => FileListPreview(
              items: page.items,
              onTap: (f) => _openFile(f.url),
            ),
          ),
          if (totalCount > 0)
            _ViewAllButton(
              label: l10n.viewAll,
              onTap: () => _openStorage(
                context,
                ref,
                view: InfoPanelView.storageFiles,
                mobilePath: '/chat/$peerId/info/files',
                conversationId: conversationId,
              ),
            ),
        ],
      ),
    );
  }
}

class _LinksSectionContainer extends ConsumerWidget {
  const _LinksSectionContainer({
    required this.conversationId,
    required this.peerId,
    required this.totalCount,
  });

  final String conversationId;
  final String peerId;
  final int totalCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final key = '$conversationId::links';
    final expanded = ref.watch(sectionExpandedProvider(key));
    final linksAsync = ref.watch(conversationLinksProvider(conversationId));
    return InfoSection(
      title: l10n.mediaLinks,
      icon: Icons.link,
      expanded: expanded,
      onToggle: () =>
          ref.read(sectionExpandedProvider(key).notifier).state = !expanded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          linksAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                l10n.errLoadLinks(friendlyErrorMessage(e)),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            data: (page) => LinkListPreview(
              items: page.items,
              onTap: (l) => _openUrl(l.url),
            ),
          ),
          if (totalCount > 0)
            _ViewAllButton(
              label: l10n.viewAll,
              onTap: () => _openStorage(
                context,
                ref,
                view: InfoPanelView.storageLinks,
                mobilePath: '/chat/$peerId/info/links',
                conversationId: conversationId,
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Common helpers ───────────────────────────────────────────────────

Future<void> _openFile(String url) async {
  await _openUrl(url);
}

Future<void> _openUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Mở màn "Kho lưu trữ" với tab tương ứng. Panel sống trong shell (nằm cạnh
/// hoặc ngăn kéo): chuyển view của panel sang storage, giữ nguyên ngữ cảnh.
/// Android/iOS hẹp: push route fullscreen như cũ để phù hợp stack navigation.
void _openStorage(
  BuildContext context,
  WidgetRef ref, {
  required InfoPanelView view,
  required String mobilePath,
  required String conversationId,
}) {
  if (sidePanelLivesInShell(context)) {
    ref.read(infoPanelViewProvider.notifier).state = view;
  } else {
    context.push(mobilePath, extra: conversationId);
  }
}

class _ViewAllButton extends StatelessWidget {
  const _ViewAllButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: SizedBox(
        width: double.infinity,
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            backgroundColor: AppColors.paneAltBg,
            padding: const EdgeInsets.symmetric(vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text(label),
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
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.errLoadInfo(friendlyErrorMessage(error)),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onRetry, child: Text(l10n.retry)),
          ],
        ),
      ),
    );
  }
}

class MobileStorageShortcut extends ConsumerWidget {
  const MobileStorageShortcut({
    super.key,
    required this.conversationId,
    required this.peerId,
    required this.totalCount,
  });

  final String conversationId;
  final String peerId;
  final int totalCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mediaAsync = ref.watch(conversationMediaProvider(conversationId));

    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Hàng tiêu đề click để mở Storage
          InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: () => _openStorage(
              context,
              ref,
              view: InfoPanelView.storageMedia,
              mobilePath: '/chat/$peerId/info/media',
              conversationId: conversationId,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  const Icon(
                    Icons.photo_library_outlined,
                    size: 22,
                    color: Colors.black87,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Media, files, links',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.black,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 20, color: Colors.grey),
                ],
              ),
            ),
          ),
          // Dải ảnh preview nằm ngang + ô mũi tên hướng phải màu xanh lam
          mediaAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (page) {
              // Lấy 4 ảnh đầu tiên
              final previewItems = page.items.take(4).toList();
              if (previewItems.isEmpty) {
                return const SizedBox.shrink();
              }
              return Container(
                height: 70,
                margin: const EdgeInsets.only(bottom: 16),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...List.generate(previewItems.length, (index) {
                        final item = previewItems[index];
                        return Container(
                          margin: const EdgeInsets.only(right: 8),
                          width: 70,
                          height: 70,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: () => _openStorage(
                                context,
                                ref,
                                view: InfoPanelView.storageMedia,
                                mobilePath: '/chat/$peerId/info/media',
                                conversationId: conversationId,
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (item.isVideo)
                                    VideoPoster(url: item.url)
                                  else
                                    MediaThumbImage(
                                      item: item,
                                      errorWidget: const Center(
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ),
                                  if (item.isVideo)
                                    const Center(
                                      child: CircleAvatar(
                                        radius: 12,
                                        backgroundColor: Colors.black45,
                                        child: Icon(
                                          Icons.play_arrow,
                                          color: Colors.white,
                                          size: 14,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      // Ô thứ 5 màu xám nhạt chứa icon mũi tên hướng phải màu xanh lam (→)
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => _openStorage(
                            context,
                            ref,
                            view: InfoPanelView.storageMedia,
                            mobilePath: '/chat/$peerId/info/media',
                            conversationId: conversationId,
                          ),
                          child: Container(
                            width: 70,
                            height: 70,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F2F5),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.arrow_forward,
                                color: AppColors.brandBlue,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MobileQuickActions extends ConsumerStatefulWidget {
  const _MobileQuickActions({required this.info, required this.peerId});

  final ConversationInfo info;
  final String peerId;

  @override
  ConsumerState<_MobileQuickActions> createState() =>
      _MobileQuickActionsState();
}

class _MobileQuickActionsState extends ConsumerState<_MobileQuickActions> {
  bool _busy = false;

  Future<void> _onMuteTap() async {
    if (_busy) return;
    final isMuted = widget.info.isMutedNow();
    final selection = await showMuteDurationSheet(context, isMuted: isMuted);
    if (selection == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await muteConversationFromInfo(
        ref,
        conversationId: widget.info.conversationId,
        durationMinutes: selection.durationMinutes,
      );
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        final msg = selection.durationMinutes == null
            ? l10n.toastMuteOff
            : l10n.toastMuteOn;
        AppToast.show(context, msg);
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.cannotUpdate(friendlyErrorMessage(e)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tắt thông báo lưu trên hàng thành viên của conversation — DM chưa có tin
  /// nhắn nào thì hàng đó chưa tồn tại, giải thích thay vì để request 403.
  void _showNeedFirstMessage() {
    AppToast.show(context, AppLocalizations.of(context)!.needFirstMessage);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isMuted = widget.info.isMutedNow();
    final canSavePreferences = widget.info.hasRealConversation;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _MobileActionButton(
          icon: Icons.search,
          label: l10n.searchMessages,
          onTap: () {
            ref.read(chatSearchOpenProvider.notifier).state = true;
            Navigator.of(context).pop();
          },
        ),
        _MobileActionButton(
          icon: Icons.person_outline,
          label: l10n.viewProfile,
          onTap: () {
            PeerProfileDialog.show(context, peerId: widget.peerId);
          },
        ),
        _MobileActionButton(
          icon: Icons.brush_outlined,
          label: l10n.changeBackground,
          onTap: () {
            ChangeBackgroundDialog.show(context, chatId: widget.peerId);
          },
        ),
        _MobileActionButton(
          icon: isMuted
              ? Icons.notifications_off_outlined
              : Icons.notifications_none_outlined,
          label: isMuted ? l10n.unmute : l10n.mute,
          enabled: canSavePreferences,
          onTap: canSavePreferences ? _onMuteTap : _showNeedFirstMessage,
        ),
      ],
    );
  }
}

class _MobileActionButton extends StatelessWidget {
  const _MobileActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// False = làm mờ nhưng vẫn bấm được để [onTap] giải thích lý do.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final fg = enabled ? Colors.black87 : Colors.black26;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(40),
      child: SizedBox(
        width: 80,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.grey.shade300, width: 1),
              ),
              child: Icon(icon, size: 20, color: fg),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: fg, height: 1.2),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.icon,
    required this.title,
    this.showChevron = false,
    this.enabled = true,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool showChevron;

  /// False = làm mờ hàng nhưng vẫn bấm được, để [onTap] giải thích vì sao chưa
  /// dùng được (tránh hàng "chết" không phản hồi).
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Kiểu Viber: dòng cao ~44px, chữ 14px, biểu tượng xám nét mảnh.
    final fg = enabled
        ? AppColors.textSecondary
        : AppColors.textSecondary.withValues(alpha: 0.45);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  color: enabled
                      ? AppColors.textPrimary
                      : AppColors.textPrimary.withValues(alpha: 0.4),
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            if (showChevron)
              const Icon(
                AppIcons.chevronRight,
                size: 16,
                color: AppColors.textSecondary,
              ),
          ],
        ),
      ),
    );
  }
}

void _showEditNicknameDialogInPanel(
  BuildContext context,
  WidgetRef ref,
  ConversationInfo info,
  UserSummary peer,
) {
  editNicknameWithFeedback(
    context,
    ref,
    conversationId: info.conversationId,
    targetUserId: peer.id,
    currentName: peer.displayName,
  );
}

/// Feature 030 — Đầu panel thông tin của kho cá nhân.
///
/// Không dùng [InfoHeader] của DM: header đó dựng quanh một người (avatar, tên,
/// trạng thái online, nút nhắn tin) — kho không có ai để hiển thị.
class _SelfStoreInfoHeader extends StatelessWidget {
  const _SelfStoreInfoHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: MyDocumentsIdentity.accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              MyDocumentsIdentity.icon,
              size: 34,
              color: MyDocumentsIdentity.accent,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            MyDocumentsIdentity.title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            MyDocumentsIdentity.subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
