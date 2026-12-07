import 'package:flutter/material.dart';

import 'card_context_menu.dart';
import 'share_arrow_icon.dart';
import '../../../l10n/app_localizations.dart';

/// Hành động chọn từ menu chuột phải trong trình xem ảnh.
enum MediaViewerMenuAction {
  copyImage,
  share,
  viewOriginalMessage,
  download,
  deleteForMe,
  recall,
}

/// Menu chuột phải trên ảnh đang xem — bộ hành động rút gọn của menu tin nhắn,
/// chỉ giữ những gì có nghĩa khi đang xem toàn màn hình.
///
/// Mỗi cờ tắt một mục mà ngữ cảnh hiện tại không làm được: viewer mở từ kho lưu
/// trữ thì không có hội thoại để nhảy về hay để xoá, video thì không đặt lên
/// clipboard dưới dạng ảnh được.
Future<MediaViewerMenuAction?> showMediaViewerMenu(
  BuildContext context, {
  required Offset globalPosition,
  required bool canCopyImage,
  required bool canViewOriginalMessage,
  required bool canDelete,
  required bool canRecall,
}) {
  return showCardContextMenu<MediaViewerMenuAction>(
    context,
    globalPosition: globalPosition,
    items: [
      if (canCopyImage)
        CardMenuEntry(
          action: MediaViewerMenuAction.copyImage,
          icon: Icon(Icons.image_outlined),
          label: AppLocalizations.of(context)!.copyImage,
        ),
      CardMenuEntry(
        action: MediaViewerMenuAction.share,
        icon: ShareArrowIcon(),
        label: AppLocalizations.of(context)!.share,
      ),
      if (canViewOriginalMessage)
        CardMenuEntry(
          action: MediaViewerMenuAction.viewOriginalMessage,
          icon: Icon(Icons.forum_outlined),
          label: AppLocalizations.of(context)!.viewOriginalMessage,
        ),
      CardMenuEntry(
        action: MediaViewerMenuAction.download,
        icon: Icon(Icons.download_outlined),
        label: AppLocalizations.of(context)!.saveToDevice,
      ),
      if (canDelete)
        CardMenuEntry(
          action: MediaViewerMenuAction.deleteForMe,
          icon: Icon(Icons.delete_outline),
          label: AppLocalizations.of(context)!.deleteForMeOnly,
          destructive: true,
        ),
      if (canRecall)
        CardMenuEntry(
          action: MediaViewerMenuAction.recall,
          icon: Icon(Icons.undo),
          label: AppLocalizations.of(context)!.recallSelectedConfirmAction,
          destructive: true,
        ),
    ],
  );
}
