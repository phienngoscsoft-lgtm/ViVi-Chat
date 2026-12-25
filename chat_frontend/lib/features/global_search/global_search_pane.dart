import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../services/auth_storage.dart';

import '../../core/widgets/app_toast.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/group_hit.dart';
import '../../data/models/message_hit.dart';
import '../../data/models/message_search_filter.dart';
import '../../data/models/file_search_filter.dart';
import '../../data/models/user_summary.dart';
import '../../l10n/app_localizations.dart';
import '../../data/models/conversation_summary.dart';
import '../chat/state/conversation_ui_state.dart';
import '../chat/state/conversations_notifier.dart';
import '../chat/state/hidden_chat_pin_service.dart';
import '../chat/widgets/conversation_action_dialogs.dart';
import 'global_search_state.dart';
import 'recent_search_state.dart';
import 'widgets/contact_hit_tile.dart';
import 'widgets/group_hit_tile.dart';
import 'widgets/message_hit_tile.dart';
import 'widgets/search_empty.dart';
import 'widgets/recent_search_list.dart';
import 'widgets/global_search_sender_dropdown.dart';
import 'widgets/global_search_date_dropdown.dart';
import 'widgets/global_search_file_type_dropdown.dart';
import 'widgets/highlight_text.dart';
import 'widgets/time_format.dart';

/// Panel tìm kiếm tổng hợp (Zalo-style). Render INLINE trong cùng cột với
/// danh sách hội thoại — khi user bấm search trên cột trái thì panel này
/// thay thế hoàn toàn nội dung cột đó (không mở route mới, không full-screen).
/// Cột chat bên phải giữ nguyên.
///
/// Gồm:
///   - Search bar có nút clear + nút "Đóng" (gọi [onClose]).
///   - TabBar 4 tab: Tất cả / Liên hệ / Tin nhắn / File.
///   - Mỗi tab có content riêng — xem [_AllTabBody], [_ContactsTabBody],
///     [_MessagesTabBody], [_FilesTabBody].
///
/// Sau khi user chọn một hit (contact hoặc tin nhắn), panel tự đóng qua
/// [onClose] rồi điều hướng đến `/chat/:peerId`. Theo cảm nhận Zalo, một
/// tương tác = một kết quả, không giữ panel mở sau khi user đã chọn.
class GlobalSearchPane extends ConsumerStatefulWidget {
  const GlobalSearchPane({super.key, required this.onClose});

  /// Callback đóng panel — sender phải tự reset state (vd: set
  /// `searchPaneOpenProvider = false`).
  final VoidCallback onClose;

  @override
  ConsumerState<GlobalSearchPane> createState() => _GlobalSearchPaneState();
}

class _GlobalSearchPaneState extends ConsumerState<GlobalSearchPane>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _isPinUnlocked = false;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: SearchTab.values.length, vsync: this);
    _tab.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _onTabChanged() {
    if (_tab.indexIsChanging) return;
    ref
        .read(globalSearchControllerProvider.notifier)
        .setTab(SearchTab.values[_tab.index]);
  }

  /// Đưa người/nhóm vừa mở vào "Tìm gần đây". Không gọi với hội thoại ẩn: để
  /// lại tên ở đó là lộ hội thoại.
  void _rememberOpened(RecentSearch opened) =>
      unawaited(ref.read(recentSearchesProvider.notifier).remember(opened));

  void _clearQuery() {
    _input.clear();
    ref.read(globalSearchControllerProvider.notifier).clear();
    setState(() => _isPinUnlocked = false);
    _focus.requestFocus();
  }

  void _onQueryChanged(String query) async {
    ref.read(globalSearchControllerProvider.notifier).onQueryChanged(query);

    if (query.length == 4 && RegExp(r'^\d{4}$').hasMatch(query)) {
      final isMatch = await HiddenChatPinService.verifyPin(
        ref.read(currentAccountIdProvider),
        query,
      );
      if (isMatch && mounted) {
        setState(() {
          _isPinUnlocked = true;
        });
        return;
      }
    }
    if (_isPinUnlocked && mounted) {
      setState(() {
        _isPinUnlocked = false;
      });
    }
  }

  @override
  void dispose() {
    _tab.removeListener(_onTabChanged);
    _tab.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(globalSearchControllerProvider);

    return Material(
      color: AppColors.paneBg,
      child: Column(
        children: [
          _SearchHeader(
            input: _input,
            focus: _focus,
            onChanged: _onQueryChanged,
            onClear: _clearQuery,
            onClose: widget.onClose,
          ),
          if (!_isPinUnlocked) _SearchTabBar(controller: _tab),
          Expanded(
            child: _isPinUnlocked
                ? _HiddenConversationsBody(
                    onSelectConversation: _openChatForHiddenConv,
                  )
                : state.query.isEmpty
                ? RecentSearchList(onSelected: _openRecent)
                : TabBarView(
                    controller: _tab,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _AllTabBody(
                        state: state.tabFor(SearchTab.all),
                        query: state.query,
                        onSeeAllMessages: () =>
                            _tab.animateTo(SearchTab.messages.index),
                        onContactTap: _openChatForUser,
                        onGroupTap: _openChatForGroup,
                        onMessageTap: _openChatForHit,
                      ),
                      _ContactsTabBody(
                        state: state.tabFor(SearchTab.contacts),
                        query: state.query,
                        onTap: _openChatForUser,
                        onGroupTap: _openChatForGroup,
                      ),
                      _MessagesTabBody(
                        state: state.tabFor(SearchTab.messages),
                        query: state.query,
                        onTap: _openChatForHit,
                      ),
                      _FilesTabBody(
                        state: state.tabFor(SearchTab.files),
                        query: state.query,
                        onTap: _openChatForHit,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _openChatForUser(UserSummary user) async {
    final hiddenConversations = ref
        .read(conversationUiProvider)
        .hiddenConversations;
    if (hiddenConversations.contains(user.id)) {
      final verified = await showVerifyPinDialog(
        context,
        ref.read(currentAccountIdProvider),
      );
      if (!verified || !mounted) return;
    } else {
      _rememberOpened(
        RecentSearch(
          chatKey: user.id,
          name: user.displayName,
          avatar: user.avatar,
        ),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onClose();
        context.go('/chat/${user.id}', extra: user.displayName);
      }
    });
  }

  Future<void> _openChatForGroup(GroupHit group) async {
    final hiddenConversations = ref
        .read(conversationUiProvider)
        .hiddenConversations;
    if (hiddenConversations.contains(group.id)) {
      final verified = await showVerifyPinDialog(
        context,
        ref.read(currentAccountIdProvider),
      );
      if (!verified || !mounted) return;
    } else {
      _rememberOpened(
        RecentSearch(chatKey: group.id, name: group.name, avatar: group.avatar),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onClose();
        context.go('/chat/${group.id}', extra: group.name);
      }
    });
  }

  Future<void> _openChatForHit(MessageHit hit) async {
    final hiddenConversations = ref
        .read(conversationUiProvider)
        .hiddenConversations;
    if (hiddenConversations.contains(hit.peer.id)) {
      final verified = await showVerifyPinDialog(
        context,
        ref.read(currentAccountIdProvider),
      );
      if (!verified || !mounted) return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onClose();
        context.go('/chat/${hit.peer.id}', extra: hit.peer.displayName);
      }
    });
  }

  void _openRecent(RecentSearch entry) {
    _rememberOpened(entry);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onClose();
        context.go('/chat/${entry.chatKey}', extra: entry.name);
      }
    });
  }

  void _openChatForHiddenConv(ConversationSummary conv) {
    final peerId = conv.peer?.id ?? conv.conversationId;
    final title = conv.peer?.displayName ?? conv.name;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onClose();
        context.go('/chat/$peerId', extra: title);
      }
    });
  }
}

/// Header có TextField + nút clear + nút "Đóng".
class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.input,
    required this.focus,
    required this.onChanged,
    required this.onClear,
    required this.onClose,
  });

  final TextEditingController input;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      color: AppColors.paneBg,
      child: Row(
        children: [
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: input,
              builder: (context, value, _) {
                return TextField(
                  controller: input,
                  focusNode: focus,
                  onChanged: onChanged,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context)!.search,
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    suffixIcon: value.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: AppLocalizations.of(context)!.clearTooltip,
                            icon: const Icon(
                              Icons.cancel,
                              size: 20,
                              color: AppColors.textSecondary,
                            ),
                            onPressed: onClear,
                          ),
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.paneAltBg,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: AppColors.brandBlue,
                        width: 1,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onClose,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              minimumSize: const Size(48, 40),
            ),
            child: Text(
              AppLocalizations.of(context)!.close,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// TabBar với 4 tab giống Zalo: Tất cả / Liên hệ / Tin nhắn / File.
class _SearchTabBar extends StatelessWidget {
  const _SearchTabBar({required this.controller});

  final TabController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.paneBg,
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      child: TabBar(
        controller: controller,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        labelColor: AppColors.brandBlue,
        unselectedLabelColor: AppColors.textPrimary,
        indicatorColor: AppColors.brandBlue,
        indicatorSize: TabBarIndicatorSize.label,
        indicatorWeight: 2,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        labelPadding: const EdgeInsets.symmetric(horizontal: 12),
        tabs: [
          Tab(text: AppLocalizations.of(context)!.all),
          Tab(text: AppLocalizations.of(context)!.globalSearchTabContacts),
          Tab(text: AppLocalizations.of(context)!.messages),
          Tab(text: AppLocalizations.of(context)!.filesTab),
        ],
      ),
    );
  }
}

/// Header section "Liên hệ (N)" / "Tin nhắn (N)" — chữ in đậm, gắn count.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Text(
        '$label ($count)',
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

/// Body cho tab "Tất cả": gộp contacts + groups + messages thành 3 section, có nút
/// "Xem tất cả tin nhắn" → chuyển sang tab Tin nhắn.
class _AllTabBody extends ConsumerWidget {
  const _AllTabBody({
    required this.state,
    required this.query,
    required this.onSeeAllMessages,
    required this.onContactTap,
    required this.onGroupTap,
    required this.onMessageTap,
  });

  final TabState state;
  final String query;
  final VoidCallback onSeeAllMessages;
  final ValueChanged<UserSummary> onContactTap;
  final ValueChanged<GroupHit> onGroupTap;
  final ValueChanged<MessageHit> onMessageTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.loading && state.result.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null) {
      return SearchEmpty(
        title: AppLocalizations.of(context)!.globalSearchError,
        subtitle: state.error!,
      );
    }
    final r = state.result;
    if (r.isEmpty) return const SearchEmpty();

    final l10n = AppLocalizations.of(context)!;
    final hidden = ref.watch(conversationUiProvider).hiddenConversations;

    return ListView(
      children: [
        if (r.contacts.isNotEmpty) ...[
          _SectionHeader(
            label: l10n.globalSearchTabContacts,
            count: r.contacts.length,
          ),
          for (final u in r.contacts)
            ContactHitTile(
              user: u,
              query: query,
              isHidden: hidden.contains(u.id),
              onTap: () => onContactTap(u),
            ),
        ],
        if (r.groups.isNotEmpty) ...[
          _SectionHeader(label: l10n.group, count: r.groups.length),
          for (final g in r.groups)
            GroupHitTile(
              group: g,
              query: query,
              isHidden: hidden.contains(g.id),
              onTap: () => onGroupTap(g),
            ),
        ],
        if (r.messages.isNotEmpty) ...[
          _SectionHeader(label: l10n.messages, count: r.messages.length),
          for (final m in r.messages) ...[
            MessageHitTile(hit: m, query: query, onTap: () => onMessageTap(m)),
            const Divider(height: 1, indent: 72, color: AppColors.divider),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: onSeeAllMessages,
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.paneAltBg,
                  foregroundColor: AppColors.textPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                child: Text(
                  l10n.globalSearchSeeAllMessages,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Body cho tab "Liên hệ" — split thành 2 section: Cá nhân (DM users) và Nhóm.
class _ContactsTabBody extends ConsumerWidget {
  const _ContactsTabBody({
    required this.state,
    required this.query,
    required this.onTap,
    required this.onGroupTap,
  });

  final TabState state;
  final String query;
  final ValueChanged<UserSummary> onTap;
  final ValueChanged<GroupHit> onGroupTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.loading && state.result.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null) {
      return SearchEmpty(
        title: AppLocalizations.of(context)!.globalSearchError,
        subtitle: state.error!,
      );
    }
    final contacts = state.result.contacts;
    final groups = state.result.groups;
    if (contacts.isEmpty && groups.isEmpty) return const SearchEmpty();

    final l10n = AppLocalizations.of(context)!;
    final hidden = ref.watch(conversationUiProvider).hiddenConversations;

    return ListView(
      children: [
        if (contacts.isNotEmpty) ...[
          _SectionHeader(label: l10n.personal, count: contacts.length),
          for (final u in contacts)
            ContactHitTile(
              user: u,
              query: query,
              isHidden: hidden.contains(u.id),
              onTap: () => onTap(u),
            ),
          const SizedBox(height: 8),
        ],
        _SectionHeader(label: l10n.group, count: groups.length),
        if (groups.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              AppLocalizations.of(context)!.noMatchingGroups,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          )
        else
          for (final g in groups)
            GroupHitTile(
              group: g,
              query: query,
              isHidden: hidden.contains(g.id),
              onTap: () => onGroupTap(g),
            ),
      ],
    );
  }
}

/// Body cho tab "Tin nhắn" — list message hits + dòng filter (Người gửi /
/// Ngày gửi). Hiện tại filter mới ở mức UI: hiển thị chip dropdown, chưa wire
/// backend (server chưa nhận tham số filter). Khi mở dropdown hiện
/// snackbar "đang phát triển" — giữ chỗ cho iteration sau.
class _MessagesTabBody extends StatelessWidget {
  const _MessagesTabBody({
    required this.state,
    required this.query,
    required this.onTap,
  });

  final TabState state;
  final String query;
  final ValueChanged<MessageHit> onTap;

  @override
  Widget build(BuildContext context) {
    if (state.loading && state.result.isEmpty) {
      return Column(
        children: const [
          _MessagesFilterBar(),
          Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      );
    }
    if (state.error != null) {
      return Column(
        children: [
          const _MessagesFilterBar(),
          Expanded(
            child: SearchEmpty(
              title: AppLocalizations.of(context)!.globalSearchError,
              subtitle: state.error!,
            ),
          ),
        ],
      );
    }
    final messages = state.result.messages;
    if (messages.isEmpty) {
      return Column(
        children: const [
          _MessagesFilterBar(),
          Expanded(child: SearchEmpty()),
        ],
      );
    }
    return Column(
      children: [
        const _MessagesFilterBar(),
        Expanded(
          child: ListView.separated(
            itemCount: messages.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, indent: 72, color: AppColors.divider),
            itemBuilder: (context, i) {
              final m = messages[i];
              return MessageHitTile(
                hit: m,
                query: query,
                onTap: () => onTap(m),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Body cho tab "File" — hiển thị filter bar + danh sách tệp đính kèm.
class _FilesTabBody extends StatelessWidget {
  const _FilesTabBody({
    required this.state,
    required this.query,
    required this.onTap,
  });

  final TabState state;
  final String query;
  final ValueChanged<MessageHit> onTap;

  @override
  Widget build(BuildContext context) {
    if (state.loading && state.result.isEmpty) {
      return Column(
        children: const [
          _FilesFilterBar(),
          Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      );
    }
    if (state.error != null) {
      return Column(
        children: [
          const _FilesFilterBar(),
          Expanded(
            child: SearchEmpty(
              title: AppLocalizations.of(context)!.globalSearchError,
              subtitle: state.error!,
            ),
          ),
        ],
      );
    }
    final messages = state.result.messages;
    if (messages.isEmpty) {
      return Column(
        children: const [
          _FilesFilterBar(),
          Expanded(child: SearchEmpty()),
        ],
      );
    }
    return Column(
      children: [
        const _FilesFilterBar(),
        Expanded(
          child: ListView.separated(
            itemCount: messages.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, indent: 72, color: AppColors.divider),
            itemBuilder: (context, i) {
              final m = messages[i];
              return _FileHitTile(hit: m, query: query, onTap: () => onTap(m));
            },
          ),
        ),
      ],
    );
  }
}

/// Filter bar giữ 1-HÀNG kiểu Zalo: `Lọc theo:` + 2 chip. Cột hội thoại trong
/// app này cố định 340px, có thể không đủ chỗ cùng hàng → bọc [Row] trong
/// [SingleChildScrollView] để khi chật scroll ngang thay vì xuống dòng. Chip
/// cũng được compact (icon 14, font 12, padding 8/5) cho dày hơn Zalo PC một
/// chút để fit chiều ngang thường gặp.
///
/// Khi user áp dụng filter, chip đổi nhãn thành giá trị đang chọn + bo viền
/// brand-blue để báo "đang active". Tap chip có filter → mở lại dialog với
/// state hiện tại để user chỉnh hoặc xoá.
class _MessagesFilterBar extends ConsumerStatefulWidget {
  const _MessagesFilterBar();

  @override
  ConsumerState<_MessagesFilterBar> createState() => _MessagesFilterBarState();
}

class _MessagesFilterBarState extends ConsumerState<_MessagesFilterBar> {
  final _senderLink = LayerLink();
  final _dateLink = LayerLink();
  OverlayEntry? _senderOverlay;
  OverlayEntry? _dateOverlay;

  @override
  void dispose() {
    _senderOverlay?.remove();
    _senderOverlay = null;
    _dateOverlay?.remove();
    _dateOverlay = null;
    super.dispose();
  }

  void _closeSender() {
    _senderOverlay?.remove();
    _senderOverlay = null;
    if (mounted) setState(() {});
  }

  void _closeDate() {
    _dateOverlay?.remove();
    _dateOverlay = null;
    if (mounted) setState(() {});
  }

  void _toggleSender(
    MessageSearchFilter current,
    GlobalSearchController controller,
  ) {
    if (_senderOverlay != null) {
      _closeSender();
    } else {
      _closeDate();
      _senderOverlay = OverlayEntry(
        builder: (_) => GlobalSearchSenderDropdown(
          layerLink: _senderLink,
          selectedSenderId: current.senderId,
          onSelected: (result) {
            controller.setMessageFilter(
              result.isCleared
                  ? current.copyWithSender(null, null)
                  : current.copyWithSender(
                      result.senderId,
                      result.senderDisplayName,
                    ),
            );
            _closeSender();
          },
          onClose: _closeSender,
        ),
      );
      Overlay.of(context).insert(_senderOverlay!);
      setState(() {});
    }
  }

  void _toggleDate(
    MessageSearchFilter current,
    GlobalSearchController controller,
  ) {
    if (_dateOverlay != null) {
      _closeDate();
    } else {
      _closeSender();
      _dateOverlay = OverlayEntry(
        builder: (_) => GlobalSearchDateDropdown(
          layerLink: _dateLink,
          initialFrom: current.from,
          initialTo: current.to,
          onConfirm: (result) {
            controller.setMessageFilter(
              result.isCleared
                  ? current.copyWithDateRange(null, null)
                  : current.copyWithDateRange(result.from, result.to),
            );
            _closeDate();
          },
          onClose: _closeDate,
        ),
      );
      Overlay.of(context).insert(_dateOverlay!);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(
      globalSearchControllerProvider.select((s) => s.messageFilter),
    );
    final controller = ref.read(globalSearchControllerProvider.notifier);
    final l10n = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          const _FilterLabel(),
          const SizedBox(width: 6),
          CompositedTransformTarget(
            link: _senderLink,
            child: _FilterChip(
              icon: Icons.person_outline,
              label: filter.hasSender
                  ? (filter.senderDisplayName ?? l10n.sender)
                  : l10n.sender,
              selected: filter.hasSender || _senderOverlay != null,
              onTap: () => _toggleSender(filter, controller),
            ),
          ),
          const SizedBox(width: 6),
          CompositedTransformTarget(
            link: _dateLink,
            child: _FilterChip(
              icon: Icons.calendar_today_outlined,
              label: filter.hasDateRange
                  ? _formatRange(filter.from!, filter.to!)
                  : l10n.dateSent,
              selected: filter.hasDateRange || _dateOverlay != null,
              onTap: () => _toggleDate(filter, controller),
            ),
          ),
        ],
      ),
    );
  }
}

/// Filter bar tab File — cùng layout.
class _FilesFilterBar extends ConsumerStatefulWidget {
  const _FilesFilterBar();

  @override
  ConsumerState<_FilesFilterBar> createState() => _FilesFilterBarState();
}

class _FilesFilterBarState extends ConsumerState<_FilesFilterBar> {
  final _typeLink = LayerLink();
  final _dateLink = LayerLink();
  OverlayEntry? _typeOverlay;
  OverlayEntry? _dateOverlay;

  @override
  void dispose() {
    _typeOverlay?.remove();
    _typeOverlay = null;
    _dateOverlay?.remove();
    _dateOverlay = null;
    super.dispose();
  }

  void _closeType() {
    _typeOverlay?.remove();
    _typeOverlay = null;
    if (mounted) setState(() {});
  }

  void _closeDate() {
    _dateOverlay?.remove();
    _dateOverlay = null;
    if (mounted) setState(() {});
  }

  void _toggleType(
    FileSearchFilter current,
    GlobalSearchController controller,
  ) {
    if (_typeOverlay != null) {
      _closeType();
    } else {
      _closeDate();
      _typeOverlay = OverlayEntry(
        builder: (_) => GlobalSearchFileTypeDropdown(
          layerLink: _typeLink,
          selectedType: current.fileType,
          onSelected: (type) {
            controller.setFileFilter(current.copyWithFileType(type));
            _closeType();
          },
          onClose: _closeType,
        ),
      );
      Overlay.of(context).insert(_typeOverlay!);
      setState(() {});
    }
  }

  void _toggleDate(
    FileSearchFilter current,
    GlobalSearchController controller,
  ) {
    if (_dateOverlay != null) {
      _closeDate();
    } else {
      _closeType();
      _dateOverlay = OverlayEntry(
        builder: (_) => GlobalSearchDateDropdown(
          layerLink: _dateLink,
          initialFrom: current.from,
          initialTo: current.to,
          onConfirm: (result) {
            controller.setFileFilter(
              result.isCleared
                  ? current.copyWithDateRange(null, null)
                  : current.copyWithDateRange(result.from, result.to),
            );
            _closeDate();
          },
          onClose: _closeDate,
        ),
      );
      Overlay.of(context).insert(_dateOverlay!);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(
      globalSearchControllerProvider.select((s) => s.fileFilter),
    );
    final controller = ref.read(globalSearchControllerProvider.notifier);
    final l10n = AppLocalizations.of(context)!;
    final hasType = filter.hasFileType;
    final hasDate = filter.hasDateRange;

    final typeLabel = hasType
        ? filter.fileType!.toUpperCase()
        : l10n.globalSearchFilterFileType;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          const _FilterLabel(),
          const SizedBox(width: 6),
          CompositedTransformTarget(
            link: _typeLink,
            child: _FilterChip(
              icon: Icons.description_outlined,
              label: typeLabel,
              selected: hasType || _typeOverlay != null,
              onTap: () => _toggleType(filter, controller),
            ),
          ),
          const SizedBox(width: 6),
          CompositedTransformTarget(
            link: _dateLink,
            child: _FilterChip(
              icon: Icons.calendar_today_outlined,
              label: hasDate
                  ? _formatRange(filter.from!, filter.to!)
                  : l10n.dateSent,
              selected: hasDate || _dateOverlay != null,
              onTap: () => _toggleDate(filter, controller),
            ),
          ),
        ],
      ),
    );
  }
}

class FileIconInfo {
  final IconData icon;
  final Color iconColor;
  final Color bgColor;

  const FileIconInfo({
    required this.icon,
    required this.iconColor,
    required this.bgColor,
  });
}

FileIconInfo _getFileIconInfo(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.pdf')) {
    return const FileIconInfo(
      icon: Icons.picture_as_pdf,
      iconColor: Color(0xFFE53935), // Red
      bgColor: Color(0xFFFFEBEE),
    );
  }
  if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
    return const FileIconInfo(
      icon: Icons.description,
      iconColor: Color(0xFF1E88E5), // Blue
      bgColor: Color(0xFFE3F2FD),
    );
  }
  if (lower.endsWith('.xls') ||
      lower.endsWith('.xlsx') ||
      lower.endsWith('.csv')) {
    return const FileIconInfo(
      icon: Icons.table_chart,
      iconColor: Color(0xFF43A047), // Green
      bgColor: Color(0xFFE8F5E9),
    );
  }
  if (lower.endsWith('.ppt') || lower.endsWith('.pptx')) {
    return const FileIconInfo(
      icon: Icons.slideshow,
      iconColor: Color(0xFFFB8C00), // Orange/Amber
      bgColor: Color(0xFFFFF3E0),
    );
  }
  if (lower.endsWith('.zip') ||
      lower.endsWith('.rar') ||
      lower.endsWith('.7z') ||
      lower.endsWith('.tar') ||
      lower.endsWith('.gz')) {
    return const FileIconInfo(
      icon: Icons.folder_zip,
      iconColor: Color(0xFFFB8C00), // Orange
      bgColor: Color(0xFFFFF3E0),
    );
  }
  if (lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.webp')) {
    return const FileIconInfo(
      icon: Icons.image,
      iconColor: Color(0xFF00ACC1), // Cyan
      bgColor: Color(0xFFE0F7FA),
    );
  }
  // Mặc định
  return const FileIconInfo(
    icon: Icons.insert_drive_file,
    iconColor: Color(0xFF757575), // Grey
    bgColor: Color(0xFFF5F5F5),
  );
}

class _FileHitTile extends StatelessWidget {
  const _FileHitTile({
    required this.hit,
    required this.query,
    required this.onTap,
  });

  final MessageHit hit;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final timeLabel = formatHitTime(hit.dateTime);
    final sender = hit.senderIsMe ? l10n.you : hit.senderDisplayName;
    final chatName = hit.peer.displayName;
    final info = _getFileIconInfo(hit.snippet);

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: info.bgColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(info.icon, color: info.iconColor, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  HighlightText(
                    text: hit.snippet,
                    query: query,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$sender • $chatName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              timeLabel,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Format `dd/MM` cho cùng năm, `dd/MM/yy` khi khác năm — đủ ngắn để fit chip
/// trong cột hẹp.
String _formatRange(DateTime from, DateTime to) {
  String two(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final sameYear = from.year == to.year && to.year == now.year;
  String fmt(DateTime d) => sameYear
      ? '${two(d.day)}/${two(d.month)}'
      : '${two(d.day)}/${two(d.month)}/${(d.year % 100).toString().padLeft(2, '0')}';
  return '${fmt(from)} - ${fmt(to)}';
}

class _FilterLabel extends StatelessWidget {
  const _FilterLabel();

  @override
  Widget build(BuildContext context) {
    return Text(
      AppLocalizations.of(context)!.filterBy,
      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// `true` khi filter đang được áp dụng — chip đổi sang viền + nền + chữ
  /// brand-blue để báo cho user biết bộ lọc đang active.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? AppColors.brandBlueSoft : AppColors.paneBg;
    final border = selected ? AppColors.brandBlue : AppColors.divider;
    final fg = selected ? AppColors.brandBlue : AppColors.textPrimary;
    final iconColor = selected ? AppColors.brandBlue : AppColors.textSecondary;

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        // Compact để 2 chip + label cùng vừa trong cột 340px (Zalo PC clone).
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: fg,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down, size: 14, color: iconColor),
          ],
        ),
      ),
    );
  }
}

void _showComingSoon(BuildContext context, String label) {
  AppToast.show(
    context,
    AppLocalizations.of(context)!.featureComingSoon(label),
  );
}

class _HiddenConversationsBody extends ConsumerWidget {
  const _HiddenConversationsBody({required this.onSelectConversation});

  final void Function(ConversationSummary conv) onSelectConversation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final uiState = ref.watch(conversationUiProvider);
    final allConvs = ref.watch(conversationsProvider).valueOrNull ?? [];

    final hiddenConvs = allConvs.where((c) {
      return uiState.hiddenConversations.contains(c.conversationId) ||
          (c.peer != null && uiState.hiddenConversations.contains(c.peer!.id));
    }).toList();

    if (hiddenConvs.isEmpty) {
      return Center(
        child: Text(
          l10n.searchNoResultsFound,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

    return ListView(
      children: [
        _SectionHeader(
          label: l10n.hiddenConversationsSection,
          count: hiddenConvs.length,
        ),
        for (final conv in hiddenConvs) ...[
          ListTile(
            leading: Icon(
              conv.type == 'room' ? Icons.group : Icons.person,
              color: AppColors.brandBlue,
            ),
            title: Text(
              conv.peer?.displayName ?? conv.name ?? conv.conversationId,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              conv.lastMessage.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              icon: const Icon(
                Icons.visibility_outlined,
                size: 20,
                color: AppColors.brandBlue,
              ),
              tooltip: l10n.unhideConversation,
              onPressed: () async {
                final confirm = await showUnhideConversationConfirmDialog(
                  context,
                );
                if (!context.mounted || !confirm) return;
                await ref
                    .read(conversationUiProvider.notifier)
                    .unhideConversationLocally(conv.conversationId);
                if (conv.peer != null) {
                  await ref
                      .read(conversationUiProvider.notifier)
                      .unhideConversationLocally(conv.peer!.id);
                }
                if (context.mounted) {
                  AppToast.show(context, l10n.toastUnhideSuccess);
                }
              },
            ),
            onTap: () => onSelectConversation(conv),
          ),
          const Divider(height: 1, color: AppColors.divider),
        ],
      ],
    );
  }
}
