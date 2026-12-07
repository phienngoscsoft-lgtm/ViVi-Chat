import 'package:flutter/material.dart';

import '../widgets/card_context_menu.dart';
import '../../../l10n/app_localizations.dart';

/// Menu ngữ cảnh (chuột phải / nhấn giữ) cho hai loại thẻ riêng của **bảng tin
/// hội thoại**: tin đã ghim và ghi chú. Thẻ bình chọn dùng chung menu với khung
/// chat (`showPollContextMenu`).
///
/// Khung menu, cách neo vào con trỏ và màu của nhóm hành động phá huỷ nằm ở
/// [showCardContextMenu].

/// Hành động chọn từ menu ngữ cảnh của thẻ tin đã ghim.
enum PinnedMessageMenuAction { jumpToMessage, unpin }

/// Hành động chọn từ menu ngữ cảnh của thẻ ghi chú — trùng đúng bộ hành động
/// với menu "…" trên thẻ, để hai lối vào không lệch nhau.
enum NoteMenuAction { view, edit, togglePin, delete }

Future<PinnedMessageMenuAction?> showPinnedMessageContextMenu(
  BuildContext context, {
  required Offset globalPosition,
}) {
  return showCardContextMenu<PinnedMessageMenuAction>(
    context,
    globalPosition: globalPosition,
    items: [
      CardMenuEntry(
        action: PinnedMessageMenuAction.jumpToMessage,
        icon: Icon(Icons.subdirectory_arrow_right),
        label: AppLocalizations.of(context)!.viewMessage,
      ),
      CardMenuEntry(
        action: PinnedMessageMenuAction.unpin,
        icon: Icon(Icons.push_pin_outlined),
        label: AppLocalizations.of(context)!.unpinShort,
        destructive: true,
      ),
    ],
  );
}

/// [canEdit] — chỉ tác giả sửa được nội dung; [canModerate] — tác giả hoặc quản
/// trị viên nhóm mới ghim/xoá được. Cùng phân quyền với menu "…" trên thẻ.
Future<NoteMenuAction?> showNoteContextMenu(
  BuildContext context, {
  required Offset globalPosition,
  required bool isPinned,
  required bool canEdit,
  required bool canModerate,
}) {
  return showCardContextMenu<NoteMenuAction>(
    context,
    globalPosition: globalPosition,
    items: [
      CardMenuEntry(
        action: NoteMenuAction.view,
        icon: Icon(Icons.description_outlined),
        label: AppLocalizations.of(context)!.viewNote,
      ),
      if (canEdit)
        CardMenuEntry(
          action: NoteMenuAction.edit,
          icon: Icon(Icons.edit_outlined),
          label: AppLocalizations.of(context)!.editLabel,
        ),
      if (canModerate)
        CardMenuEntry(
          action: NoteMenuAction.togglePin,
          icon: Icon(isPinned ? Icons.push_pin_outlined : Icons.push_pin),
          iconColor: isPinned ? null : const Color(0xFFEA6A2A),
          label: isPinned
              ? AppLocalizations.of(context)!.unpinShort
              : AppLocalizations.of(context)!.pinNote,
          destructive: isPinned,
        ),
      if (canModerate)
        CardMenuEntry(
          action: NoteMenuAction.delete,
          icon: Icon(Icons.delete_outline),
          label: AppLocalizations.of(context)!.deleteLabel,
          destructive: true,
        ),
    ],
  );
}
