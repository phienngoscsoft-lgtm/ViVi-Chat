import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/conversation_summary.dart';
import '../../../l10n/app_localizations.dart';
import '../../chat/state/conversation_ui_state.dart';
import '../../chat/state/conversations_notifier.dart';
import '../../chat/widgets/avatar_with_presence.dart';
import '../recent_search_state.dart';
import 'search_empty.dart';

/// Nội dung panel tìm kiếm khi ô nhập còn trống, kiểu Zalo: những người và nhóm
/// vừa mở từ ô tìm kiếm, hoặc lời gợi ý [SearchInitial] nếu chưa có ai.
class RecentSearchList extends ConsumerWidget {
  const RecentSearchList({super.key, required this.onSelected});

  final ValueChanged<RecentSearch> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = _visibleEntries(ref);
    if (entries.isEmpty) return const SearchInitial();

    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Text(
            AppLocalizations.of(context)!.globalSearchRecentTitle,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        for (final entry in entries)
          _RecentSearchTile(
            key: ValueKey('recent_search_${entry.chatKey}'),
            entry: entry,
            onTap: () => onSelected(entry),
            onRemove: () =>
                ref.read(recentSearchesProvider.notifier).forget(entry.chatKey),
          ),
      ],
    );
  }

  /// Các mục được phép hiện, kèm tên và ảnh mới nhất.
  List<RecentSearch> _visibleEntries(WidgetRef ref) {
    final stored = ref.watch(recentSearchesProvider).valueOrNull ?? const [];
    if (stored.isEmpty) return const [];

    final hidden = ref.watch(conversationUiProvider).hiddenConversations;
    final conversationByChatKey = {
      for (final conversation
          in ref.watch(conversationsProvider).valueOrNull ??
              const <ConversationSummary>[])
        conversation.chatKey: conversation,
    };
    // Hội thoại có thể bị ẩn SAU khi đã nằm trong danh sách này; vẫn hiện ra là
    // lộ hội thoại ẩn. Chat 1-1 có thể bị ẩn theo id người hoặc id hội thoại.
    bool isHidden(RecentSearch entry) =>
        hidden.contains(entry.chatKey) ||
        hidden.contains(conversationByChatKey[entry.chatKey]?.conversationId);

    return [
      for (final entry in stored)
        if (!isHidden(entry))
          _withLatestProfile(entry, conversationByChatKey[entry.chatKey]),
    ];
  }

  /// Bản lưu lúc mở sẽ cũ đi khi người ta đổi ảnh hay nhóm đổi tên, nên ưu tiên
  /// danh sách hội thoại nếu có.
  RecentSearch _withLatestProfile(
    RecentSearch entry,
    ConversationSummary? conversation,
  ) {
    if (conversation == null) return entry;
    return RecentSearch(
      chatKey: entry.chatKey,
      name: conversation.peer?.displayName ?? conversation.name ?? entry.name,
      avatar: conversation.avatar ?? conversation.peer?.avatar,
    );
  }
}

class _RecentSearchTile extends StatefulWidget {
  const _RecentSearchTile({
    super.key,
    required this.entry,
    required this.onTap,
    required this.onRemove,
  });

  final RecentSearch entry;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  State<_RecentSearchTile> createState() => _RecentSearchTileState();
}

class _RecentSearchTileState extends State<_RecentSearchTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    // Máy tính: nút xoá chỉ lộ khi rê chuột cho gọn. Điện thoại không có rê
    // chuột nên phải hiện sẵn.
    final showsRemove = _hovered || usesMobileUi(context);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: widget.onTap,
      onHover: (hovered) => setState(() => _hovered = hovered),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            AvatarWithPresence(
              displayName: widget.entry.name,
              seed: widget.entry.chatKey,
              avatar: widget.entry.avatar,
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Visibility.maintain(
              visible: showsRemove,
              child: IconButton(
                tooltip: AppLocalizations.of(context)!.globalSearchRecentRemove,
                icon: const Icon(
                  Icons.close,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                onPressed: showsRemove ? widget.onRemove : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
