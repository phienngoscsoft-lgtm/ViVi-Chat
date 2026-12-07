import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/conversation_summary.dart';
import '../../../data/models/user_tag.dart';
import '../../../l10n/app_localizations.dart';
import '../state/conversations_notifier.dart';
import '../state/tags_notifier.dart';
import '../widgets/conversation_tile.dart' show TagIcon;
import 'manage_tags_dialog.dart' show TagDialogHeader;
import 'tag_conversation_picker.dart';

/// Feature 028 — trang thêm / sửa thẻ trong khung "Quản lý thẻ phân loại".
///
/// Cùng một form cho cả hai việc: [tag] null là tạo mới, non-null là sửa. Hai
/// trường hợp chỉ khác tiêu đề và nhãn nút, tách thành hai widget sẽ nhân đôi
/// phần chọn màu và chọn hội thoại.
class TagFormView extends ConsumerStatefulWidget {
  const TagFormView({
    super.key,
    required this.tag,
    required this.onClose,
    required this.onBack,
    required this.onSaved,
  });

  final UserTag? tag;
  final VoidCallback onClose;
  final VoidCallback onBack;
  final VoidCallback onSaved;

  @override
  ConsumerState<TagFormView> createState() => _TagFormViewState();
}

class _TagFormViewState extends ConsumerState<TagFormView> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.tag?.name ?? '',
  );
  late Color _color = widget.tag?.color ?? AppColors.tagPalette.first;
  late Set<String> _conversationIds = _initialConversationIds();
  bool _saving = false;

  bool get _isEditing => widget.tag != null;

  Set<String> _initialConversationIds() {
    final tagId = widget.tag?.id;
    if (tagId == null) return {};
    final conversations =
        ref.read(conversationsProvider).valueOrNull ?? const [];
    return conversations
        .where((c) => c.assignedTagId == tagId)
        .map((c) => c.conversationId)
        .toSet();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TagDialogHeader(
          title: _isEditing ? l10n.editTagTitle : l10n.addTagTitle,
          onClose: widget.onClose,
          onBack: widget.onBack,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.tagNameLabel, style: _sectionStyle),
                const SizedBox(height: 6),
                _buildNameField(l10n),
                const SizedBox(height: 16),
                Text(l10n.tagConversations, style: _sectionStyle),
                const SizedBox(height: 4),
                _buildConversationList(l10n),
                _buildAddConversationButton(l10n),
              ],
            ),
          ),
        ),
        _buildFooter(l10n),
      ],
    );
  }

  static const TextStyle _sectionStyle = TextStyle(
    fontSize: 13,
    color: AppColors.textSecondary,
  );

  Widget _buildNameField(AppLocalizations l10n) {
    return TextField(
      controller: _nameController,
      autofocus: true,
      maxLength: 50,
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 14),
      // Theme app tô ô nhập nền xám và bo tròn kiểu viên thuốc (dùng cho ô tìm
      // kiếm); ô tên thẻ theo Zalo là khung chữ nhật nền trắng có viền — nếu
      // không ghi đè thì ô chọn màu bên trong chìm vào nền xám của chính ô nhập.
      decoration: InputDecoration(
        hintText: l10n.tagNameHint,
        counterText: '',
        isDense: true,
        filled: true,
        fillColor: AppColors.paneBg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        ),
        border: _fieldBorder(AppColors.divider),
        enabledBorder: _fieldBorder(AppColors.divider),
        focusedBorder: _fieldBorder(AppColors.brandBlue, width: 1.5),
        // Ô chọn màu nằm ngay trong ô nhập như Zalo — tên và màu là một quyết
        // định, tách thành hai hàng làm form dài mà không rõ hơn.
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: _buildColorButton(l10n),
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 34,
          minHeight: 28,
        ),
      ),
    );
  }

  static OutlineInputBorder _fieldBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  Widget _buildColorButton(AppLocalizations l10n) {
    return Tooltip(
      message: l10n.tagColorLabel,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: _pickColor,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          width: 28,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.hover,
            borderRadius: BorderRadius.circular(5),
          ),
          child: TagIcon(color: _color, size: const Size(14, 10)),
        ),
      ),
    );
  }

  Widget _buildConversationList(AppLocalizations l10n) {
    if (_conversationIds.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          l10n.noConversationInTag,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
      );
    }

    final conversations =
        ref.watch(conversationsProvider).valueOrNull ?? const [];
    final selected = conversations
        .where((c) => _conversationIds.contains(c.conversationId))
        .toList();

    return Column(
      children: [
        for (final conversation in selected)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              _displayNameOf(conversation),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => setState(
                () => _conversationIds.remove(conversation.conversationId),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAddConversationButton(AppLocalizations l10n) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: _pickConversations,
        icon: const Icon(Icons.add, size: 18),
        label: Text(l10n.addConversationToTag),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brandBlue,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _buildFooter(AppLocalizations l10n) {
    final canSave = _nameController.text.trim().isNotEmpty && !_saving;
    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // Zalo dùng hai nút nền đặc: "Huỷ" nền xám, nút chính nền xanh (mờ đi
          // khi chưa nhập tên) — không phải một nút chữ trơn cạnh một nút đặc.
          FilledButton(
            onPressed: widget.onBack,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.hover,
              foregroundColor: AppColors.textPrimary,
              elevation: 0,
            ),
            child: Text(l10n.cancel),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: canSave ? _save : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              disabledBackgroundColor: AppColors.brandBlue.withValues(
                alpha: 0.4,
              ),
              disabledForegroundColor: Colors.white,
            ),
            child: Text(_isEditing ? l10n.saveTag : l10n.addTag),
          ),
        ],
      ),
    );
  }

  Future<void> _pickColor() async {
    final picked = await showDialog<Color>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.paneBg,
        surfaceTintColor: Colors.transparent,
        title: Text(AppLocalizations.of(dialogContext)!.tagColorLabel),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final color in AppColors.tagPalette)
              InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: () => Navigator.pop(dialogContext, color),
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: color.toARGB32() == _color.toARGB32()
                        ? Border.all(color: AppColors.textPrimary, width: 2)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _color = picked);
  }

  Future<void> _pickConversations() async {
    final picked = await TagConversationPicker.show(
      context,
      initialSelection: _conversationIds,
    );
    if (picked != null) setState(() => _conversationIds = picked.toSet());
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    final name = _nameController.text.trim();
    final colorHex = tagColorToHex(_color);
    setState(() => _saving = true);

    try {
      final notifier = ref.read(tagsProvider.notifier);
      final existing = widget.tag;
      if (existing == null) {
        await notifier.createTag(
          name: name,
          colorHex: colorHex,
          conversationIds: _conversationIds.toList(),
        );
      } else {
        await notifier.updateTag(
          tagId: existing.id,
          name: name,
          colorHex: colorHex,
        );
        await notifier.setConversations(existing.id, _conversationIds.toList());
      }
      if (mounted) widget.onSaved();
    } catch (_) {
      if (mounted) AppToast.show(context, l10n.tagSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _displayNameOf(ConversationSummary conversation) {
    return conversation.isRoom
        ? (conversation.name ?? '')
        : (conversation.peer?.displayName ?? '');
  }
}
