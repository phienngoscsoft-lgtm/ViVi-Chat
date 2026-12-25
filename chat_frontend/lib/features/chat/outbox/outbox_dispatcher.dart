import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/attachment_repository.dart';
import '../../../data/gif_repository.dart';
import '../../../data/message_repository.dart';
import '../../../data/models/message.dart';
import '../../../data/my_documents_repository.dart';
import '../../../data/outbox/outbox_blob_store.dart';
import '../../../data/outbox/outbox_entry.dart';
import '../../../data/room_repository.dart';
import '../media/video_send_preparation.dart';
import '../state/conversations_notifier.dart';
import 'send_failure_classifier.dart';

/// Gửi MỘT mục hàng đợi tới server: chuẩn bị tệp (nếu có) rồi gửi tin đúng
/// endpoint theo loại hội thoại.
///
/// Không tự thử lại, không đổi trạng thái hàng đợi — ném lỗi để [MessageOutbox]
/// phân loại. Tách riêng để test hàng đợi thay được bằng bản giả.
class OutboxDispatcher {
  final Ref _ref;

  OutboxDispatcher(this._ref);

  Future<ChatMessage> send(
    OutboxEntry entry, {
    required OutboxBlobStore blobs,
    required Future<void> Function(Attachment uploaded) onAttachmentReady,
    required void Function(double progress) onUploadProgress,
  }) async {
    var payload = entry.payload;
    if (payload.needsAttachmentPreparation) {
      final uploaded = await _prepareAttachment(
        payload,
        blobs,
        onUploadProgress,
      );
      // Lưu ngay để lần gửi lại sau không phải tải lên lần nữa (FR-022).
      await onAttachmentReady(uploaded);
      payload = payload.withAttachment(uploaded);
    }
    return _sendMessage(entry, payload);
  }

  /// Ghi tin thật vào cache hội thoại và nhờ danh sách hội thoại đồng bộ lại.
  ///
  /// Không chờ lượt đồng bộ: hàng đợi gửi lần lượt từng tin, chờ ở đây thì mạng
  /// yếu là tin này kẹt "Đang gửi…" dù đã tới nơi và chặn luôn tin kế tiếp.
  Future<void> afterDelivered(OutboxEntry entry, ChatMessage delivered) async {
    await _ref
        .read(messageRepositoryProvider)
        .replaceTempMessage(entry.chatId, entry.clientMessageId, delivered);
    try {
      unawaited(
        _ref.read(conversationsProvider.notifier).triggerBackgroundSync(),
      );
    } catch (e) {
      // Danh sách hội thoại tự đồng bộ ở nhịp sau; tin đã gửi xong rồi.
      debugPrint('[OUTBOX] đồng bộ danh sách hội thoại lỗi: $e');
    }
  }

  Future<Attachment> _prepareAttachment(
    OutboxPayload payload,
    OutboxBlobStore blobs,
    void Function(double progress) onUploadProgress,
  ) async {
    final gifSlug = payload.gifSlug;
    if (gifSlug != null) {
      return _ref.read(gifRepositoryProvider).importGif(gifSlug);
    }
    final file = payload.pendingFile!;
    final original = await blobs.get(file.blobKey);
    if (original == null) throw const OutboxLocalFileMissingException();
    // Video nén về ≤720p trước khi tải. Lúc nén chưa báo tiến độ nên vòng trên
    // bong bóng quay không xác định: hàng đợi không cho tiến độ lùi, báo % nén
    // rồi về 0 cho % tải lên là không được.
    final video = file.mime.startsWith('video/')
        ? await prepareVideoBytesForSend(original, name: file.name)
        : null;
    return _ref
        .read(attachmentRepositoryProvider)
        .upload(
          video?.bytes ?? original,
          filename: video?.name ?? file.name,
          durationMs: file.durationMs,
          onProgress: onUploadProgress,
        );
  }

  Future<ChatMessage> _sendMessage(OutboxEntry entry, OutboxPayload payload) {
    final target = entry.target;
    return switch (target.kind) {
      OutboxTargetKind.dm =>
        _ref
            .read(messageRepositoryProvider)
            .sendDm(
              target.conversationId,
              payload.text,
              clientId: entry.clientMessageId,
              replyToMessageId: payload.replyToMessageId,
              attachment: payload.attachment,
              stickerId: payload.sticker?.id,
              contact: payload.contact,
              location: payload.location,
              format: payload.format,
            ),
      OutboxTargetKind.room =>
        _ref
            .read(roomRepositoryProvider)
            .sendRoomMessage(
              target.conversationId,
              payload.text,
              clientId: entry.clientMessageId,
              replyToMessageId: payload.replyToMessageId,
              attachment: payload.attachment,
              stickerId: payload.sticker?.id,
              contact: payload.contact,
              location: payload.location,
              mentionedUserIds: payload.mentionedUserIds,
              mentionsAll: payload.mentionsAll,
              format: payload.format,
            ),
      OutboxTargetKind.self =>
        _ref
            .read(myDocumentsRepositoryProvider)
            .sendMessage(
              payload.text,
              clientId: entry.clientMessageId,
              replyToMessageId: payload.replyToMessageId,
              attachment: payload.attachment,
              stickerId: payload.sticker?.id,
              contact: payload.contact,
              location: payload.location,
              format: payload.format,
            ),
    };
  }
}

final outboxDispatcherProvider = Provider<OutboxDispatcher>(
  OutboxDispatcher.new,
);
