/// Feature 033 — Mục trong hàng đợi gửi tin: một tin người dùng đã bấm gửi nhưng
/// server chưa xác nhận. Lưu bền trên máy để sống sót qua việc đóng app.
library;

import '../models/attachment.dart';
import '../models/contact_ref.dart';
import '../models/location_ref.dart';
import '../models/message_text_format.dart';
import '../models/sticker.dart';

/// Loại hội thoại đích — quyết định endpoint gửi.
enum OutboxTargetKind { dm, room, self }

/// Hội thoại đích của một tin chờ gửi.
class OutboxTarget {
  final OutboxTargetKind kind;

  /// peerId (DM), roomId (nhóm) hoặc id kho cá nhân (My Documents).
  final String conversationId;

  const OutboxTarget(this.kind, this.conversationId);

  /// Khoá của hàng gửi tuần tự: mỗi hội thoại một hàng.
  String get conversationKey => '${kind.name}:$conversationId';

  factory OutboxTarget.fromJson(Map<String, dynamic> json) => OutboxTarget(
    OutboxTargetKind.values.byName(json['kind'] as String),
    json['conversationId'] as String,
  );

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'conversationId': conversationId,
  };

  @override
  bool operator ==(Object other) =>
      other is OutboxTarget &&
      other.kind == kind &&
      other.conversationId == conversationId;

  @override
  int get hashCode => Object.hash(kind, conversationId);
}

/// Trạng thái vòng đời của mục (xem data-model.md).
enum OutboxEntryState {
  /// Đang chờ tới lượt gửi.
  queued,

  /// Lần thử trước lỗi tạm thời, đợi tới [OutboxEntry.nextAttemptAt].
  waiting,

  /// Đang gửi — chỉ tồn tại trong RAM của vòng gửi.
  sending,

  /// Không gửi được, chờ người dùng Gửi lại hoặc Xoá.
  failed,
}

/// Tệp chưa tải lên. Bytes nằm ở kho blob, khoá [blobKey].
class PendingFile {
  final String blobKey;
  final String name;
  final String mime;
  final int size;
  final int? width;
  final int? height;
  final int? durationMs;

  const PendingFile({
    required this.blobKey,
    required this.name,
    required this.mime,
    required this.size,
    this.width,
    this.height,
    this.durationMs,
  });

  factory PendingFile.fromJson(Map<String, dynamic> json) => PendingFile(
    blobKey: json['blobKey'] as String,
    name: json['name'] as String,
    mime: json['mime'] as String,
    size: (json['size'] as num).toInt(),
    width: (json['width'] as num?)?.toInt(),
    height: (json['height'] as num?)?.toInt(),
    durationMs: (json['durationMs'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'blobKey': blobKey,
    'name': name,
    'mime': mime,
    'size': size,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (durationMs != null) 'durationMs': durationMs,
  };
}

/// Toàn bộ nội dung cần gửi — giữ đủ để Gửi lại không mất gì (FR-015).
class OutboxPayload {
  final String text;
  final String? replyToMessageId;

  /// Giữ cả sticker (không chỉ id) để bong bóng chờ vẽ được ảnh sticker.
  final Sticker? sticker;
  final ContactRef? contact;
  final LocationRef? location;
  final List<String> mentionedUserIds;
  final bool mentionsAll;

  /// Feature 040 — định dạng chữ; lưu bền cùng tin chờ để Gửi lại không mất kiểu.
  final MessageTextFormat? format;

  /// Tệp đã có trên server — có thì không tải lên lại (FR-022).
  final Attachment? attachment;
  final PendingFile? pendingFile;

  /// GIF chưa được server tải về kho.
  final String? gifSlug;

  const OutboxPayload({
    this.text = '',
    this.replyToMessageId,
    this.sticker,
    this.contact,
    this.location,
    this.mentionedUserIds = const [],
    this.mentionsAll = false,
    this.format,
    this.attachment,
    this.pendingFile,
    this.gifSlug,
  });

  /// Còn bước chuẩn bị tệp (tải lên / nhập GIF) trước khi gửi tin.
  bool get needsAttachmentPreparation =>
      attachment == null && (pendingFile != null || gifSlug != null);

  OutboxPayload withAttachment(Attachment uploaded) => OutboxPayload(
    text: text,
    replyToMessageId: replyToMessageId,
    sticker: sticker,
    contact: contact,
    location: location,
    mentionedUserIds: mentionedUserIds,
    mentionsAll: mentionsAll,
    format: format,
    attachment: uploaded,
    pendingFile: pendingFile,
    gifSlug: gifSlug,
  );

  factory OutboxPayload.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? objectAt(String key) =>
        json[key] as Map<String, dynamic>?;
    return OutboxPayload(
      text: json['text'] as String? ?? '',
      replyToMessageId: json['replyToMessageId'] as String?,
      sticker: objectAt('sticker') == null
          ? null
          : Sticker.fromJson(objectAt('sticker')!),
      contact: objectAt('contact') == null
          ? null
          : ContactRef.fromJson(objectAt('contact')!),
      location: objectAt('location') == null
          ? null
          : LocationRef.fromJson(objectAt('location')!),
      mentionedUserIds:
          (json['mentionedUserIds'] as List?)?.cast<String>() ?? const [],
      mentionsAll: json['mentionsAll'] as bool? ?? false,
      format: MessageTextFormat.tryParse(json['format']),
      attachment: objectAt('attachment') == null
          ? null
          : Attachment.fromJson(objectAt('attachment')!),
      pendingFile: objectAt('pendingFile') == null
          ? null
          : PendingFile.fromJson(objectAt('pendingFile')!),
      gifSlug: json['gifSlug'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'text': text,
    if (replyToMessageId != null) 'replyToMessageId': replyToMessageId,
    if (sticker != null) 'sticker': sticker!.toJson(),
    if (contact != null) 'contact': contact!.toJson(),
    if (location != null) 'location': location!.toJson(),
    if (mentionedUserIds.isNotEmpty) 'mentionedUserIds': mentionedUserIds,
    if (mentionsAll) 'mentionsAll': mentionsAll,
    if (format != null) 'format': format!.toJson(),
    if (attachment != null) 'attachment': attachment!.toJson(),
    if (pendingFile != null) 'pendingFile': pendingFile!.toJson(),
    if (gifSlug != null) 'gifSlug': gifSlug,
  };
}

/// Một tin chờ gửi.
class OutboxEntry {
  final String clientMessageId;
  final String accountId;
  final OutboxTarget target;

  /// Khoá cache tin nhắn của màn chat (id hội thoại mà màn chat đang dùng).
  final String chatId;

  /// Thứ tự gửi và hiển thị trong cùng tài khoản — tăng đơn điệu.
  final int sequence;
  final int createdAt;

  /// Mốc tính hạn tự gửi lại; đặt lại khi người dùng bấm Gửi lại.
  final int windowStartedAt;
  final OutboxEntryState state;
  final int attempts;
  final int? nextAttemptAt;
  final String? failureCode;
  final String? failureMessage;
  final OutboxPayload payload;

  const OutboxEntry({
    required this.clientMessageId,
    required this.accountId,
    required this.target,
    required this.chatId,
    required this.sequence,
    required this.createdAt,
    required this.windowStartedAt,
    required this.payload,
    this.state = OutboxEntryState.queued,
    this.attempts = 0,
    this.nextAttemptAt,
    this.failureCode,
    this.failureMessage,
  });

  bool get isFailed => state == OutboxEntryState.failed;

  OutboxEntry copyWith({
    int? sequence,
    int? windowStartedAt,
    OutboxEntryState? state,
    int? attempts,
    int? Function()? nextAttemptAt,
    String? Function()? failureCode,
    String? Function()? failureMessage,
    OutboxPayload? payload,
  }) => OutboxEntry(
    clientMessageId: clientMessageId,
    accountId: accountId,
    target: target,
    chatId: chatId,
    sequence: sequence ?? this.sequence,
    createdAt: createdAt,
    windowStartedAt: windowStartedAt ?? this.windowStartedAt,
    state: state ?? this.state,
    attempts: attempts ?? this.attempts,
    nextAttemptAt: nextAttemptAt != null ? nextAttemptAt() : this.nextAttemptAt,
    failureCode: failureCode != null ? failureCode() : this.failureCode,
    failureMessage: failureMessage != null
        ? failureMessage()
        : this.failureMessage,
    payload: payload ?? this.payload,
  );

  factory OutboxEntry.fromJson(Map<String, dynamic> json) {
    final storedState = OutboxEntryState.values.byName(json['state'] as String);
    return OutboxEntry(
      clientMessageId: json['clientMessageId'] as String,
      accountId: json['accountId'] as String,
      target: OutboxTarget.fromJson(json['target'] as Map<String, dynamic>),
      chatId: json['chatId'] as String,
      sequence: (json['sequence'] as num).toInt(),
      createdAt: (json['createdAt'] as num).toInt(),
      windowStartedAt: (json['windowStartedAt'] as num).toInt(),
      // App bị đóng giữa lúc gửi thì kết quả lần gửi đó không bao giờ tới —
      // coi như chưa gửi; server chống trùng nên gửi lại là an toàn (FR-004).
      state: storedState == OutboxEntryState.sending
          ? OutboxEntryState.queued
          : storedState,
      attempts: (json['attempts'] as num?)?.toInt() ?? 0,
      nextAttemptAt: (json['nextAttemptAt'] as num?)?.toInt(),
      failureCode: json['failureCode'] as String?,
      failureMessage: json['failureMessage'] as String?,
      payload: OutboxPayload.fromJson(json['payload'] as Map<String, dynamic>),
    );
  }

  Map<String, dynamic> toJson() => {
    'clientMessageId': clientMessageId,
    'accountId': accountId,
    'target': target.toJson(),
    'chatId': chatId,
    'sequence': sequence,
    'createdAt': createdAt,
    'windowStartedAt': windowStartedAt,
    'state': state.name,
    'attempts': attempts,
    if (nextAttemptAt != null) 'nextAttemptAt': nextAttemptAt,
    if (failureCode != null) 'failureCode': failureCode,
    if (failureMessage != null) 'failureMessage': failureMessage,
    'payload': payload.toJson(),
  };
}
