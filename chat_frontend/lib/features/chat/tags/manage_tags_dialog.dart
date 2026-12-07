import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/tag_localization.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/safe_hover_region.dart';
import '../../../data/models/user_tag.dart';
import '../../../l10n/app_localizations.dart';
import '../state/conversations_notifier.dart';
import '../state/tags_notifier.dart';
import '../widgets/conversation_tile.dart' show TagIcon;
import 'tag_form_view.dart';

/// Feature 028 — "Quản lý thẻ phân loại": một khung hộp thoại, hai trang.
///
/// Trang danh sách và trang thêm/sửa dùng chung khung (giống Zalo): nút quay
/// lại đổi trang, nút X đóng cả khung. Làm hai hộp thoại chồng nhau sẽ có hai
/// lớp nền mờ và người dùng mất mạch thao tác.
class ManageTagsDialog extends ConsumerStatefulWidget {
  const ManageTagsDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => const ManageTagsDialog(),
    );
  }

  @override
  ConsumerState<ManageTagsDialog> createState() => _ManageTagsDialogState();
}

class _ManageTagsDialogState extends ConsumerState<ManageTagsDialog> {
  /// Thẻ đang sửa; null khi đang ở trang danh sách.
  UserTag? _editingTag;

  /// True khi đang ở trang tạo thẻ mới.
  bool _creating = false;

  bool get _showingForm => _creating || _editingTag != null;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.paneBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400, maxHeight: 560),
        child: _showingForm ? _buildFormPage() : _buildListPage(),
      ),
    );
  }

  Widget _buildFormPage() {
    return TagFormView(
      tag: _editingTag,
      onClose: () => Navigator.of(context).pop(),
      onBack: _backToList,
      onSaved: _backToList,
    );
  }

  void _backToList() {
    setState(() {
      _creating = false;
      _editingTag = null;
    });
  }

  Widget _buildListPage() {
    final l10n = AppLocalizations.of(context)!;
    final tagsAsync = ref.watch(tagsProvider);
    // Giữ đăng ký danh sách hội thoại suốt thời gian hộp thoại mở: cảnh báo xoá
    // thẻ và form sửa đều cần biết hội thoại nào đang mang thẻ.
    ref.watch(conversationsProvider);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TagDialogHeader(
          title: l10n.manageTags,
          onClose: () => Navigator.pop(context),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              l10n.yourTags,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
        Flexible(
          child: tagsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(l10n.tagSaveFailed)),
            ),
            data: (tags) => tags.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(child: Text(l10n.emptyTagList)),
                  )
                : _buildReorderableList(tags),
          ),
        ),
        _buildAddRow(l10n),
      ],
    );
  }

  Widget _buildReorderableList(List<UserTag> tags) {
    return ReorderableListView.builder(
      shrinkWrap: true,
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: tags.length,
      onReorder: (oldIndex, newIndex) => _reorder(tags, oldIndex, newIndex),
      itemBuilder: (context, index) {
        final tag = tags[index];
        return _TagRow(
          key: ValueKey(tag.id),
          index: index,
          tag: tag,
          onEdit: () => setState(() => _editingTag = tag),
          onDelete: () => _confirmDelete(tag),
        );
      },
    );
  }

  Widget _buildAddRow(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _creating = true),
          icon: const Icon(Icons.add, size: 18),
          label: Text(l10n.addTag),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.brandBlue,
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _reorder(List<UserTag> tags, int oldIndex, int newIndex) async {
    // ReorderableListView đánh chỉ số vị trí chèn TRƯỚC khi gỡ phần tử cũ.
    final targetIndex = newIndex > oldIndex ? newIndex - 1 : newIndex;
    final reordered = [...tags];
    reordered.insert(targetIndex, reordered.removeAt(oldIndex));

    try {
      await ref
          .read(tagsProvider.notifier)
          .reorder(reordered.map((tag) => tag.id).toList());
    } catch (_) {
      if (mounted) {
        AppToast.show(context, AppLocalizations.of(context)!.tagSaveFailed);
      }
    }
  }

  Future<void> _confirmDelete(UserTag tag) async {
    final l10n = AppLocalizations.of(context)!;
    final conversations =
        ref.read(conversationsProvider).valueOrNull ?? const [];
    final affected = conversations
        .where((c) => c.assignedTagId == tag.id)
        .length;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.paneBg,
        surfaceTintColor: Colors.transparent,
        title: Text(l10n.deleteTagTitle),
        content: Text(l10n.deleteTagBody(affected)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(tagsProvider.notifier).deleteTag(tag.id);
      if (mounted) AppToast.show(context, l10n.tagDeleted);
    } catch (_) {
      if (mounted) AppToast.show(context, l10n.tagSaveFailed);
    }
  }
}

/// Hàng thẻ: tay kéo tách hẳn khỏi vùng bấm để kéo-thả không lẫn với mở sửa.
///
/// Nút sửa/xoá chỉ hiện khi con trỏ ở trong hàng — Zalo để hàng chỉ còn màu và
/// tên. Trên thiết bị cảm ứng (không có con trỏ) thì luôn hiện, nếu không sẽ
/// không có cách nào chạm tới.
class _TagRow extends StatefulWidget {
  const _TagRow({
    super.key,
    required this.index,
    required this.tag,
    required this.onEdit,
    required this.onDelete,
  });

  final int index;
  final UserTag tag;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<_TagRow> createState() => _TagRowState();
}

class _TagRowState extends State<_TagRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasPointer = switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.android => false,
      _ => true,
    };
    final showActions = !hasPointer || _hovered;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: widget.index,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Icon(
                Icons.drag_handle,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: SafeHoverRegion(
              onHoverChanged: (hovered) => setState(() => _hovered = hovered),
              child: Material(
                color: AppColors.hover,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  borderRadius: BorderRadius.circular(8),
                  onTap: widget.onEdit,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        TagIcon(
                          color: widget.tag.color,
                          size: const Size(16, 11),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            getLocalizedTagName(context, widget.tag.name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        // Giữ chỗ khi ẩn để tên thẻ không nhảy ngang lúc rê chuột.
                        Opacity(
                          opacity: showActions ? 1 : 0,
                          child: IgnorePointer(
                            ignoring: !showActions,
                            child: Row(
                              children: [
                                _actionButton(
                                  tooltip: l10n.editTagTitle,
                                  icon: Icons.edit_outlined,
                                  onPressed: widget.onEdit,
                                ),
                                _actionButton(
                                  tooltip: l10n.delete,
                                  icon: Icons.delete_outline,
                                  onPressed: widget.onDelete,
                                ),
                              ],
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
        ],
      ),
    );
  }

  Widget _actionButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 16),
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
    );
  }
}

/// Hàng tiêu đề dùng chung cho cả hai trang của khung.
class TagDialogHeader extends StatelessWidget {
  const TagDialogHeader({
    super.key,
    required this.title,
    required this.onClose,
    this.onBack,
  });

  final String title;
  final VoidCallback onClose;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: onBack),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(icon: const Icon(Icons.close), onPressed: onClose),
        ],
      ),
    );
  }
}
