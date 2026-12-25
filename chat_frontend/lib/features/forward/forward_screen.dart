import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/layout/responsive.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/status_bar_style.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/message_repository.dart';
import '../../data/room_repository.dart';
import '../chat/state/conversations_notifier.dart';
import '../../data/models/avatar.dart';
import '../../data/models/conversation_summary.dart';
import '../../data/models/forward_request.dart';
import '../../data/models/message.dart';
import '../../data/models/user_summary.dart';
import '../../data/models/user_tag.dart';
import '../../data/user_repository.dart';
import '../../core/utils/tag_localization.dart';
import '../../l10n/app_localizations.dart';
import '../chat/state/tags_notifier.dart';
import '../chat/widgets/avatar_with_presence.dart';
import '../../core/errors/user_facing_error.dart';
import 'widgets/forward_content_preview.dart';

enum ForwardTab { recent, groups }

/// Màn chọn người nhận khi forward (US4 — Zalo-aligned multi-recipient).
///
/// Giao diện mô phỏng Zalo PC:
///  - Hộp thoại Dialog nổi giữa màn hình trên Desktop (Wide layout).
///  - Tab bar: Gần đây (Recent), Nhóm (Groups) & dropdown Phân loại (Labels).
///  - Ô tìm kiếm text.
///  - Checkbox tròn, hiển thị avatar và tên hiển thị.
///  - Dưới cùng: khung xem trước nội dung (kèm công tắc "Đính kèm mô tả" khi có
///    ảnh/tệp mang chữ) và ô nhập lời nhắn.
///  - Hai nút góc dưới cùng bên phải: Hủy và Chia sẻ.
class ForwardScreen extends ConsumerStatefulWidget {
  const ForwardScreen({super.key, required this.messages});

  final List<ChatMessage> messages;

  @override
  ConsumerState<ForwardScreen> createState() => _ForwardScreenState();
}

class _ForwardScreenState extends ConsumerState<ForwardScreen> {
  static const _debounce = Duration(milliseconds: 300);

  /// Dưới mức này, đủ các phần cố định thì danh sách người nhận còn chưa tới hai
  /// dòng.
  static const double _minHeightForContentPreview = 480;
  final _searchCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  Timer? _debounceTimer;
  int _searchSeq = 0;

  /// Tab hiện tại
  ForwardTab _activeTab = ForwardTab.recent;

  /// Id thẻ phân loại đang lọc (null = Tất cả)
  String? _selectedTagId;

  /// userIds đã tick.
  final Set<String> _selectedRecipients = {};

  /// conversationId (roomId) của các nhóm đã tick.
  final Set<String> _selectedRooms = {};

  /// Map cache info user theo id (lấy từ conversations list + search) — dùng để
  /// hiển thị chip preview ở footer dù user đã được tick từ nguồn nào.
  final Map<String, _RecipientInfo> _recipientCache = {};

  /// Kết quả search hiện tại; null = đang ở chế độ list hội thoại.
  List<UserSummary>? _searchResults;
  bool _isSearching = false;
  bool _isSending = false;

  /// Gửi kèm chữ gốc của ảnh/video/tệp hay chỉ gửi tệp.
  bool _includeCaption = true;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String text) {
    _debounceTimer?.cancel();
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchResults = null;
        _isSearching = false;
      });
      return;
    }
    _debounceTimer = Timer(_debounce, () => _runSearch(trimmed));
  }

  Future<void> _runSearch(String query) async {
    final mySeq = ++_searchSeq;
    setState(() => _isSearching = true);
    try {
      final users = await ref.read(userRepositoryProvider).search(query);
      if (!mounted || mySeq != _searchSeq) return;
      for (final u in users) {
        _recipientCache[u.id] = _RecipientInfo(
          id: u.id,
          displayName: u.displayName,
          username: u.username,
          avatar: u.avatar,
        );
      }
      setState(() {
        _searchResults = users;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted || mySeq != _searchSeq) return;
      setState(() {
        _searchResults = const [];
        _isSearching = false;
      });
    }
  }

  void _toggleRecipient(_RecipientInfo info) {
    setState(() {
      _recipientCache[info.id] = info;
      if (!_selectedRecipients.add(info.id)) {
        _selectedRecipients.remove(info.id);
      }
    });
  }

  void _toggleRoom(String roomId) {
    setState(() {
      if (!_selectedRooms.add(roomId)) {
        _selectedRooms.remove(roomId);
      }
    });
  }

  Future<void> _send() async {
    if ((_selectedRecipients.isEmpty && _selectedRooms.isEmpty) || _isSending) {
      return;
    }
    setState(() => _isSending = true);
    final l10n = AppLocalizations.of(context)!;
    try {
      final request = ForwardRequest(
        messageIds: widget.messages.map((m) => m.id).toList(growable: false),
        recipientUserIds: _selectedRecipients.toList(growable: false),
        recipientRoomIds: _selectedRooms.toList(growable: false),
        clientBatchId: 'fwd-${DateTime.now().microsecondsSinceEpoch}',
        includeCaption: _includeCaption,
      );
      final res = await ref.read(messageRepositoryProvider).forward(request);

      // Gửi mô tả (lời nhắn) dưới dạng tin nhắn riêng biệt tới từng nơi nhận.
      final desc = _descCtrl.text.trim();
      if (desc.isNotEmpty) {
        for (final recipientId in _selectedRecipients) {
          try {
            await ref.read(messageRepositoryProvider).sendDm(recipientId, desc);
          } catch (e) {
            debugPrint('Failed to send description to $recipientId: $e');
          }
        }
        for (final roomId in _selectedRooms) {
          try {
            await ref
                .read(roomRepositoryProvider)
                .sendRoomMessage(roomId, desc);
          } catch (e) {
            debugPrint('Failed to send description to room $roomId: $e');
          }
        }
      }

      // Đẩy mọi cuộc trò chuyện vừa được chia sẻ lên đầu danh sách. DM khớp
      // theo peer userId, nhóm khớp theo conversationId (roomId).
      final forwardedPreview = forwardPreviewText(
        l10n,
        widget.messages,
        includeCaption: _includeCaption,
      );
      final bumpPreview = desc.isNotEmpty
          ? desc
          : (forwardedPreview.isNotEmpty ? forwardedPreview : l10n.forwardTag);
      ref
          .read(conversationsProvider.notifier)
          .bumpConversationsToTop(
            [..._selectedRecipients, ..._selectedRooms],
            ts: DateTime.now().millisecondsSinceEpoch,
            previewText: bumpPreview,
          );

      if (!mounted) return;
      final n = _selectedRecipients.length + _selectedRooms.length;
      Navigator.of(context).pop(res);
      AppToast.show(context, AppLocalizations.of(context)!.forwardedToCount(n));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      showErrorToast(
        context,
        e,
        action: AppLocalizations.of(context)!.forwardFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = !usesMobileUi(context);

    Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header
        _buildHeader(context),
        const Divider(height: 1),

        // Search Bar & Tabs Row
        _buildSearchBarAndTabs(context),
        const Divider(height: 1),

        // List Area
        Expanded(child: _buildListArea(context)),
        const Divider(height: 1),

        // Bottom Message Preview & Description Box
        _buildBottomPreviewAndDesc(
          context,
          showContentPreview: !_isCrampedByKeyboard(context),
        ),
        const Divider(height: 1),

        // Footer Actions
        _buildFooter(context),
      ],
    );

    if (wide) {
      return Scaffold(
        backgroundColor: Colors.black.withValues(alpha: 0.4),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, maxHeight: 660),
            child: Material(
              color: AppColors.paneBg,
              borderRadius: BorderRadius.circular(8),
              elevation: 8,
              clipBehavior: Clip.antiAlias,
              child: content,
            ),
          ),
        ),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: darkStatusBarIcons,
      child: Scaffold(
        backgroundColor: AppColors.paneBg,
        body: SafeArea(child: content),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Text(
            AppLocalizations.of(context)!.share,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            color: AppColors.textSecondary,
            onPressed: () => context.pop(),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            splashRadius: 18,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBarAndTabs(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Search Input
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context)!.searchHintDots,
              prefixIcon: const Icon(
                Icons.search,
                size: 18,
                color: AppColors.textSecondary,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(
                  color: AppColors.brandBlue,
                  width: 1.5,
                ),
              ),
              fillColor: AppColors.paneAltBg,
              filled: true,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        ),
        // Tabs
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              _buildTabButton(
                ForwardTab.recent,
                AppLocalizations.of(context)!.recentTab,
              ),
              _buildTabButton(
                ForwardTab.groups,
                AppLocalizations.of(context)!.groupsTab,
              ),
              const Spacer(),
              _buildLabelsDropdown(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabButton(ForwardTab tab, String text) {
    final active = _activeTab == tab;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () {
        setState(() {
          _activeTab = tab;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? AppColors.brandBlue : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: active ? AppColors.brandBlue : AppColors.textSecondary,
            fontWeight: active ? FontWeight.bold : FontWeight.normal,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildLabelsDropdown() {
    final l10n = AppLocalizations.of(context)!;
    final tags = ref.watch(tagsProvider).valueOrNull ?? const <UserTag>[];
    final selectedTag = tags.where((t) => t.id == _selectedTagId).firstOrNull;

    return PopupMenuButton<String?>(
      onSelected: (tagId) {
        setState(() {
          _selectedTagId = tagId;
        });
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              selectedTag != null
                  ? '${l10n.filtering}: ${getLocalizedTagName(context, selectedTag.name)}'
                  : l10n.classify,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const Icon(
              Icons.arrow_drop_down,
              size: 18,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
      itemBuilder: (context) {
        return [
          PopupMenuItem<String?>(
            value: null,
            child: Text(
              l10n.all,
              style: TextStyle(
                fontWeight: _selectedTagId == null
                    ? FontWeight.bold
                    : FontWeight.normal,
              ),
            ),
          ),
          ...tags.map((tag) {
            return PopupMenuItem<String?>(
              value: tag.id,
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tag.color,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    getLocalizedTagName(context, tag.name),
                    style: TextStyle(
                      fontWeight: _selectedTagId == tag.id
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            );
          }),
        ];
      },
    );
  }

  Widget _buildListArea(BuildContext context) {
    final conversationsAsync = ref.watch(conversationsProvider);
    final hasSearch = _searchResults != null;

    return conversationsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text(
          AppLocalizations.of(
            context,
          )!.adminLoadListFailed(friendlyErrorMessage(e)),
        ),
      ),
      data: (allItems) {
        if (_activeTab == ForwardTab.groups) {
          // Lọc danh sách nhóm (Room)
          var groups = allItems.where((c) => c.isRoom).toList();
          if (_selectedTagId != null) {
            groups = groups
                .where((c) => c.assignedTagId == _selectedTagId)
                .toList();
          }
          if (hasSearch && _searchCtrl.text.trim().isNotEmpty) {
            final query = _searchCtrl.text.trim().toLowerCase();
            groups = groups
                .where((c) => (c.name ?? '').toLowerCase().contains(query))
                .toList();
          }

          if (groups.isEmpty) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  AppLocalizations.of(context)!.noGroups,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            );
          }

          return ListView.builder(
            itemCount: groups.length,
            itemBuilder: (context, i) => _buildRoomRow(groups[i]),
          );
        }

        // Lọc danh sách DM (Recent và Friends)
        if (hasSearch) {
          if (_isSearching) {
            return const Center(child: CircularProgressIndicator());
          }
          final results = _searchResults!;
          if (results.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  AppLocalizations.of(
                    context,
                  )!.noOneMatches(_searchCtrl.text.trim()),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
            );
          }
          return ListView.builder(
            itemCount: results.length,
            itemBuilder: (context, i) {
              final u = results[i];
              final info = _RecipientInfo(
                id: u.id,
                displayName: u.displayName,
                username: u.username,
                avatar: u.avatar,
              );
              return _buildRecipientRow(info);
            },
          );
        }

        // Lấy danh sách DM thường
        var dms = allItems.where((c) => !c.isRoom && c.peer != null).toList();
        if (_selectedTagId != null) {
          dms = dms.where((c) => c.assignedTagId == _selectedTagId).toList();
        }

        if (dms.isEmpty) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                AppLocalizations.of(context)!.noConversations,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          );
        }

        return ListView.builder(
          itemCount: dms.length,
          itemBuilder: (context, i) {
            final c = dms[i];
            final peer = c.peerWithAvatar!;
            final info = _RecipientInfo(
              id: peer.id,
              displayName: peer.displayName,
              username: peer.username,
              avatar: peer.avatar,
            );
            _recipientCache[info.id] = info;
            return _buildRecipientRow(info);
          },
        );
      },
    );
  }

  Widget _buildRecipientRow(_RecipientInfo info) {
    final selected = _selectedRecipients.contains(info.id);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => _toggleRecipient(info),
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            _CheckCircle(selected: selected),
            const SizedBox(width: 12),
            AvatarWithPresence(
              displayName: info.displayName,
              seed: info.id,
              avatar: info.avatar,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                info.displayName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomRow(ConversationSummary room) {
    final roomName = room.name ?? AppLocalizations.of(context)!.groupChat;
    final selected = _selectedRooms.contains(room.conversationId);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => _toggleRoom(room.conversationId),
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            _CheckCircle(selected: selected),
            const SizedBox(width: 12),
            AvatarWithPresence(
              displayName: roomName,
              seed: room.conversationId,
              avatar: room.avatar,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    roomName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (room.memberCount != null)
                    Text(
                      AppLocalizations.of(
                        context,
                      )!.memberCount(room.memberCount!),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Bàn phím mở trên điện thoại nhỏ chỉ chừa chỗ cho danh sách và ô đang gõ;
  /// khung xem trước tạm ẩn, đóng bàn phím là hiện lại.
  bool _isCrampedByKeyboard(BuildContext context) {
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final visibleHeight = MediaQuery.sizeOf(context).height - keyboardHeight;
    return keyboardHeight > 0 && visibleHeight < _minHeightForContentPreview;
  }

  Widget _buildBottomPreviewAndDesc(
    BuildContext context, {
    required bool showContentPreview,
  }) {
    return Container(
      color: AppColors.paneAltBg,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Ẩn bằng Visibility để ô nhập phía dưới giữ nguyên vị trí trong cây —
          // bỏ hẳn phần tử thì ô nhập dựng lại và bàn phím đóng ngay khi vừa mở.
          Visibility(
            visible: showContentPreview,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ForwardContentPreview(
                messages: widget.messages,
                includeCaption: _includeCaption,
                onIncludeCaptionChanged: (value) =>
                    setState(() => _includeCaption = value),
              ),
            ),
          ),
          // Description input field
          TextField(
            controller: _descCtrl,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context)!.addNoteHint,
              hintStyle: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
              border: UnderlineInputBorder(
                borderSide: BorderSide(color: AppColors.divider),
              ),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: AppColors.divider),
              ),
              focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: AppColors.brandBlue, width: 1.5),
              ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final isEnabled =
        (_selectedRecipients.isNotEmpty || _selectedRooms.isNotEmpty) &&
        !_isSending;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // Cancel
          ElevatedButton(
            onPressed: () => context.pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF1F2F4),
              foregroundColor: AppColors.textPrimary,
              elevation: 0,
              shadowColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.cancel,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          // Share
          ElevatedButton(
            onPressed: isEnabled ? _send : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              shadowColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            child: _isSending
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Text(
                    AppLocalizations.of(context)!.share,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: isEnabled ? Colors.white : Colors.white54,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RecipientInfo {
  final String id;
  final String displayName;
  final String username;
  final Avatar? avatar;
  const _RecipientInfo({
    required this.id,
    required this.displayName,
    required this.username,
    this.avatar,
  });
}

class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.brandBlue : Colors.transparent,
        border: Border.all(
          color: selected ? AppColors.brandBlue : AppColors.textSecondary,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check, size: 12, color: Colors.white)
          : null,
    );
  }
}
