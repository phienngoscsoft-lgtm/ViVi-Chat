import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// Kết quả soạn ghi chú trả về từ [showNoteEditor].
class NoteDraft {
  const NoteDraft({required this.content, required this.pinned});

  final String content;

  /// Người dùng tick "Ghim ghi chú hội thoại" — ghi chú lên đầu bảng tin.
  final bool pinned;
}

/// Feature 027 — hộp thoại soạn / sửa ghi chú, khuôn theo ảnh tham chiếu Zalo:
/// tiêu đề + nút đóng, nhãn "Nội dung", ô nhập lớn, ô tick ghim, rồi hàng nút
/// Huỷ / Tạo ghi chú.
///
/// Trả về [NoteDraft] qua `Navigator.pop`, hoặc `null` khi người dùng huỷ.
/// Không tự gọi API — caller quyết định tạo mới hay sửa.
Future<NoteDraft?> showNoteEditor(
  BuildContext context, {
  String? initialContent,
  bool initialPinned = false,
}) {
  return showDialog<NoteDraft>(
    context: context,
    builder: (_) => _NoteEditorDialog(
      initialContent: initialContent,
      initialPinned: initialPinned,
    ),
  );
}

class _NoteEditorDialog extends StatefulWidget {
  const _NoteEditorDialog({this.initialContent, this.initialPinned = false});

  final String? initialContent;
  final bool initialPinned;

  @override
  State<_NoteEditorDialog> createState() => _NoteEditorDialogState();
}

class _NoteEditorDialogState extends State<_NoteEditorDialog> {
  static const int _maxLength = 2000;

  late final TextEditingController _controller = TextEditingController(
    text: widget.initialContent ?? '',
  );
  late bool _pinned = widget.initialPinned;

  bool get _isEdit => widget.initialContent != null;

  /// Nút xác nhận chỉ bật khi đã có nội dung — đúng ảnh tham chiếu (nút mờ khi
  /// ô trống) và cũng khớp ràng buộc `@NotBlank` phía máy chủ.
  bool get _canSubmit => _controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    // Bật/tắt nút xác nhận theo từng ký tự.
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final content = _controller.text.trim();
    if (content.isEmpty) return;
    Navigator.of(context).pop(NoteDraft(content: content, pinned: _pinned));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            const Divider(height: 1, color: AppColors.divider),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context)!.contentLabel,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _contentField(),
                  const SizedBox(height: 12),
                  _pinCheckbox(),
                ],
              ),
            ),
            _actions(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _isEdit
                  ? AppLocalizations.of(context)!.editNote
                  : AppLocalizations.of(context)!.createNoteButton,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: AppLocalizations.of(context)!.close,
            icon: const Icon(Icons.close, size: 20),
            color: AppColors.textPrimary,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _contentField() {
    return TextField(
      controller: _controller,
      autofocus: true,
      minLines: 6,
      maxLines: 10,
      maxLength: _maxLength,
      style: const TextStyle(fontSize: 14, height: 1.4),
      decoration: InputDecoration(
        hintText: AppLocalizations.of(context)!.noteContentHint,
        hintStyle: const TextStyle(
          fontSize: 14,
          color: AppColors.textSecondary,
        ),
        counterText: '',
        contentPadding: const EdgeInsets.all(12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.brandBlue),
        ),
      ),
    );
  }

  Widget _pinCheckbox() {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => setState(() => _pinned = !_pinned),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: Checkbox(
                value: _pinned,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                activeColor: AppColors.brandBlue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                onChanged: (value) => setState(() => _pinned = value ?? false),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              AppLocalizations.of(context)!.pinConversationNote,
              style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              backgroundColor: const Color(0xFFF0F1F4),
              foregroundColor: AppColors.textPrimary,
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 22),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.cancel,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: _canSubmit ? _submit : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              // Nút mờ (không ẩn) khi chưa nhập gì — vẫn cho thấy bước tiếp theo.
              disabledBackgroundColor: AppColors.brandBlue.withValues(
                alpha: 0.35,
              ),
              disabledForegroundColor: Colors.white,
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 22),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              _isEdit
                  ? AppLocalizations.of(context)!.saveNote
                  : AppLocalizations.of(context)!.createNoteButton,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
