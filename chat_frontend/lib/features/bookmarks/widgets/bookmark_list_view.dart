import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/text/inline_format_delimiters.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/bookmark_entry.dart';
import '../../../data/models/user.dart';
import '../../../l10n/app_localizations.dart';
import '../../chat/search/chat_search_state.dart';
import '../../chat/state/bookmarks_notifier.dart';
import '../../chat/widgets/avatar_with_presence.dart';
import '../../profile/profile_state.dart';
import '../../../core/errors/user_facing_error.dart';

/// Vàng của ngôi sao đánh dấu — giữ trùng với icon trên bong bóng tin nhắn.
const Color _bookmarkStarColor = Color(0xFFF5B100);

/// Danh sách tin đã đánh dấu, nhóm theo ngày — dùng chung cho màn toàn trang
/// (mobile) và cột thứ hai (desktop) để hai nơi không trôi khác nhau về hành vi
/// mở tin, bỏ đánh dấu và tải thêm trang.
class BookmarkListView extends ConsumerStatefulWidget {
  const BookmarkListView({
    super.key,
    required this.page,
    this.avatarSize = 40,
    this.showDividers = true,
    this.highlightPeerId,
  });

  final BookmarkListPage page;
  final double avatarSize;
  final bool showDividers;

  /// Hội thoại đang mở ở cột bên cạnh — tô nền entry tương ứng (chỉ desktop).
  final String? highlightPeerId;

  @override
  ConsumerState<BookmarkListView> createState() => _BookmarkListViewState();
}

class _BookmarkListViewState extends ConsumerState<BookmarkListView> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
      ref.read(bookmarksProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final me = ref.watch(meProvider).valueOrNull;
    final myId = me?.id ?? '';

    final rows = _rowsGroupedByDate(widget.page.items, l10n);
    // Hàng cuối là chỉ báo "đang tải trang sau" khi còn dữ liệu.
    final itemCount = rows.length + (widget.page.hasMore ? 1 : 0);

    return ListView.builder(
      controller: _scroll,
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index >= rows.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }

        final row = rows[index];
        if (row.dateHeader != null) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              row.dateHeader!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
              ),
            ),
          );
        }

        final tile = _buildTile(context, l10n, row.entry!, myId, me);
        if (!widget.showDividers) return tile;
        return Column(children: [tile, const Divider(height: 1)]);
      },
    );
  }

  Widget _buildTile(
    BuildContext context,
    AppLocalizations l10n,
    BookmarkEntry entry,
    String myId,
    AppUser? me,
  ) {
    final isRecalled = entry.message.isRecalled;
    final preview = isRecalled
        ? l10n.messageRecalled
        : (entry.message.text.isEmpty
              ? l10n.emptyLabel
              : stripInlineMarkdown(entry.message.text));

    final isMe = entry.message.from == myId;
    final senderName = isMe
        ? (me?.displayName ?? l10n.you)
        : entry.sender.displayName;
    final senderAvatar = isMe ? me?.avatar : entry.sender.avatar;

    return ListTile(
      selected: widget.highlightPeerId == entry.originDm.peer.id,
      selectedTileColor: AppColors.hover,
      hoverColor: AppColors.hover,
      leading: AvatarWithPresence(
        displayName: senderName,
        seed: entry.message.from,
        avatar: senderAvatar,
        size: widget.avatarSize,
      ),
      title: Row(
        children: [
          Text(
            senderName,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              '- ${_formatMessageTime(entry.message.dateTime)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              preview,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontStyle: isRecalled ? FontStyle.italic : FontStyle.normal,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              l10n.chatWith(entry.originDm.peer.displayName),
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.brandBlue,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      // Tin đã thu hồi (hoặc bất kỳ tin nào hết giá trị lưu) dọn được ngay tại
      // đây, không phải mở hội thoại rồi tìm lại tin.
      trailing: IconButton(
        icon: const Icon(Icons.star, size: 20, color: _bookmarkStarColor),
        tooltip: l10n.removeBookmark,
        onPressed: () => _removeBookmark(context, l10n, entry.message.id),
      ),
      onTap: () => _openInChat(context, entry),
    );
  }

  Future<void> _removeBookmark(
    BuildContext context,
    AppLocalizations l10n,
    String messageId,
  ) async {
    try {
      await ref.read(bookmarksProvider.notifier).removeBookmark(messageId);
    } catch (e) {
      if (context.mounted) {
        AppToast.show(
          context,
          l10n.toastRemoveBookmarkError(friendlyErrorMessage(e)),
        );
      }
    }
  }

  void _openInChat(BuildContext context, BookmarkEntry entry) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      // Đặt highlightedMessageId → ChatScreen nạp lịch sử tới tin và cuộn tới.
      ref.read(highlightedMessageIdProvider.notifier).state = MessageHighlight(
        messageId: entry.message.id,
        peerId: entry.originDm.peer.id,
      );

      // `go` thay vì `push` ở desktop: /bookmarks là route ở root navigator còn
      // /chat/:peerId nằm trong ShellRoute. Nếu push, 2 navigator (root + shell)
      // cùng stack thêm page → duplicate key.
      final path = '/chat/${entry.originDm.peer.id}';
      final displayName = entry.originDm.peer.displayName;
      if (!usesMobileUi(context)) {
        context.go(path, extra: displayName);
      } else {
        context.push(path, extra: displayName);
      }
    });
  }

  List<_BookmarkRow> _rowsGroupedByDate(
    List<BookmarkEntry> items,
    AppLocalizations l10n,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final rows = <_BookmarkRow>[];
    String? currentHeader;
    for (final item in items) {
      final date = item.bookmarkedDateTime;
      final itemDate = DateTime(date.year, date.month, date.day);
      final header = itemDate == today
          ? l10n.today
          : itemDate == yesterday
          ? l10n.yesterday
          : '${itemDate.day}/${itemDate.month}/${itemDate.year}';
      if (header != currentHeader) {
        currentHeader = header;
        rows.add(_BookmarkRow(dateHeader: header));
      }
      rows.add(_BookmarkRow(entry: item));
    }
    return rows;
  }

  String _formatMessageTime(DateTime dt) {
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    return '$hour:$minute $day/$month/${dt.year}';
  }
}

/// Một hàng trong list: hoặc tiêu đề ngày, hoặc một bookmark.
class _BookmarkRow {
  final String? dateHeader;
  final BookmarkEntry? entry;
  const _BookmarkRow({this.dateHeader, this.entry});
}
