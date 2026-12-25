import '../../core/text/inline_format_delimiters.dart';
import 'appointment.dart';
import 'attachment.dart';
import 'avatar.dart';
import 'contact_ref.dart';
import 'link_preview.dart';
import 'location_ref.dart';
import 'message_text_format.dart';
import 'call.dart';
import 'poll.dart';
import 'sticker.dart';
import '../../core/l10n/current_l10n.dart';

export 'appointment.dart';
export 'attachment.dart';
export 'contact_ref.dart';
export 'link_preview.dart';
export 'location_ref.dart';
export 'message_text_format.dart';
export 'call.dart';
export 'poll.dart';
export 'sticker.dart';

enum MessageStatus { sending, sent, failed }

/// Một bản ghi reaction của một user trên một message — phía server đẩy về.
class MessageReaction {
  final String userId;
  final String emoji;
  final int ts;

  const MessageReaction({
    required this.userId,
    required this.emoji,
    required this.ts,
  });

  factory MessageReaction.fromJson(Map<String, dynamic> json) =>
      MessageReaction(
        userId: json['userId'] as String,
        emoji: json['emoji'] as String,
        ts: (json['ts'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {'userId': userId, 'emoji': emoji, 'ts': ts};
}

/// Feature 003 — Snapshot tin gốc được quote khi gửi reply.
/// `snippet` và `senderName` là snapshot tại thời điểm gửi; `isRecalled` được
/// server tính runtime tại mỗi response (re-evaluate qua trạng thái thực tế
/// của tin gốc).
class ReplyToRef {
  final String messageId;
  final String? snippet;
  final String? senderName;
  final bool isRecalled;

  const ReplyToRef({
    required this.messageId,
    this.snippet,
    this.senderName,
    this.isRecalled = false,
  });

  factory ReplyToRef.fromJson(Map<String, dynamic> json) => ReplyToRef(
    messageId: json['messageId'] as String,
    snippet: json['snippet'] as String?,
    senderName: json['senderName'] as String?,
    isRecalled: json['isRecalled'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'messageId': messageId,
    if (snippet != null) 'snippet': snippet,
    if (senderName != null) 'senderName': senderName,
    'isRecalled': isRecalled,
  };
}

class ChatMessage {
  final String id;
  final String from;
  final String to;
  final String text;

  /// Bản [text] đã được server dịch `<@userId>` thành "@Tên" bằng tên hiển thị
  /// toàn cục. Khung chat KHÔNG dùng trường này — nó tự dịch từ [text] để ra
  /// đúng biệt danh người xem đặt; nhưng danh sách hội thoại và thông báo không
  /// có danh sách thành viên trong tay nên phải dùng bản dựng sẵn này.
  ///
  /// Null với server cũ chưa gửi trường này → phía dùng lùi về [text].
  final String? previewText;

  final int ts;
  final String? clientMessageId;
  final List<MessageReaction> reactions;

  /// Tên hiển thị của người gửi, do server đính kèm cho tin nhắn nhóm broadcast
  /// realtime. Null với DM. Dùng để render preview `sender: text` trong
  /// danh sách hội thoại ngay khi tin đến, không phải chờ load room members.
  final String? senderName;

  /// Feature 032 — Avatar người gửi, server đính kèm cho tin nhắn nhóm broadcast
  /// realtime (cùng lý do với [senderName]). Null với DM, với tin của người chưa
  /// đặt avatar, và với server cũ chưa gửi trường này.
  ///
  /// Nguồn DUY NHẤT đủ tin cậy để vẽ avatar người gửi lên thông báo hệ thống:
  /// lúc thông báo nổi lên, app thường không mở nhóm đó nên không có sẵn danh
  /// sách thành viên trong bộ nhớ, mà chờ tải thì thông báo sẽ trễ (FR-006).
  final Avatar? senderAvatar;

  /// Feature 029 — Vai trò HIỆN TẠI của người gửi trong nhóm ("admin" |
  /// "member"). Null với DM và kho cá nhân. Server luôn gửi trường này; việc có
  /// vẽ nhãn hay không do cờ `highlightAdminMessages` của nhóm quyết định ở
  /// phía client, nên gạt cờ không phải nạp lại lịch sử.
  final String? senderRole;

  /// Feature 003 — Tin đã thu hồi: text=null/rỗng, UI render placeholder.
  final bool isRecalled;

  /// Feature 003 — Tin được tạo qua forward: UI render nhãn "Đã chuyển tiếp".
  final bool isForwarded;

  /// Feature 003 — Caller đã bookmark tin này. Cá nhân — peer không thấy.
  final bool isBookmarked;

  /// Feature 003 — Nếu non-null: tin này là reply có quote panel.
  final ReplyToRef? replyTo;

  /// Feature 008 — Kind tin: "text" | "image" | "video". Cho phép bubble switch
  /// widget render (text bình thường vs image/video preview). Default "text"
  /// để tin cũ (trước migration) không bị gãy parse.
  final String contentType;

  /// Feature 008 — Đính kèm ảnh/video; null nếu tin chỉ text.
  final Attachment? attachment;

  /// Feature 011 — Sticker preset; null nếu tin không phải sticker.
  /// Cũng null nếu sticker đã bị admin hard-delete (FE render fallback).
  final Sticker? sticker;

  /// Feature 012 — Contact card snapshot; null nếu tin không phải contact.
  /// Snapshot tại send-time, không live re-fetch khi user đổi tên.
  final ContactRef? contact;

  /// Feature 017 — Rich link preview cho tin text có URL. Null khi tin
  /// không có URL hoặc fetcher chưa chạy/lỗi. Có thể được cập nhật runtime
  /// qua event `message.link_preview.updated` (copyWith).
  final LinkPreview? linkPreview;

  /// Feature 015 — Nhắc hẹn (Appointment card).
  final Appointment? appointment;

  /// Feature Vị trí — snapshot toạ độ chia sẻ; null nếu tin không phải location.
  final LocationRef? location;

  /// Feature Bình chọn — trạng thái poll; null nếu tin không phải poll. Cập
  /// nhật runtime qua event `poll.updated` (copyWith).
  final Poll? poll;

  /// Feature 017 (call) — lịch sử cuộc gọi; null nếu tin không phải call.
  /// Snapshot tại thời điểm cuộc gọi kết thúc, không cập nhật runtime.
  final CallRef? call;

  /// @mention — userId người được nhắc (do server xác thực & lưu bền theo id).
  /// Client dùng để quyết định "mình có bị nhắc không" thay cho so khớp text.
  final List<String> mentionedUserIds;

  /// @mention — tin nhắc cả nhóm (@All).
  final bool mentionsAll;

  /// Feature 040 — định dạng chữ (kiểu chữ theo vị trí + dòng danh sách).
  /// Null với tin không định dạng, tin cũ, tin đã thu hồi. Có mặt (kể cả rỗng)
  /// thì KHÔNG áp luật cặp dấu `*…*` cũ khi vẽ.
  final MessageTextFormat? format;

  /// Quản lý trạng thái gửi tin nhắn cục bộ (Optimistic UI).
  final MessageStatus status;

  const ChatMessage({
    required this.id,
    required this.from,
    required this.to,
    required this.text,
    this.previewText,
    required this.ts,
    this.clientMessageId,
    this.reactions = const [],
    this.senderName,
    this.senderAvatar,
    this.senderRole,
    this.isRecalled = false,
    this.isForwarded = false,
    this.isBookmarked = false,
    this.replyTo,
    this.contentType = 'text',
    this.attachment,
    this.sticker,
    this.contact,
    this.linkPreview,
    this.appointment,
    this.location,
    this.poll,
    this.call,
    this.mentionedUserIds = const [],
    this.mentionsAll = false,
    this.format,
    this.status = MessageStatus.sent,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawReactions = json['reactions'] as List?;
    final replyToRaw = json['replyTo'] as Map<String, dynamic>?;
    final attachmentRaw = json['attachment'] as Map<String, dynamic>?;
    final stickerRaw = json['sticker'] as Map<String, dynamic>?;
    final contactRaw = json['contact'] as Map<String, dynamic>?;
    final linkPreviewRaw = json['linkPreview'] as Map<String, dynamic>?;
    final appointmentRaw = json['appointment'] as Map<String, dynamic>?;
    final locationRaw = json['location'] as Map<String, dynamic>?;
    final pollRaw = json['poll'] as Map<String, dynamic>?;
    final callRaw = json['call'] as Map<String, dynamic>?;

    final statusStr = json['status'] as String?;
    final status = MessageStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => MessageStatus.sent,
    );

    return ChatMessage(
      id: json['id'] as String,
      from: json['from'] as String,
      to: json['to'] as String,
      text: (json['text'] as String?) ?? '',
      ts: (json['ts'] as num).toInt(),
      previewText: json['previewText'] as String?,
      clientMessageId: json['clientMessageId'] as String?,
      senderName: json['senderName'] as String?,
      senderAvatar: Avatar.fromJsonOrNull(json['senderAvatar']),
      senderRole: json['senderRole'] as String?,
      reactions: rawReactions == null
          ? const []
          : rawReactions
                .cast<Map<String, dynamic>>()
                .map(MessageReaction.fromJson)
                .toList(growable: false),
      isRecalled: json['isRecalled'] as bool? ?? false,
      isForwarded: json['isForwarded'] as bool? ?? false,
      isBookmarked: json['isBookmarked'] as bool? ?? false,
      replyTo: replyToRaw == null ? null : ReplyToRef.fromJson(replyToRaw),
      attachment: attachmentRaw == null
          ? null
          : Attachment.fromJson(attachmentRaw),
      contentType: () {
        final raw = (json['contentType'] as String?) ?? 'text';
        if (raw == 'file' && attachmentRaw != null) {
          final mime = (attachmentRaw['mime'] as String?) ?? '';
          if (mime.startsWith('audio/')) {
            return 'audio';
          }
        }
        return raw;
      }(),
      sticker: stickerRaw == null ? null : Sticker.fromJson(stickerRaw),
      contact: contactRaw == null ? null : ContactRef.fromJson(contactRaw),
      linkPreview: linkPreviewRaw == null
          ? null
          : LinkPreview.fromJson(linkPreviewRaw),
      appointment: appointmentRaw == null
          ? null
          : Appointment.fromJson(appointmentRaw),
      location: locationRaw == null ? null : LocationRef.fromJson(locationRaw),
      poll: pollRaw == null ? null : Poll.fromJson(pollRaw),
      call: callRaw == null ? null : CallRef.fromJson(callRaw),
      mentionedUserIds:
          (json['mentionedUserIds'] as List?)
              ?.map((e) => e as String)
              .toList(growable: false) ??
          const [],
      mentionsAll: json['mentionsAll'] as bool? ?? false,
      format: MessageTextFormat.tryParse(json['format']),
      status: status,
    );
  }

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(ts);

  /// Chuỗi hiển thị ngắn gọn cho preview (danh sách hội thoại, thông báo, panel
  /// trích dẫn của tin trả lời): dùng [text] nếu có (vd ảnh có caption), ngược
  /// lại dựng nhãn theo [contentType] (vd "[Sticker]"). Xem [contentTypeSnippet].
  /// Text được bóc dấu định dạng inline: mọi nơi tiêu thụ chuỗi này đều là
  /// `Text` thuần, dấu `*`/`_` sẽ lộ ra như rác chữ.
  /// Tin mang [format] (feature 040) giữ nguyên dấu người gửi cố ý gõ.
  String get previewSnippet => text.isNotEmpty
      ? (format != null ? text : stripInlineMarkdown(text))
      : contentTypeSnippet(contentType, fileName: attachment?.name);

  /// Tin có tệp đính kèm (ảnh, video, tệp) kèm lời nhắn — phần chữ tách được khỏi
  /// tệp khi chuyển tiếp.
  bool get hasAttachmentCaption =>
      !isRecalled && attachment != null && text.trim().isNotEmpty;

  /// Loại tin backend từ chối thu hồi (`409 RECALL_NOT_ALLOWED`): tin hệ thống
  /// và lịch sử cuộc gọi do server sinh, bình chọn và nhắc hẹn vì còn dữ liệu
  /// con của người khác (phiếu bầu, lời nhắc) mà thu hồi không dọn được.
  /// Giữ đồng bộ với `RecallService.NON_RECALLABLE_CONTENT_TYPES` ở backend.
  static const _nonRecallableContentTypes = {
    'system',
    'call',
    'poll',
    'appointment',
  };

  /// Tin nhắn gửi đã quá 24 giờ hay chưa.
  bool get isOlderThan24Hours {
    if (ts <= 0) return false;
    final sentTime = DateTime.fromMillisecondsSinceEpoch(ts);
    return DateTime.now().difference(sentTime).inHours >= 24;
  }

  /// Người gửi có thể thấy menu thu hồi tin này hay không (chưa thu hồi + đúng loại tin).
  /// Người gọi tự kiểm tra mình có phải người gửi hay không.
  bool get isRecallable =>
      !isRecalled && !_nonRecallableContentTypes.contains(contentType);

  /// Chuyển tiếp được tin này không.
  ///
  /// Nhắc hẹn gắn chặt với hội thoại tạo ra nó (người được giao, lịch nhắc,
  /// quyền sửa/huỷ) nên không chuyển tiếp — backend cũng từ chối bằng
  /// `FORWARD_NOT_SUPPORTED`. Tin đã thu hồi thì không còn nội dung để gửi đi.
  bool get isForwardable => !isRecalled && contentType != 'appointment';

  /// Feature 030 (FR-011) — Lưu được vào kho cá nhân "My Documents" hay không.
  ///
  /// Chặt hơn [isForwardable] ở ba loại: tin hệ thống và nhật ký cuộc gọi không
  /// phải nội dung người dùng; bình chọn thì phiếu vẫn thuộc hội thoại gốc nên
  /// bản trong kho sẽ chết theo nó — trái với điều kho hứa là nội dung đã cất
  /// thì còn mãi. Cùng bộ điều kiện với `MyDocumentsSaveService` ở backend.
  bool get isSavableToMyDocuments =>
      isForwardable &&
      contentType != 'system' &&
      contentType != 'call' &&
      contentType != 'poll';

  /// Tải tệp đính kèm của tin này về máy được hay không.
  ///
  /// Chỉ tin có attachment thật (ảnh / video / tệp / tin thoại) mới tải được;
  /// sticker, danh thiếp, bình chọn… không có tệp nguồn để lưu. Tin đã thu hồi
  /// thì link đính kèm cũng đã bị thu.
  bool get isDownloadable => !isRecalled && attachment != null;

  /// Có chữ để chép vào clipboard hay không.
  ///
  /// Ảnh / tệp / sticker gửi trần đều mang `text` rỗng, và tin đã thu hồi thì
  /// nội dung cũng đã bị gỡ — mục "Copy tin nhắn" ở những tin đó chỉ dẫn tới
  /// một clipboard rỗng. Ảnh **có** lời nhắn kèm thì vẫn chép được caption.
  bool get hasCopyableText => !isRecalled && text.trim().isNotEmpty;

  /// Copy được ảnh của tin này lên clipboard hệ thống hay không.
  ///
  /// Hẹp hơn [isDownloadable]: chỉ ảnh mới dán được sang app khác dưới dạng
  /// ảnh; video và tệp thường thì clipboard chỉ nhận đường dẫn, không phải nội
  /// dung. Ảnh động (GIF) vẫn copy được nhưng bên nhận chỉ có khung đầu — đó
  /// cũng là cách Zalo/trình duyệt xử lý.
  bool get isImageCopyable => !isRecalled && (attachment?.isImage ?? false);

  /// Feature 039 — có mục "Lưu thành sticker" hay không (FR-024).
  ///
  /// Ảnh tĩnh thì đi qua bước cắt; sticker CÁ NHÂN thì lưu thẳng, dùng chung ảnh.
  /// GIF không được vì sticker cá nhân bản này chỉ nhận ảnh tĩnh; sticker hệ
  /// thống thì vốn đã có sẵn trong bảng chọn của mọi người.
  bool get isSavableAsSticker {
    if (isRecalled) return false;
    if (sticker?.personal ?? false) return true;
    final image = attachment;
    return image != null && image.isImage && image.mime != 'image/gif';
  }

  /// Tạo bản sao với một số field thay đổi. Dùng cho realtime update khi
  /// server publish event (recall / forward label cập nhật / bookmark sync …).
  ChatMessage copyWith({
    String? text,
    List<MessageReaction>? reactions,
    bool? isRecalled,
    bool? isForwarded,
    bool? isBookmarked,
    ReplyToRef? replyTo,
    bool clearReplyTo = false,
    LinkPreview? linkPreview,
    Appointment? appointment,
    bool clearAppointment = false,
    Poll? poll,
    MessageStatus? status,
  }) {
    return ChatMessage(
      id: id,
      from: from,
      to: to,
      text: text ?? this.text,
      previewText: previewText,
      ts: ts,
      clientMessageId: clientMessageId,
      senderName: senderName,
      senderAvatar: senderAvatar,
      senderRole: senderRole,
      contentType: contentType,
      attachment: attachment,
      sticker: sticker,
      contact: contact,
      location: location,
      poll: poll ?? this.poll,
      call: call,
      reactions: reactions ?? this.reactions,
      isRecalled: isRecalled ?? this.isRecalled,
      isForwarded: isForwarded ?? this.isForwarded,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      replyTo: clearReplyTo ? null : (replyTo ?? this.replyTo),
      linkPreview: linkPreview ?? this.linkPreview,
      appointment: clearAppointment ? null : (appointment ?? this.appointment),
      mentionedUserIds: mentionedUserIds,
      mentionsAll: mentionsAll,
      // Thu hồi xoá nội dung — định dạng đi theo nội dung.
      format: (isRecalled ?? this.isRecalled) ? null : format,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'from': from,
    'to': to,
    'text': text,
    if (previewText != null) 'previewText': previewText,
    'ts': ts,
    if (clientMessageId != null) 'clientMessageId': clientMessageId,
    if (senderName != null) 'senderName': senderName,
    if (senderAvatar != null) 'senderAvatar': senderAvatar!.toJson(),
    if (senderRole != null) 'senderRole': senderRole,
    'reactions': reactions.map((r) => r.toJson()).toList(),
    'isRecalled': isRecalled,
    'isForwarded': isForwarded,
    'isBookmarked': isBookmarked,
    if (replyTo != null) 'replyTo': replyTo!.toJson(),
    'contentType': contentType,
    if (attachment != null) 'attachment': attachment!.toJson(),
    if (sticker != null) 'sticker': sticker!.toJson(),
    if (contact != null) 'contact': contact!.toJson(),
    if (location != null) 'location': location!.toJson(),
    if (poll != null) 'poll': poll!.toJson(),
    if (call != null) 'call': call!.toJson(),
    if (linkPreview != null) 'linkPreview': linkPreview!.toJson(),
    if (appointment != null) 'appointment': appointment!.toJson(),
    if (mentionedUserIds.isNotEmpty) 'mentionedUserIds': mentionedUserIds,
    if (mentionsAll) 'mentionsAll': mentionsAll,
    if (format != null) 'format': format!.toJson(),
    'status': status.name,
  };
}

/// Nhãn preview ngắn gọn cho tin không có text (media/sticker/danh thiếp/...).
/// Nguồn chân lý DUY NHẤT cho các nhãn `[...]` — dùng chung ở danh sách hội
/// thoại và preview thông báo để không lệch nhau. Trả `[Phương tiện]` cho loại
/// chưa biết.
///
/// Với tin dạng `file`, nếu biết [fileName] (tên file gốc do người gửi đính kèm)
/// thì hiển thị dạng `[Tài liệu] tên_file` (tên đã rút gọn) — vẫn giữ nhãn loại
/// để không bị nhầm thành tin nhắn text, nhưng kèm tên file cho có ngữ cảnh. Chỉ
/// áp dụng cho `file`: ảnh/video thường có tên tự sinh (IMG_xxxx) nên chỉ cần nhãn.
String contentTypeSnippet(String contentType, {String? fileName}) {
  if (contentType == 'file' && fileName != null && fileName.trim().isNotEmpty) {
    return '$_fileLabel ${shortenFileName(fileName.trim())}';
  }
  final l10n = currentL10n();
  return switch (contentType) {
    'image' => l10n.photoTag,
    'video' => l10n.videoTag,
    'file' => _fileLabel,
    'audio' => l10n.previewAudio,
    'sticker' => l10n.previewSticker,
    'contact' => l10n.previewContact,
    'location' => l10n.locationTag,
    'poll' => l10n.previewPoll,
    'appointment' => l10n.previewAppointment,
    'call' => l10n.previewCall,
    _ => l10n.previewMedia,
  };
}

/// Nhãn loại cho tin đính kèm file — đứng trước tên file trong preview/thông báo
/// (`[Tài liệu] a.pdf`) và cũng là fallback khi không biết tên file.
String get _fileLabel => currentL10n().previewFile;

/// Độ dài tối đa của tên file khi hiển thị trong preview/thông báo.
const int _maxFileNameLength = 40;

/// Rút gọn tên file quá dài nhưng GIỮ phần đuôi mở rộng (vd `.pdf`) để người
/// dùng vẫn nhận ra loại file. Chèn `…` ở giữa. Tên ngắn giữ nguyên.
String shortenFileName(String name) {
  if (name.length <= _maxFileNameLength) return name;
  final dot = name.lastIndexOf('.');
  final ext = (dot > 0 && name.length - dot <= 8) ? name.substring(dot) : '';
  final keep = _maxFileNameLength - ext.length - 1;
  return '${name.substring(0, keep < 1 ? 1 : keep)}…$ext';
}

extension ReplyToRefCopy on ReplyToRef {
  ReplyToRef copyWith({bool? isRecalled, String? snippet}) => ReplyToRef(
    messageId: messageId,
    snippet: snippet ?? this.snippet,
    senderName: senderName,
    isRecalled: isRecalled ?? this.isRecalled,
  );
}
