import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../l10n/app_localizations.dart';

import '../../../data/models/message.dart';
import '../../../data/models/shared_item.dart';
import '../../../services/file_downloader.dart';
import '../search/chat_search_state.dart';
import '../state/chat_interactions_state.dart';
import 'widgets/media_thumb_actions.dart';
import '../../../core/errors/user_facing_error.dart';

/// Xử lý 6 action từ `MediaThumbWithActions` cho 1 [MediaItem] cụ thể.
/// Tách thành function để cả MediaGrid (panel info) và StoragePanel
/// (Kho lưu trữ) reuse — tránh duplicate logic.
///
/// Tham số:
/// - [peerId]: id của peer trong DM hiện tại (bắt buộc để derive channel
///   `hideForMe` và navigate "Xem tin nhắn gốc").
/// - [myUserId]: id của user đang đăng nhập (để derive channel + thông báo
///   sai chủ thể khi thu hồi).
Future<void> handleMediaThumbAction({
  required BuildContext context,
  required WidgetRef ref,
  required MediaThumbActionType action,
  required MediaItem item,
  required String peerId,
  required String myUserId,
}) async {
  final l10n = AppLocalizations.of(context)!;
  void toast(String message) {
    if (context.mounted) {
      AppToast.show(context, message);
    }
  }

  switch (action) {
    case MediaThumbActionType.copy:
      await Clipboard.setData(ClipboardData(text: item.url));
      toast(l10n.toastLinkCopied);
      return;

    case MediaThumbActionType.share:
      // Reuse forward route đã có (feature 003). Build ChatMessage tối thiểu
      // từ MediaItem — forward_screen chỉ dùng `id` để gọi API.
      final msg = _toChatMessage(item, peerId: peerId);
      // context.push không await tới UI close — gọi đồng bộ trước await nào
      // khác để không cross async gap.
      unawaited(context.push('/forward', extra: <ChatMessage>[msg]));
      return;

    case MediaThumbActionType.download:
      await downloadFile(
        item.url,
        filename: _filenameFor(item),
        context: context,
      );
      return;
    case MediaThumbActionType.viewSource:
      ref.read(highlightedMessageIdProvider.notifier).state = MessageHighlight(
        messageId: item.messageId,
        peerId: peerId,
      );
      return;

    case MediaThumbActionType.hideForMe:
      final channel = _channelOf(myUserId, peerId);
      try {
        await ref
            .read(chatInteractionsProvider(channel).notifier)
            .deleteForMe(item.messageId);
        toast(l10n.toastMessageHidden);
      } catch (e) {
        toast(l10n.errHideFailed(friendlyErrorMessage(e)));
      }
      return;

    case MediaThumbActionType.recall:
      final channel = _channelOf(myUserId, peerId);
      try {
        await ref
            .read(chatInteractionsProvider(channel).notifier)
            .recall(item.messageId);
        toast(l10n.toastRecallSuccess);
      } catch (e) {
        toast(l10n.errRecallFailed(friendlyErrorMessage(e)));
      }
      return;
  }
}

String _channelOf(String myUserId, String peerId) {
  final a = myUserId.compareTo(peerId) <= 0 ? myUserId : peerId;
  final b = myUserId.compareTo(peerId) <= 0 ? peerId : myUserId;
  return 'chat:dm:${a}_$b';
}

String _filenameFor(MediaItem item) {
  final uri = Uri.tryParse(item.url);
  if (uri == null || uri.pathSegments.isEmpty) return 'media';
  final last = uri.pathSegments.last;
  return last.isEmpty ? 'media' : last;
}

ChatMessage _toChatMessage(MediaItem item, {required String peerId}) {
  return ChatMessage(
    id: item.messageId,
    from: item.senderId,
    // Field `to` không được forward dùng tới — gán peerId làm placeholder.
    to: peerId,
    text: '',
    ts: item.createdAt.millisecondsSinceEpoch,
    contentType: item.contentType,
    attachment: Attachment(
      url: item.url,
      mime: item.mime ?? 'application/octet-stream',
      size: 0,
      width: item.width,
      height: item.height,
      durationMs: item.durationMs,
    ),
  );
}
