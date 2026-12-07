import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/auth_storage.dart';

import '../../../core/text/inline_format_delimiters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/conversation_summary.dart';
import '../../../data/models/user_tag.dart';
import '../state/tags_notifier.dart';
import '../state/user_presence_state.dart';
import '../emoji/chomp_emoticon.dart';
import '../tags/manage_tags_dialog.dart';
import 'avatar_with_presence.dart';
import 'bubble_anchor.dart';
import 'conversation_action_dialogs.dart';
import 'conversation_action_overlay.dart';
import 'conversation_options_sheet.dart';
import 'conversation_swipe_actions.dart';
import 'invite_group_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/utils/tag_localization.dart';
import '../my_documents/my_documents_identity.dart';

class TagIcon extends StatelessWidget {
  const TagIcon({
    super.key,
    required this.color,
    this.size = const Size(18, 12),
  });

  final Color color;
  final Size size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: size, painter: _TagPainter(color));
  }
}

class _TagPainter extends CustomPainter {
  final Color color;

  _TagPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path();
    final w = size.width;
    final h = size.height;

    // Bắt đầu từ góc trên bên trái
    path.moveTo(0, 0);
    // Vẽ đường thẳng đứng bên trái xuống đầu vết cắt lõm
    path.lineTo(0, h * 0.25);
    // Vẽ vết cắt lõm hình cung tròn/bán nguyệt vào trong bên phải
    path.quadraticBezierTo(w * 0.22, h / 2, 0, h * 0.75);
    // Vẽ đường thẳng đứng tiếp xuống góc dưới bên trái
    path.lineTo(0, h);
    // Đường ngang cạnh dưới đến điểm bắt đầu của đầu nhọn
    path.lineTo(w * 0.7, h);
    // Điểm nhọn nhô ra bên phải ở giữa chiều cao
    path.lineTo(w, h / 2);
    // Cạnh chéo đi lên điểm đỉnh góc trên bên phải
    path.lineTo(w * 0.7, 0);
    // Đóng path quay lại điểm (0, 0)
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TagPainter oldDelegate) =>
      oldDelegate.color != color;
}

class ConversationTile extends ConsumerStatefulWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.pinned,
    required this.selected,
    required this.onTap,
    required this.onTogglePin,
    required this.onMarkRead,
    required this.onMarkUnread,
    required this.onToggleMoveToKhac,
    required this.onMute,
    required this.onDelete,
    required this.onHide,
    required this.onClearHistory,
    this.isMovedToKhac = false,
    this.isTyping = false,
    this.assignedTagId,
    required this.onAssignTag,
    this.hasUnreadMention = false,
  });

  final ConversationSummary conversation;
  final bool pinned;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onMarkRead;
  final VoidCallback onMarkUnread;
  final VoidCallback onToggleMoveToKhac;
  final void Function(int?) onMute;

  /// Xóa hội thoại ở phía user — đồng bộ server, mọi thiết bị cùng gỡ.
  final VoidCallback onDelete;

  /// Ẩn hội thoại sau lớp PIN — chỉ có tác dụng trên máy này, không gọi server.
  final VoidCallback onHide;

  final VoidCallback onClearHistory;
  final bool isMovedToKhac;
  final bool isTyping;
  final String? assignedTagId;
  final void Function(String?) onAssignTag;
  final bool hasUnreadMention;

  @override
  ConsumerState<ConversationTile> createState() => _ConversationTileState();
}

class _ConversationTileState extends ConsumerState<ConversationTile> {
  final MenuController _menuController = MenuController();

  /// Bọc dòng để chụp ảnh cho lớp phủ nhấn giữ trên mobile.
  final GlobalKey _rowKey = GlobalKey();

  Offset _tapPosition = Offset.zero;

  bool get _hasUnread => widget.conversation.unreadCount > 0;

  String _title(BuildContext context) {
    // Feature 030 — Kho cá nhân không có tên trong DB; nhãn do client vẽ.
    if (widget.conversation.isSelf) return MyDocumentsIdentity.title;
    if (widget.conversation.isRoom) {
      final n = widget.conversation.name;
      return (n != null && n.isNotEmpty)
          ? n
          : AppLocalizations.of(context)!.groupChat;
    }
    return widget.conversation.peer?.displayName ?? '';
  }

  String get _avatarSeed {
    if (widget.conversation.isSelf || widget.conversation.isRoom) {
      return widget.conversation.conversationId;
    }
    return widget.conversation.peer?.id ?? widget.conversation.conversationId;
  }

  String _preview(BuildContext context) {
    final last = widget.conversation.lastMessage;
    // Tin không có phần text (sticker, danh thiếp, ảnh…) → dựng nhãn theo loại
    // nội dung để không hiển thị trống khi tải danh sách từ server. Hội thoại
    // chưa có tin nào (id rỗng) → giữ chuỗi rỗng, không hiện "[Phương tiện]".
    // Dòng một hàng này là văn bản thuần, không dựng rich text được — bóc dấu
    // định dạng để `*_xin chào_*` hiện thành "xin chào" thay vì lộ dấu.
    final raw = last.id.isEmpty ? '' : stripInlineMarkdown(last.displayText);
    if (last.senderIsMe) {
      return AppLocalizations.of(context)!.youWithColon(raw);
    }
    if (widget.conversation.isRoom) {
      final sender = widget.conversation.lastMessageSenderDisplayName;
      if (sender != null && sender.isNotEmpty) return '$sender: $raw';
    }
    return raw;
  }

  bool get _isOnline {
    if (widget.conversation.isRoom) return false;
    final peer = widget.conversation.peer;
    if (peer == null) return false;
    // select() để chỉ rebuild tile này khi trạng thái online của ĐÚNG peer này
    // đổi — không rebuild cả danh sách theo mọi presence event.
    return ref.watch(
      userPresenceProvider.select((presence) => presence.isOnline(peer.id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tags = ref.watch(tagsProvider).valueOrNull ?? const <UserTag>[];
    final assignedTag = tags
        .where((tag) => tag.id == widget.assignedTagId)
        .firstOrNull;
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

    final submenuStyle = ButtonStyle(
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

    final submenuMenuStyle = MenuStyle(
      minimumSize: WidgetStateProperty.all(const Size(220, 0)),
      maximumSize: WidgetStateProperty.all(const Size(260, double.infinity)),
      backgroundColor: WidgetStateProperty.all(Colors.white),
      elevation: WidgetStateProperty.all(6),
      padding: WidgetStateProperty.all(EdgeInsets.zero),
      shape: WidgetStateProperty.all(
        RoundedRectangleBorder(
          side: const BorderSide(color: AppColors.divider, width: 1),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );

    const menuTextStyle = TextStyle(
      fontSize: 14,
      color: AppColors.textPrimary,
      fontWeight: FontWeight.w400,
    );

    return MenuAnchor(
      controller: _menuController,
      style: MenuStyle(
        minimumSize: WidgetStateProperty.all(const Size(220, 0)),
        maximumSize: WidgetStateProperty.all(const Size(260, double.infinity)),
        backgroundColor: WidgetStateProperty.all(Colors.white),
        elevation: WidgetStateProperty.all(6),
        padding: WidgetStateProperty.all(EdgeInsets.zero),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            side: const BorderSide(color: AppColors.divider, width: 1),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
      menuChildren: [
        MenuItemButton(
          style: menuItemStyle,
          onPressed: widget.onTogglePin,
          child: Row(
            children: [
              Icon(
                widget.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.pinned ? l10n.unpin : l10n.pin,
                  style: menuTextStyle,
                ),
              ),
            ],
          ),
        ),
        MenuItemButton(
          style: menuItemStyle,
          onPressed: widget.onToggleMoveToKhac,
          child: Row(
            children: [
              const Icon(
                Icons.swap_horiz,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.isMovedToKhac ? l10n.moveToPriority : l10n.moveToOther,
                  style: menuTextStyle,
                ),
              ),
            ],
          ),
        ),
        SubmenuButton(
          style: submenuStyle,
          menuStyle: submenuMenuStyle,
          menuChildren: [
            ...tags.map((tag) {
              final isAssigned = widget.assignedTagId == tag.id;
              return MenuItemButton(
                style: menuItemStyle,
                onPressed: () {
                  if (isAssigned) {
                    widget.onAssignTag(null);
                    AppToast.show(context, l10n.assignedTagRemoved);
                  } else {
                    widget.onAssignTag(tag.id);
                    AppToast.show(
                      context,
                      l10n.assignedTagAdded(
                        getLocalizedTagName(context, tag.name),
                      ),
                    );
                  }
                },
                child: Row(
                  children: [
                    TagIcon(color: tag.color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        getLocalizedTagName(context, tag.name),
                        style: menuTextStyle,
                      ),
                    ),
                    if (isAssigned)
                      const Icon(
                        Icons.check,
                        size: 16,
                        color: AppColors.brandBlue,
                      ),
                  ],
                ),
              );
            }),
            const Divider(height: 1, color: AppColors.divider),
            MenuItemButton(
              style: menuItemStyle,
              onPressed: () => ManageTagsDialog.show(context),
              child: Row(
                children: [
                  const SizedBox(width: 26),
                  Expanded(child: Text(l10n.manageTags, style: menuTextStyle)),
                ],
              ),
            ),
          ],
          child: Row(
            children: [
              const Icon(
                Icons.label_outline,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(l10n.classify, style: menuTextStyle)),
            ],
          ),
        ),
        MenuItemButton(
          style: menuItemStyle,
          onPressed: _hasUnread ? widget.onMarkRead : widget.onMarkUnread,
          child: Row(
            children: [
              Icon(
                _hasUnread
                    ? Icons.mark_chat_read_outlined
                    : Icons.mark_chat_unread_outlined,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _hasUnread ? l10n.markAsRead : l10n.markAsUnread,
                  style: menuTextStyle,
                ),
              ),
            ],
          ),
        ),
        if (!widget.conversation.isRoom && widget.conversation.peer != null)
          MenuItemButton(
            style: menuItemStyle,
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => InviteGroupModal(
                  contactName:
                      widget.conversation.peer?.displayName ??
                      l10n.strangerLabel,
                  contactId: widget.conversation.peer?.id,
                ),
              );
            },
            child: Row(
              children: [
                const Icon(
                  Icons.group_add_outlined,
                  size: 18,
                  color: AppColors.textPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.inviteToGroup, style: menuTextStyle)),
              ],
            ),
          ),
        // Mute Notification Submenu
        if (widget.conversation.isMutedNow())
          MenuItemButton(
            style: menuItemStyle,
            onPressed: () {
              widget.onMute(null);
              AppToast.show(context, l10n.toastMuteOff);
            },
            child: Row(
              children: [
                const Icon(
                  Icons.notifications_active_outlined,
                  size: 18,
                  color: AppColors.textPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(l10n.unmuteNotification, style: menuTextStyle),
                ),
              ],
            ),
          )
        else
          SubmenuButton(
            style: submenuStyle,
            menuStyle: submenuMenuStyle,
            menuChildren: [
              MenuItemButton(
                style: menuItemStyle,
                onPressed: () {
                  widget.onMute(60);
                  AppToast.show(context, l10n.toastMute1h);
                },
                child: Text(l10n.mute1h, style: menuTextStyle),
              ),
              MenuItemButton(
                style: menuItemStyle,
                onPressed: () {
                  widget.onMute(240);
                  AppToast.show(context, l10n.toastMute4h);
                },
                child: Text(l10n.mute4h, style: menuTextStyle),
              ),
              MenuItemButton(
                style: menuItemStyle,
                onPressed: () {
                  widget.onMute(480);
                  AppToast.show(context, l10n.toastMute8h);
                },
                child: Text(l10n.mute8h, style: menuTextStyle),
              ),
              MenuItemButton(
                style: menuItemStyle,
                onPressed: () {
                  widget.onMute(-1);
                  AppToast.show(context, l10n.toastMuteForever);
                },
                child: Text(l10n.muteForever, style: menuTextStyle),
              ),
            ],
            child: Row(
              children: [
                const Icon(
                  Icons.notifications_off_outlined,
                  size: 18,
                  color: AppColors.textPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(l10n.muteNotification, style: menuTextStyle),
                ),
              ],
            ),
          ),
        MenuItemButton(
          style: menuItemStyle,
          onPressed: () async {
            final hidden = await showHideConversationPinDialog(
              context,
              ref.read(currentAccountIdProvider),
            );
            if (!context.mounted) return;
            if (hidden) {
              widget.onHide();
              AppToast.show(context, l10n.toastHideSuccess);
            }
          },
          child: Row(
            children: [
              const Icon(
                Icons.visibility_off_outlined,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l10n.hideConversation, style: menuTextStyle),
              ),
            ],
          ),
        ),
        SubmenuButton(
          style: submenuStyle,
          menuStyle: submenuMenuStyle,
          menuChildren: [
            MenuItemButton(
              style: menuItemStyle,
              onPressed: () {
                AppToast.show(context, l10n.toastAutoDeleteOff);
              },
              child: Text(l10n.noAutoDelete, style: menuTextStyle),
            ),
            MenuItemButton(
              style: menuItemStyle,
              onPressed: () {
                AppToast.show(context, l10n.toastAutoDelete1d);
              },
              child: Text(l10n.autoDelete1d, style: menuTextStyle),
            ),
            MenuItemButton(
              style: menuItemStyle,
              onPressed: () {
                AppToast.show(context, l10n.toastAutoDelete7d);
              },
              child: Text(l10n.autoDelete7d, style: menuTextStyle),
            ),
            MenuItemButton(
              style: menuItemStyle,
              onPressed: () {
                AppToast.show(context, l10n.toastAutoDelete30d);
              },
              child: Text(l10n.autoDelete30d, style: menuTextStyle),
            ),
          ],
          child: Row(
            children: [
              const Icon(
                Icons.auto_delete_outlined,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l10n.autoDeleteMessages, style: menuTextStyle),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.divider),
        MenuItemButton(
          style: menuItemStyle,
          onPressed: () async {
            final confirmed = await showClearHistoryConfirmDialog(context);
            if (!context.mounted) return;
            if (confirmed) {
              widget.onClearHistory();
              AppToast.show(context, l10n.toastClearHistorySuccess);
            }
          },
          child: Row(
            children: [
              const Icon(
                Icons.cleaning_services_outlined,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l10n.clearChatHistoryMenu, style: menuTextStyle),
              ),
            ],
          ),
        ),
        MenuItemButton(
          style: menuItemStyle,
          onPressed: () async {
            final confirmed = await showDeleteConversationConfirmDialog(
              context,
            );
            if (!context.mounted) return;
            if (confirmed) {
              widget.onDelete();
              AppToast.show(context, l10n.toastDeleteSuccess);
            }
          },
          child: Row(
            children: [
              const Icon(Icons.delete_outline, size: 18, color: Colors.red),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.deleteConversationMenu,
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.divider),
        MenuItemButton(
          style: menuItemStyle,
          onPressed: () async {
            final confirmed = await showReportConversationConfirmDialog(
              context,
            );
            if (!context.mounted) return;
            if (confirmed) {
              AppToast.show(context, l10n.reportViolationSuccess);
            }
          },
          child: Row(
            children: [
              const Icon(
                Icons.report_problem_outlined,
                size: 18,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l10n.reportViolationMenu, style: menuTextStyle),
              ),
            ],
          ),
        ),
      ],
      child: _withSwipeActions(
        context,
        l10n,
        // RepaintBoundary để `toImageSync` chụp được đúng dòng này cho lớp phủ
        // nhấn giữ trên mobile.
        RepaintBoundary(
          key: _rowKey,
          child: Material(
            color: widget.selected ? AppColors.selected : AppColors.paneBg,
            child: GestureDetector(
              onLongPressStart: (details) {
                if (isSwipeActionsSupportedPlatform) {
                  _openLongPressOverlay(context, l10n);
                  return;
                }
                setState(() {
                  _tapPosition = details.localPosition;
                });
                _menuController.open(position: _tapPosition);
              },
              child: InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: widget.onTap,
                onSecondaryTapDown: (details) {
                  setState(() {
                    _tapPosition = details.localPosition;
                  });
                  _menuController.open(position: _tapPosition);
                },
                hoverColor: AppColors.hover,
                child: Container(
                  decoration: BoxDecoration(
                    border: widget.selected
                        ? const Border(
                            left: BorderSide(
                              color: AppColors.brandBlue,
                              width: 3,
                            ),
                          )
                        : null,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Feature 030 — Kho cá nhân có biểu tượng riêng thay vì
                      // avatar chữ cái: nó không phải một người, và người dùng
                      // nhận ra nó bằng hình dạng nhanh hơn đọc chữ.
                      if (widget.conversation.isSelf)
                        const _MyDocumentsAvatar()
                      else
                        AvatarWithPresence(
                          displayName: _title(context),
                          seed: _avatarSeed,
                          avatar: widget.conversation.avatar,
                          isOnline: _isOnline,
                          isVerified: widget.conversation.isVerified,
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _title(context),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: _hasUnread
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (widget.pinned) ...[
                                  const Icon(
                                    Icons.push_pin,
                                    size: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  _formatRelativeTime(
                                    context,
                                    widget.conversation.lastMessage.dateTime,
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _hasUnread
                                        ? AppColors.brandBlue
                                        : AppColors.textSecondary,
                                    fontWeight: _hasUnread
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      if (assignedTag != null) ...[
                                        TagIcon(
                                          color: assignedTag.color,
                                          size: const Size(14, 10),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Expanded(
                                        child: widget.isTyping
                                            ? Text(
                                                l10n.isTyping,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  color: AppColors.brandBlue,
                                                  fontStyle: FontStyle.italic,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              )
                                            : _LastMessagePreview(
                                                text: _preview(context),
                                                isUnread: _hasUnread,
                                                showMentionPrefix:
                                                    _hasUnread &&
                                                    widget.hasUnreadMention,
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (widget.conversation.isMutedNow()) ...[
                                  const Icon(
                                    Icons.notifications_off_outlined,
                                    size: 14,
                                    color: AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                _TrailingBadge(
                                  unreadCount: widget.conversation.unreadCount,
                                  muted: widget.conversation.isMutedNow(),
                                  hasUnreadMention:
                                      _hasUnread && widget.hasUnreadMention,
                                ),
                              ],
                            ),
                          ],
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
    );
  }

  /// Nhấn giữ trên mobile: dòng nổi lên trên nền mờ kèm menu ngữ cảnh (kiểu
  /// Zalo). Desktop giữ menu chuột phải vì ở đó chuột đã có sẵn lối vào nhanh.
  Future<void> _openLongPressOverlay(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final anchor = _captureRowAnchor();
    if (anchor == null) return;

    final isMuted = widget.conversation.isMutedNow();
    final action = await showConversationActionOverlay(
      context,
      anchor: anchor,
      items: [
        ConversationMenuItem(
          action: _hasUnread
              ? ConversationMenuAction.markRead
              : ConversationMenuAction.markUnread,
          icon: _hasUnread
              ? Icons.mark_chat_read_outlined
              : Icons.mark_chat_unread_outlined,
          label: _hasUnread ? l10n.markAsRead : l10n.markAsUnread,
        ),
        ConversationMenuItem(
          action: ConversationMenuAction.togglePin,
          icon: widget.pinned ? Icons.push_pin : Icons.push_pin_outlined,
          label: widget.pinned ? l10n.unpin : l10n.pin,
        ),
        ConversationMenuItem(
          action: isMuted
              ? ConversationMenuAction.unmute
              : ConversationMenuAction.mute,
          icon: isMuted
              ? Icons.notifications_active_outlined
              : Icons.notifications_off_outlined,
          label: isMuted ? l10n.unmuteNotification : l10n.muteNotification,
        ),
        ConversationMenuItem(
          action: ConversationMenuAction.moveToOther,
          icon: Icons.swap_horiz,
          label: widget.isMovedToKhac ? l10n.moveToPriority : l10n.moveToOther,
        ),
        ConversationMenuItem(
          action: ConversationMenuAction.hide,
          icon: Icons.visibility_off_outlined,
          label: l10n.hideConversation,
        ),
        ConversationMenuItem(
          action: ConversationMenuAction.delete,
          icon: Icons.delete_outline,
          label: l10n.deleteConversationMenu,
          isDestructive: true,
        ),
      ],
    );
    if (action == null || !context.mounted) return;

    await _runMenuAction(context, l10n, action);
  }

  /// Rect + ảnh chụp dòng để lớp phủ vẽ lại nó nổi trên nền mờ. `toImageSync`
  /// trả ảnh ngay trong frame hiện tại nên gọi thẳng trong handler long-press
  /// mà không nhấp nháy.
  BubbleAnchor? _captureRowAnchor() {
    final renderObject = _rowKey.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary || !renderObject.hasSize) {
      return null;
    }
    final offset = renderObject.localToGlobal(Offset.zero);
    final rect = offset & renderObject.size;

    ui.Image? snapshot;
    // Dòng đang hiện trên màn hình nên chắc chắn đã paint; vẫn phòng thủ để
    // một lần chụp lỗi không chặn cả menu.
    try {
      snapshot = renderObject.toImageSync(
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      );
    } catch (_) {
      snapshot = null;
    }
    return BubbleAnchor(rect: rect, snapshot: snapshot);
  }

  Future<void> _runMenuAction(
    BuildContext context,
    AppLocalizations l10n,
    ConversationMenuAction action,
  ) async {
    switch (action) {
      case ConversationMenuAction.markRead:
        widget.onMarkRead();
      case ConversationMenuAction.markUnread:
        widget.onMarkUnread();
      case ConversationMenuAction.togglePin:
        widget.onTogglePin();
      case ConversationMenuAction.moveToOther:
        widget.onToggleMoveToKhac();
      case ConversationMenuAction.unmute:
        widget.onMute(null);
        AppToast.show(context, l10n.toastMuteOff);
      case ConversationMenuAction.mute:
        final chosen = await showMuteDurationSheet(context);
        if (chosen == null || !context.mounted) return;
        widget.onMute(chosen.minutes);
        AppToast.show(context, chosen.toastMessage);
      case ConversationMenuAction.hide:
        final hidden = await showHideConversationPinDialog(
          context,
          ref.read(currentAccountIdProvider),
        );
        if (!hidden || !context.mounted) return;
        widget.onHide();
        AppToast.show(context, l10n.toastHideSuccess);
      case ConversationMenuAction.delete:
        final confirmed = await showDeleteConversationConfirmDialog(context);
        if (!confirmed || !context.mounted) return;
        widget.onDelete();
        AppToast.show(context, l10n.toastDeleteSuccess);
    }
  }

  /// Trên thiết bị cảm ứng, bọc dòng hội thoại để vuốt trái lộ hàng nút. Thứ tự
  /// Thêm → Xóa → Chưa đọc đặt hành động phá hủy vào GIỮA, nên vuốt hụt tới nút
  /// ngoài cùng không bao giờ chạm phải nút Xóa.
  Widget _withSwipeActions(
    BuildContext context,
    AppLocalizations l10n,
    Widget row,
  ) {
    if (!isSwipeActionsSupportedPlatform) return row;

    return ConversationSwipeActions(
      panelKey: widget.conversation.conversationId,
      actions: [
        SwipeAction(
          icon: Icons.more_horiz,
          label: l10n.swipeActionMore,
          background: SwipeActionColors.neutral,
          onPressed: () => ConversationOptionsSheet.show(
            context,
            conversation: widget.conversation,
            pinned: widget.pinned,
            isMovedToKhac: widget.isMovedToKhac,
            assignedTagId: widget.assignedTagId,
            onTogglePin: widget.onTogglePin,
            onToggleMoveToKhac: widget.onToggleMoveToKhac,
            onMute: widget.onMute,
            onHide: widget.onHide,
            onAssignTag: widget.onAssignTag,
            onClearHistory: widget.onClearHistory,
          ),
        ),
        SwipeAction(
          icon: Icons.delete_outline,
          label: l10n.swipeActionDelete,
          background: SwipeActionColors.destructive,
          onPressed: () async {
            final confirmed = await showDeleteConversationConfirmDialog(
              context,
            );
            if (!context.mounted) return;
            if (confirmed) {
              widget.onDelete();
              AppToast.show(context, l10n.toastDeleteSuccess);
            }
          },
        ),
        SwipeAction(
          icon: _hasUnread
              ? Icons.mark_chat_read_outlined
              : Icons.mark_chat_unread_outlined,
          label: _hasUnread ? l10n.swipeActionRead : l10n.swipeActionUnread,
          background: SwipeActionColors.safe,
          onPressed: _hasUnread ? widget.onMarkRead : widget.onMarkUnread,
        ),
      ],
      child: row,
    );
  }
}

/// Dòng xem trước tin cuối dưới tên hội thoại: một hàng, dài thì cắt "…".
///
/// Emoticon `:v` được vẽ thành biểu tượng như trong bong bóng chat, thay vì
/// hiện nguyên chữ.
class _LastMessagePreview extends StatelessWidget {
  const _LastMessagePreview({
    required this.text,
    required this.isUnread,
    required this.showMentionPrefix,
  });

  final String text;
  final bool isUnread;

  /// Có tin chưa đọc nhắc tới mình → thêm nhãn đỏ "[Nhắc đến bạn]" phía trước.
  final bool showMentionPrefix;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 13,
      color: isUnread ? AppColors.textPrimary : AppColors.textSecondary,
      fontWeight: isUnread ? FontWeight.w600 : FontWeight.w400,
    );
    return Text.rich(
      TextSpan(
        children: [
          if (showMentionPrefix)
            TextSpan(
              text: AppLocalizations.of(context)!.mentionedPrefix,
              style: const TextStyle(
                color: AppColors.unreadRed,
                fontWeight: FontWeight.w700,
              ),
            ),
          ...splitChompEmoticons(
            text,
            style: style,
            token: standaloneChompEmoticonPattern,
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

class _TrailingBadge extends StatelessWidget {
  const _TrailingBadge({
    required this.unreadCount,
    this.muted = false,
    this.hasUnreadMention = false,
  });

  final int unreadCount;
  final bool muted;
  final bool hasUnreadMention;

  @override
  Widget build(BuildContext context) {
    if (unreadCount > 0) {
      final label = unreadCount > 99 ? '99+' : '$unreadCount';
      final badgeColor = (muted && !hasUnreadMention)
          ? AppColors.textSecondary
          : AppColors.unreadRed;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        constraints: const BoxConstraints(minWidth: 20, minHeight: 18),
        decoration: BoxDecoration(
          color: badgeColor,
          borderRadius: BorderRadius.circular(10),
          // Bỏ bo tròn hoàn toàn nếu muốn hình chữ nhật, ở đây dùng bo 10 để ra hình capsule hoặc tròn
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
    return const SizedBox(width: 14);
  }
}

String _formatRelativeTime(BuildContext context, DateTime ts) {
  final l10n = AppLocalizations.of(context)!;
  final diff = DateTime.now().difference(ts);
  if (diff.inSeconds < 60) return l10n.justNow;
  if (diff.inMinutes < 60) return l10n.minutesAgo(diff.inMinutes);
  if (diff.inHours < 24) return l10n.hoursAgo(diff.inHours);
  if (diff.inDays == 1) return l10n.yesterday;
  if (diff.inDays < 7) return l10n.daysAgo(diff.inDays);
  final dd = ts.day.toString().padLeft(2, '0');
  final mm = ts.month.toString().padLeft(2, '0');
  return '$dd/$mm';
}

/// Feature 030 — Biểu tượng kho cá nhân trong danh sách hội thoại.
///
/// Cùng kích thước với [AvatarWithPresence] để hàng của kho không lệch so với
/// các hàng còn lại.
class _MyDocumentsAvatar extends StatelessWidget {
  const _MyDocumentsAvatar();

  static const double _size = 48;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        color: MyDocumentsIdentity.accent.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const Icon(
        MyDocumentsIdentity.icon,
        color: MyDocumentsIdentity.accent,
        size: 26,
      ),
    );
  }
}
