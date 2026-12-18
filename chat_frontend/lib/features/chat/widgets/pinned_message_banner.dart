import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// Loại nội dung đang ghim ở đầu khung chat. Mỗi loại một biểu tượng + màu
/// riêng để nhận ra ngay khi lướt, theo cách Zalo phân biệt.
enum PinnedItemKind {
  /// Tin nhắn đã ghim (feature 025) — chạm để nhảy tới tin gốc.
  message(Icons.chat_bubble_outline, AppColors.brandBlue),

  /// Ghi chú đã ghim (feature 027) — chạm để mở hộp thoại xem ghi chú.
  note(Icons.description_outlined, Color(0xFFEA6A2A)),

  /// Bình chọn đã ghim (feature 026) — chạm để nhảy tới thẻ bình chọn.
  poll(Icons.bar_chart_rounded, Color(0xFF16A34A)),

  /// Nhắc hẹn đã ghim — chạm để nhảy tới thẻ nhắc hẹn.
  appointment(Icons.alarm_rounded, Color(0xFFD93025));

  const PinnedItemKind(this.icon, this.color);

  final IconData icon;
  final Color color;
}

/// Một mục ghim đã được "trang trí" sẵn cho banner: chữ để hiển thị và tên
/// người liên quan đã resolve, nên widget không phải biết về `_myId`, về model
/// tin nhắn hay model ghi chú.
class PinnedItem {
  const PinnedItem.message({
    required this.id,
    required this.senderLabel,
    required this.text,
  }) : kind = PinnedItemKind.message;

  const PinnedItem.note({required this.id, required this.text})
    : kind = PinnedItemKind.note,
      senderLabel = '';

  const PinnedItem.poll({required this.id, required this.text})
    : kind = PinnedItemKind.poll,
      senderLabel = '';

  const PinnedItem.appointment({required this.id, required this.text})
    : kind = PinnedItemKind.appointment,
      senderLabel = '';

  final PinnedItemKind kind;

  /// `messageId` hoặc `noteId` — phân biệt bằng [kind].
  final String id;

  /// Tên người gửi, chỉ tin nhắn mới hiện ("Tên: nội dung"). Ghi chú và bình
  /// chọn để rỗng vì nhãn loại đã nói rõ đó là gì.
  final String senderLabel;

  final String text;
}

/// Banner ghim hiển thị ở đầu khung chat — style Zalo:
///
///  - Thu gọn (default): 1 dòng = tin ghim mới nhất + chip "+N ghim" nếu còn
///    tin khác, kèm nút "…" mở menu của tin đó.
///  - Mở rộng: header "Danh sách ghim (N)" + "Thu gọn ^", liệt kê mọi tin ghim
///    theo thứ tự ghim mới → cũ, mỗi dòng có "…" riêng.
///
/// `items` phải sort sẵn theo thứ tự ghim (item[0] = ghim mới nhất).
/// Widget thuần presentational — toàn bộ state (expanded, pin/unpin, scroll)
/// do parent xử lý qua callbacks.
///
/// Khi mở rộng, danh sách tự cuộn nếu chiều cao bị chặn — nên đặt băng trong
/// chỗ có chiều cao hữu hạn, thường qua [PinnedBannerLayout].
class PinnedMessageBanner extends StatelessWidget {
  const PinnedMessageBanner({
    super.key,
    required this.items,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onTapItem,
    required this.onUnpin,
  });

  final List<PinnedItem> items;
  final bool expanded;
  final VoidCallback onToggleExpanded;

  /// Nhận cả mục (không chỉ id) vì tin nhắn và ghi chú mở ra hai chỗ khác nhau.
  final ValueChanged<PinnedItem> onTapItem;
  final ValueChanged<PinnedItem> onUnpin;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Material(
      color: AppColors.paneBg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!expanded)
            // Chỉ cuộn khi khung chat bị ép thấp hơn chính dòng này (bàn phím
            // + nhiều dải cùng hiện); bình thường vẫn cao đúng như nội dung.
            Flexible(
              child: SingleChildScrollView(
                child: _CollapsedHeader(
                  top: items.first,
                  hiddenCount: items.length - 1,
                  onTap: () => onTapItem(items.first),
                  onExpand: items.length > 1 ? onToggleExpanded : null,
                  onUnpin: onUnpin,
                ),
              ),
            )
          else ...[
            _ExpandedHeader(total: items.length, onCollapse: onToggleExpanded),
            const Divider(height: 1, color: AppColors.divider),
            // Header "Thu gọn" đứng yên, chỉ các dòng ghim cuộn — người dùng
            // luôn thấy chỗ bấm để đóng danh sách dù đang cuộn tới đâu.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in items)
                      _PinnedRow(
                        item: item,
                        onTap: () => onTapItem(item),
                        onUnpin: onUnpin,
                      ),
                  ],
                ),
              ),
            ),
          ],
          const Divider(height: 1, color: AppColors.divider),
        ],
      ),
    );
  }
}

/// Xếp băng ghim ([banner]) trên phần nội dung ([child]) trong một vùng có
/// chiều cao hữu hạn, và không cho băng chiếm quá
/// [maxBannerHeightFraction] vùng đó.
///
/// Băng ghim mở rộng có thể dài tuỳ số tin ghim; khi bàn phím bật, khung chat
/// điện thoại chỉ còn vài trăm px. Nếu không chặn, băng đẩy danh sách tin về 0
/// rồi làm tràn cả khung chat.
class PinnedBannerLayout extends StatelessWidget {
  const PinnedBannerLayout({
    super.key,
    required this.banner,
    required this.child,
  });

  /// Phần còn lại luôn dành cho nội dung, đủ để vẫn thấy vài tin nhắn.
  static const double maxBannerHeightFraction = 0.6;

  /// `null` khi không có gì được ghim — nội dung chiếm trọn vùng.
  final Widget? banner;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final banner = this.banner;
    // Luôn giữ cùng một cấu trúc Column (chỉ thêm/bớt băng ở đầu) để Element
    // của [child] không bị dựng lại khi ghim/bỏ ghim — nếu không danh sách tin
    // sẽ mất vị trí cuộn.
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (banner != null)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * maxBannerHeightFraction,
              ),
              child: banner,
            ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

enum _PinAction { copy, unpin }

/// Nút "…" mở popup menu (anchored, không phải bottom-sheet) — style Zalo PC:
/// Copy / Bỏ ghim. Tự xử lý copy text vào clipboard; unpin delegate ra ngoài
/// để chat_screen có thể gọi API + hiện snackbar lỗi nếu cần.
class _ItemActionsMenu extends StatelessWidget {
  const _ItemActionsMenu({required this.item, required this.onUnpin});

  final PinnedItem item;
  final ValueChanged<PinnedItem> onUnpin;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_PinAction>(
      tooltip: AppLocalizations.of(context)!.options,
      position: PopupMenuPosition.under,
      icon: const Icon(
        Icons.more_horiz,
        size: 20,
        color: AppColors.textSecondary,
      ),
      splashRadius: 18,
      color: AppColors.paneBg,
      elevation: 6,
      onSelected: (action) async {
        switch (action) {
          case _PinAction.copy:
            await Clipboard.setData(ClipboardData(text: item.text));
          case _PinAction.unpin:
            onUnpin(item);
        }
      },
      itemBuilder: (_) => <PopupMenuEntry<_PinAction>>[
        PopupMenuItem(
          value: _PinAction.copy,
          height: 40,
          child: Text(
            AppLocalizations.of(context)!.copy,
            style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _PinAction.unpin,
          height: 40,
          child: Text(
            AppLocalizations.of(context)!.unpin,
            style: TextStyle(fontSize: 14, color: Colors.red.shade600),
          ),
        ),
      ],
    );
  }
}

class _CollapsedHeader extends StatelessWidget {
  const _CollapsedHeader({
    required this.top,
    required this.hiddenCount,
    required this.onTap,
    required this.onExpand,
    required this.onUnpin,
  });

  final PinnedItem top;
  final int hiddenCount;
  final VoidCallback onTap;
  final VoidCallback? onExpand;
  final ValueChanged<PinnedItem> onUnpin;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _LeadingIcon(kind: top.kind),
            const SizedBox(width: 10),
            Expanded(child: _ItemBody(item: top)),
            if (hiddenCount > 0) ...[
              const SizedBox(width: 8),
              _MoreCountChip(count: hiddenCount, onTap: onExpand ?? () {}),
            ],
            _ItemActionsMenu(item: top, onUnpin: onUnpin),
          ],
        ),
      ),
    );
  }
}

class _ExpandedHeader extends StatelessWidget {
  const _ExpandedHeader({required this.total, required this.onCollapse});

  final int total;
  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onCollapse,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.pinnedListWithCount(total),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Text(
              l10n.collapse,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.keyboard_arrow_up,
              size: 18,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

class _PinnedRow extends StatelessWidget {
  const _PinnedRow({
    required this.item,
    required this.onTap,
    required this.onUnpin,
  });

  final PinnedItem item;
  final VoidCallback onTap;
  final ValueChanged<PinnedItem> onUnpin;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _LeadingIcon(kind: item.kind),
            const SizedBox(width: 10),
            Expanded(child: _ItemBody(item: item)),
            _ItemActionsMenu(item: item, onUnpin: onUnpin),
          ],
        ),
      ),
    );
  }
}

class _LeadingIcon extends StatelessWidget {
  const _LeadingIcon({required this.kind});

  final PinnedItemKind kind;

  @override
  Widget build(BuildContext context) {
    // Biểu tượng trần, không nền tròn: màu của từng loại đã đủ để phân biệt,
    // thêm nền làm hàng ghim nặng nề (đối chiếu ảnh Zalo).
    return SizedBox(
      width: 28,
      height: 28,
      child: Icon(kind.icon, size: 21, color: kind.color),
    );
  }
}

class _ItemBody extends StatelessWidget {
  const _ItemBody({required this.item});

  final PinnedItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final kindLabel = switch (item.kind) {
      PinnedItemKind.message => l10n.message,
      PinnedItemKind.note => l10n.note,
      PinnedItemKind.poll => l10n.poll,
      PinnedItemKind.appointment => l10n.appointment,
    };
    final text = item.text.trim();
    final body = text.isEmpty
        ? kindLabel
        : (text.length > 120 ? '${text.substring(0, 120)}…' : text);
    // Chỉ tin nhắn mới cần biết ai gửi; ghi chú và bình chọn hiện thẳng nội dung.
    final preview = item.senderLabel.isEmpty
        ? body
        : '${item.senderLabel}: $body';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          kindLabel,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          preview,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _MoreCountChip extends StatelessWidget {
  const _MoreCountChip({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.paneAltBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.divider),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppLocalizations.of(context)!.morePins(count),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.keyboard_arrow_down,
              size: 16,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
