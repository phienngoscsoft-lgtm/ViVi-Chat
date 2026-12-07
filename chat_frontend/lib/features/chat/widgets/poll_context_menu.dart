import 'package:flutter/material.dart';

import 'package:chat_frontend/l10n/app_localizations.dart';
import 'card_context_menu.dart';
import 'share_arrow_icon.dart';

/// Hành động chọn từ menu ngữ cảnh của thẻ bình chọn.
enum PollMenuAction {
  vote,
  viewDetail,
  togglePin,
  shareInGroup,
  closePoll,

  /// Chỉ có ở thẻ chia sẻ — mở hội thoại chứa bình chọn gốc.
  openSource,
}

/// Feature 026 — menu ngữ cảnh của thẻ bình chọn (ảnh 3 của tham chiếu Zalo).
/// Khung menu và cách neo vào con trỏ nằm ở [showCardContextMenu].
///
/// [canTogglePin] và [canShare] tắt được vì bảng tin hội thoại chỉ có đối tượng
/// `Poll` chứ không có tin nhắn chứa nó: ở đó chỉ gỡ ghim được bình chọn đang
/// ghim (tra ngược qua danh sách ghim), còn ghim mới và chia sẻ thì không.
///
/// [isShared] — thẻ là bản chia sẻ của bình chọn thuộc hội thoại khác: bỏ phiếu
/// và xem danh sách người bình chọn đều phải về hội thoại gốc, nên hai mục đó
/// nhường chỗ cho "Xem bình chọn".
Future<PollMenuAction?> showPollContextMenu(
  BuildContext context, {
  required Offset globalPosition,
  required bool isPinned,
  required bool canVote,
  bool canClose = false,
  bool canTogglePin = true,
  bool canShare = true,
  bool isShared = false,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showCardContextMenu<PollMenuAction>(
    context,
    globalPosition: globalPosition,
    items: [
      if (isShared)
        CardMenuEntry(
          action: PollMenuAction.openSource,
          icon: const Icon(Icons.open_in_new),
          label: l10n.pollViewVotes,
        )
      else ...[
        CardMenuEntry(
          action: PollMenuAction.vote,
          icon: const Icon(Icons.bar_chart_rounded),
          iconColor: const Color(0xFF16A34A),
          label: l10n.pollCreateTitle, // or 'Bình chọn' / l10n.pollCreateTitle
          enabled: canVote,
        ),
        CardMenuEntry(
          action: PollMenuAction.viewDetail,
          icon: const Icon(Icons.info_outline),
          label: l10n.pollViewDetails,
        ),
      ],
      if (canTogglePin)
        CardMenuEntry(
          action: PollMenuAction.togglePin,
          icon: const Icon(Icons.push_pin),
          iconColor: const Color(0xFFEA6A2A),
          label: isPinned ? l10n.pollUnpin : l10n.pollPin,
        ),
      if (canShare)
        CardMenuEntry(
          action: PollMenuAction.shareInGroup,
          icon: const ShareArrowIcon(),
          label: l10n.pollShareToGroup,
        ),
      if (canClose)
        CardMenuEntry(
          action: PollMenuAction.closePoll,
          icon: const Icon(Icons.lock_outline),
          label: l10n.pollEnd,
          destructive: true,
        ),
    ],
  );
}

/// Menu của nút bánh răng ở chân hộp thoại bình chọn — cùng bộ hành động quản
/// lý với menu ngữ cảnh của thẻ, trừ hai mục điều hướng (bỏ phiếu / xem chi
/// tiết) vì người dùng đang ở sẵn trong hộp thoại đó.
///
/// Mục nào có mặt là do nơi gọi quyết định qua ba cờ dưới đây.
Future<PollMenuAction?> showPollSettingsMenu(
  BuildContext context, {
  required Offset globalPosition,
  required bool isPinned,
  bool canTogglePin = true,
  bool canShare = true,
  bool canClose = false,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showCardContextMenu<PollMenuAction>(
    context,
    globalPosition: globalPosition,
    items: [
      if (canTogglePin)
        CardMenuEntry(
          action: PollMenuAction.togglePin,
          icon: const Icon(Icons.push_pin),
          iconColor: const Color(0xFFEA6A2A),
          label: isPinned ? l10n.pollUnpin : l10n.pollPin,
        ),
      if (canShare)
        CardMenuEntry(
          action: PollMenuAction.shareInGroup,
          icon: const ShareArrowIcon(),
          label: l10n.pollShareToGroup,
        ),
      if (canClose)
        CardMenuEntry(
          action: PollMenuAction.closePoll,
          icon: const Icon(Icons.lock_outline),
          label: l10n.pollEnd,
          destructive: true,
        ),
    ],
  );
}
