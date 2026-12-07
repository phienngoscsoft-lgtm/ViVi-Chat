import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/note.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../l10n/app_localizations.dart';

/// Hành động người dùng chọn khi đóng hộp thoại xem ghi chú.
enum NoteViewAction { edit }

/// Feature 027 — hộp thoại **xem** ghi chú, khuôn theo ảnh tham chiếu Zalo:
/// tiêu đề + nút đóng, khối nội dung nền xám có dòng "Tạo bởi … - giờ", rồi
/// hàng chân gồm nút sao chép, Đóng và Sửa.
///
/// Chỉ để đọc. Trả [NoteViewAction.edit] khi người dùng bấm "Sửa" — caller tự
/// mở trình soạn thảo, vì hộp thoại này không gọi API.
Future<NoteViewAction?> showNoteViewer(
  BuildContext context, {
  required Note note,
  required bool canEdit,
}) {
  return showDialog<NoteViewAction>(
    context: context,
    builder: (_) => _NoteViewDialog(note: note, canEdit: canEdit),
  );
}

class _NoteViewDialog extends StatelessWidget {
  const _NoteViewDialog({required this.note, required this.canEdit});

  final Note note;

  /// Chỉ tác giả sửa được nội dung — người khác chỉ đọc và sao chép.
  final bool canEdit;

  /// "08:21 Hôm nay" nếu cùng ngày, còn lại "08:21 30/07".
  String get _createdLabel {
    final at = DateTime.fromMillisecondsSinceEpoch(note.createdAt);
    final now = DateTime.now();
    final hhmm =
        '${at.hour.toString().padLeft(2, '0')}:'
        '${at.minute.toString().padLeft(2, '0')}';
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    final day = sameDay
        ? currentL10n().today
        : '${at.day.toString().padLeft(2, '0')}/'
              '${at.month.toString().padLeft(2, '0')}';
    return '$hhmm $day';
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
          children: [_header(context), _body(), _actions(context)],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.note,
                  style: TextStyle(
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
        ),
        const Divider(height: 1, color: AppColors.divider),
      ],
    );
  }

  Widget _body() {
    return Container(
      color: const Color(0xFFEDEEF0),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: ConstrainedBox(
        // Ghi chú dài (tối đa 2000 ký tự) cuộn trong khối, không đẩy hàng chân
        // ra khỏi màn hình.
        constraints: const BoxConstraints(maxHeight: 320),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                currentL10n().noteCreatedBy(
                      note.creatorDisplayName,
                      _createdLabel,
                    ) +
                    (note.edited ? currentL10n().editedSuffix : ''),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                note.content,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      child: Row(
        children: [
          _copyButton(context),
          const Spacer(),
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
              AppLocalizations.of(context)!.close,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
            ),
          ),
          if (canEdit) ...[
            const SizedBox(width: 10),
            TextButton(
              onPressed: () => Navigator.of(context).pop(NoteViewAction.edit),
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xFFEFF5FF),
                foregroundColor: AppColors.brandBlue,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 22),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                AppLocalizations.of(context)!.editLabel,
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _copyButton(BuildContext context) {
    return Tooltip(
      message: AppLocalizations.of(context)!.copyContent,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: note.content));
          if (context.mounted)
            AppToast.show(context, AppLocalizations.of(context)!.noteCopied);
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 44,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFF0F1F4),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.copy_rounded,
            size: 20,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
