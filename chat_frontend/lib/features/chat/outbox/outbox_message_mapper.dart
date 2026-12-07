import '../../../data/models/message.dart';
import '../../../data/outbox/outbox_entry.dart';

const _gifMime = 'image/gif';

/// Dựng bong bóng tạm cho một tin chưa được server xác nhận.
///
/// `id` = clientMessageId: đúng quy ước bản optimistic cũ, nên luật gộp tin
/// theo clientMessageId ở cache và realtime nhận ra bản tạm này.
ChatMessage toPendingChatMessage(OutboxEntry entry, String myUserId) {
  final payload = entry.payload;
  final attachment = payload.attachment ?? _placeholderAttachment(payload);
  return ChatMessage(
    id: entry.clientMessageId,
    clientMessageId: entry.clientMessageId,
    from: myUserId,
    to: entry.target.conversationId,
    text: payload.text,
    // Mốc soạn / bấm Gửi lại gần nhất — cùng chiều với thứ tự gửi (data-model).
    ts: entry.windowStartedAt,
    status: entry.isFailed ? MessageStatus.failed : MessageStatus.sending,
    contentType: _contentTypeOf(payload, attachment),
    attachment: attachment,
    sticker: payload.sticker,
    contact: payload.contact,
    location: payload.location,
    replyTo: payload.replyToMessageId == null
        ? null
        : ReplyToRef(messageId: payload.replyToMessageId!),
    mentionedUserIds: payload.mentionedUserIds,
    mentionsAll: payload.mentionsAll,
    format: payload.format,
  );
}

/// Tệp chưa lên server: chưa có id / url — bong bóng dùng xem trước cục bộ.
Attachment? _placeholderAttachment(OutboxPayload payload) {
  final file = payload.pendingFile;
  if (file != null) {
    return Attachment(
      url: '',
      mime: file.mime,
      size: file.size,
      name: file.name,
      width: file.width,
      height: file.height,
      durationMs: file.durationMs,
    );
  }
  if (payload.gifSlug != null) {
    return const Attachment(url: '', mime: _gifMime, size: 0, name: 'GIF');
  }
  return null;
}

String _contentTypeOf(OutboxPayload payload, Attachment? attachment) {
  if (attachment != null) {
    if (attachment.mime.startsWith('image/')) return 'image';
    if (attachment.mime.startsWith('video/')) return 'video';
    return 'file';
  }
  if (payload.sticker != null) return 'sticker';
  if (payload.contact != null) return 'contact';
  if (payload.location != null) return 'location';
  return 'text';
}
