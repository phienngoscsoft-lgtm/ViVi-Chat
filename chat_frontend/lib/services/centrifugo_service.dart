import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:centrifuge/centrifuge.dart' as cent;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_storage.dart';
import 'centrifugo_ws_url.dart';
import '../core/env.dart';
import '../data/centrifugo_repository.dart';
import '../data/models/avatar.dart';
import '../data/models/call_interaction.dart';
import '../data/models/message.dart';
import '../data/models/room_settings.dart';
import '../core/call/call_interaction_constants.dart';

final centrifugoServiceProvider = Provider.autoDispose<CentrifugoService>((
  ref,
) {
  // Khoá theo tài khoản, KHÔNG theo `myUserIdProvider`: provider đó chạy lại ở
  // mỗi lần làm mới access token (~15 phút) dù id không đổi. Service bị dựng lại
  // thì mọi nơi đã `read` service rồi giữ stream (khung chat đang mở, cấu hình
  // nhóm, bảng tin) treo trên service đã dispose và ngừng nhận realtime.
  ref.watch(currentAccountIdProvider);
  final svc = CentrifugoService(ref.watch(centrifugoRepositoryProvider));
  ref.onDispose(svc.dispose);
  return svc;
});

enum CentrifugoState { disconnected, connecting, connected, failed }

/// Sự kiện đẩy từ Centrifugo trên một channel chat. Dùng sealed class để các
/// listener match được giữa "tin nhắn mới" và "reaction đổi" mà không phải
/// đoán field nào tồn tại.
sealed class ChatEvent {
  const ChatEvent();
}

class ChatReadEvent extends ChatEvent {
  final String conversationId;
  final String userId;
  final String lastReadMessageId;
  final int lastReadMessageTs;

  const ChatReadEvent({
    required this.conversationId,
    required this.userId,
    required this.lastReadMessageId,
    required this.lastReadMessageTs,
  });
}

class ChatReadAllSyncEvent extends ChatEvent {
  final String userId;
  final int ts;

  const ChatReadAllSyncEvent({required this.userId, required this.ts});
}

/// Người dùng xóa lịch sử một hội thoại ở phía mình (kiểu Zalo). Đi qua kênh
/// `system:<myId>` để mọi thiết bị của chính user ẩn lịch sử cũ ngay lập tức.
/// `at` = mốc thời gian xóa (ms); tin nhắn tạo sau mốc này vẫn hiển thị.
class ChatHistoryClearedEvent extends ChatEvent {
  final String conversationId;
  final int at;

  const ChatHistoryClearedEvent({
    required this.conversationId,
    required this.at,
  });
}

/// Người dùng xóa hẳn một hội thoại khỏi danh sách ở phía mình (kiểu Zalo).
/// Đi qua kênh `system:<myId>` để mọi thiết bị của chính user gỡ item khỏi danh
/// sách ngay. Khác [ChatHistoryClearedEvent] ở chỗ item bị GỠ chứ không chỉ
/// reset preview; hội thoại tự quay lại khi có tin nhắn mới.
class ChatConversationDeletedEvent extends ChatEvent {
  final String conversationId;
  final int at;

  const ChatConversationDeletedEvent({
    required this.conversationId,
    required this.at,
  });
}

/// Người dùng ẩn ("xoá ở phía tôi") hoặc hoàn tác ẩn một số tin. Đi qua kênh
/// `system:<myId>` — chỉ các thiết bị của chính user nhận được, người khác
/// trong hội thoại không hay biết.
class ChatMessagesHiddenEvent extends ChatEvent {
  final String conversationId;
  final List<String> messageIds;

  /// true = vừa ẩn, false = vừa hoàn tác (hiện lại).
  final bool hidden;
  final int at;

  const ChatMessagesHiddenEvent({
    required this.conversationId,
    required this.messageIds,
    required this.hidden,
    required this.at,
  });
}

/// Feature 031 — Mục rời khỏi kho cá nhân: người dùng xoá ở màn dọn dẹp, hoặc
/// nội dung lưu tạm hết hạn và bị job dọn.
///
/// [usedBytes] đi kèm để thanh dung lượng cập nhật mà không phải gọi lại API.
class MyDocumentsItemsRemovedEvent extends ChatEvent {
  final List<String> messageIds;

  /// `manual` (người dùng xoá) hoặc `expired` (hết hạn tự dọn).
  final String reason;
  final int usedBytes;
  final int at;

  const MyDocumentsItemsRemovedEvent({
    required this.messageIds,
    required this.reason,
    required this.usedBytes,
    required this.at,
  });

  bool get isExpired => reason == 'expired';
}

/// Feature 031 — Một mục lưu tạm vừa được giữ dài hạn ở thiết bị khác.
class MyDocumentsItemKeptEvent extends ChatEvent {
  final String messageId;
  final int usedBytes;
  final int at;

  const MyDocumentsItemKeptEvent({
    required this.messageId,
    required this.usedBytes,
    required this.at,
  });
}

class ChatSubscriptionRecoveredEvent extends ChatEvent {
  final String channel;
  final bool recovered;

  const ChatSubscriptionRecoveredEvent({
    required this.channel,
    required this.recovered,
  });
}

class ChatMessageEvent extends ChatEvent {
  final ChatMessage message;
  const ChatMessageEvent(this.message);
}

class ChatJoinEvent extends ChatEvent {
  final String userId;
  const ChatJoinEvent(this.userId);
}

class ChatLeaveEvent extends ChatEvent {
  final String userId;
  const ChatLeaveEvent(this.userId);
}

/// Reaction của một user thay đổi cho một message cụ thể.
/// `emoji = null` nghĩa là user đó vừa bỏ reaction.
class ChatReactionEvent extends ChatEvent {
  final String messageId;
  final String userId;
  final String? emoji;
  final int ts;

  const ChatReactionEvent({
    required this.messageId,
    required this.userId,
    required this.emoji,
    required this.ts,
  });
}

/// Feature 003 — Tin nhắn bị thu hồi. Tất cả thành viên DM nhận event này;
/// client thay bubble bằng placeholder + cập nhật quote panel của các reply
/// con trỏ tới `messageId`.
class ChatRecalledEvent extends ChatEvent {
  final String messageId;
  final int recalledAt;
  const ChatRecalledEvent({required this.messageId, required this.recalledAt});
}

/// Feature 004 — Một user trong DM đang gõ. Notifier client giữ state trong
/// 3s rồi tự ẩn (không có "stop event" tường minh). Sự kiện không persist.
class ChatTypingEvent extends ChatEvent {
  final String userId;
  final int ts;
  const ChatTypingEvent({required this.userId, required this.ts});
}

/// Feature 004 (mở rộng) — Typing nhận qua kênh `system:<myId>`. Khác
/// [ChatTypingEvent] ở chỗ có thêm `dmKey` để conversations list biết
/// item nào trong list cần hiển thị chỉ báo.
class SystemTypingEvent extends ChatEvent {
  final String userId;
  final String dmKey;
  final int ts;
  const SystemTypingEvent({
    required this.userId,
    required this.dmKey,
    required this.ts,
  });
}

/// Feature 014 — Typing của một nhóm, nhận qua kênh `system:<myId>`. Song song
/// với [SystemTypingEvent] (DM) nhưng mang `conversationId` (roomId) để
/// conversations list biết item nhóm nào cần hiển thị chỉ báo.
class SystemRoomTypingEvent extends ChatEvent {
  final String userId;
  final String conversationId;
  final int ts;
  const SystemRoomTypingEvent({
    required this.userId,
    required this.conversationId,
    required this.ts,
  });
}

/// Pin/unpin của một message — shared cho cả conversation. FE dùng cùng event
/// cho 2 mục đích: cập nhật banner state (pinned/pinnedBy/pinnedAt) và chèn
/// "system message" log vào timeline (eventId/action/actorId/messagePreview/ts).
class ChatPinEvent extends ChatEvent {
  final String messageId;
  final bool pinned;
  final String? pinnedBy;
  final int? pinnedAt;

  // Log entry — đầy đủ cho mọi event (cả pin và unpin).
  final String eventId;
  final String action;
  final String actorId;
  final String messagePreview;
  final int ts;

  const ChatPinEvent({
    required this.messageId,
    required this.pinned,
    required this.pinnedBy,
    required this.pinnedAt,
    required this.eventId,
    required this.action,
    required this.actorId,
    required this.messagePreview,
    required this.ts,
  });
}

/// Feature 017 — Link preview của một tin vừa được fetch xong (OG metadata).
/// Client lookup message theo `messageId` trong list local và copyWith
/// `linkPreview` để swap card render từ plain URL → rich card.
class ChatLinkPreviewUpdatedEvent extends ChatEvent {
  final String messageId;
  final LinkPreview preview;
  const ChatLinkPreviewUpdatedEvent({
    required this.messageId,
    required this.preview,
  });
}

/// Feature 015 — Avatar user/room vừa được cập nhật. Đi qua kênh
/// `system:<receiverId>` (cho user) hoặc `chat:room:<roomId>` (cho room).
/// [avatar] = null nghĩa là chủ thể vừa xoá avatar → client render fallback.
class AvatarUpdatedEvent extends ChatEvent {
  /// "user" hoặc "room".
  final String subject;

  /// userId hoặc roomId của chủ thể vừa đổi avatar.
  final String id;

  /// 4 size URL mới, hoặc null khi xoá.
  final Avatar? avatar;

  final int ts;

  const AvatarUpdatedEvent({
    required this.subject,
    required this.id,
    required this.avatar,
    required this.ts,
  });

  bool get isUser => subject == 'user';
  bool get isRoom => subject == 'room';
}

/// Một người vừa đổi tên hiển thị. Đi qua kênh `system:<receiverId>` của từng
/// người có hội thoại chung, kể cả chính chủ (đa thiết bị).
///
/// [displayName] là tên mà CHÍNH người nhận nhìn thấy: nếu họ đã đặt biệt danh
/// cho người này thì server gửi lại biệt danh, không phải tên mới — nên client
/// cứ ghi đè thẳng, không cần biết có biệt danh hay không.
class ProfileUpdatedEvent extends ChatEvent {
  /// userId của người vừa đổi tên.
  final String id;

  final String displayName;

  final int ts;

  const ProfileUpdatedEvent({
    required this.id,
    required this.displayName,
    required this.ts,
  });

  /// null khi payload thiếu id hoặc tên — không có gì để cập nhật, bỏ qua còn
  /// hơn ghi một tên rỗng đè lên tên đang hiển thị.
  static ProfileUpdatedEvent? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final displayName = json['displayName'] as String?;
    if (id == null || id.isEmpty) return null;
    if (displayName == null || displayName.isEmpty) return null;
    return ProfileUpdatedEvent(
      id: id,
      displayName: displayName,
      ts:
          (json['at'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}

/// Một tài khoản vừa bị quản trị viên khoá, hoặc vừa được mở khoá. Đi qua kênh
/// `system:<receiverId>` của từng người có hội thoại chung với họ.
///
/// Cố ý im lặng: chỉ là tín hiệu để giao diện đúng ngay (khoá ô soạn trong DM,
/// đánh dấu thành viên trong nhóm) — không push, không tin nhắn nào đọng lại
/// trong lịch sử, vì ai bị khoá là chuyện nhân sự.
///
/// Người bị khoá không nhận sự kiện này: kết nối realtime của họ đã bị ngắt, và
/// phía họ có `SessionEndedGate` lo.
class AccountStatusChangedEvent extends ChatEvent {
  /// userId của người vừa đổi trạng thái tài khoản.
  final String userId;

  /// `false` = vừa bị khoá, `true` = vừa được mở khoá.
  final bool active;

  final int at;

  const AccountStatusChangedEvent({
    required this.userId,
    required this.active,
    required this.at,
  });

  /// null khi payload thiếu userId — không biết nói về ai thì bỏ qua còn hơn
  /// làm mới nhầm dữ liệu của người khác.
  static AccountStatusChangedEvent? fromJson(Map<String, dynamic> json) {
    final userId = json['userId'] as String?;
    if (userId == null || userId.isEmpty) return null;
    return AccountStatusChangedEvent(
      userId: userId,
      active: json['active'] as bool? ?? true,
      at:
          (json['at'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}

class SystemConversationEvent extends ChatEvent {
  final String type;
  final String conversationId;
  final int at;
  const SystemConversationEvent({
    required this.type,
    required this.conversationId,
    required this.at,
  });
}

/// Event `message.notify` đến trên kênh cá nhân `system:<userId>`, báo có TIN NHẮN
/// ĐẦU TIÊN của một cuộc trò chuyện mới (DM hoặc nhóm). Người nhận chưa kịp subscribe
/// kênh `chat:dm:*` / `chat:room:*` nên sẽ lỡ tin qua realtime thường; event này mang
/// đủ thông tin để hiện thông báo in-app (âm thanh / banner / badge) ngay lập tức.
class SystemMessageNotifyEvent extends ChatEvent {
  final String conversationId;
  final bool isRoom;

  /// userId người gửi.
  final String from;
  final String senderName;
  final String messageId;
  final String contentType;

  /// Nội dung thô của tin; client tự quyết định hiển thị preview hay generic.
  final String text;

  /// Tên file gốc — chỉ có với tin dạng `file`; dùng để hiện tên file thay cho
  /// nhãn "[Tài liệu]" trong thông báo tin đầu hội thoại. Null khi không có.
  final String? attachmentName;

  /// userId được nhắc trong tin nhóm. Null khi máy chủ bản cũ chưa gửi trường
  /// này — khi đó client mới phải lùi về dò tên trong [text].
  final List<String>? mentionedUserIds;
  final bool mentionsAll;
  final int at;

  const SystemMessageNotifyEvent({
    required this.conversationId,
    required this.isRoom,
    required this.from,
    required this.senderName,
    required this.messageId,
    required this.contentType,
    required this.text,
    this.attachmentName,
    this.mentionedUserIds,
    this.mentionsAll = false,
    required this.at,
  });

  factory SystemMessageNotifyEvent.fromJson(Map<String, dynamic> json) {
    final rawAttachmentName = json['attachmentName'] as String?;
    return SystemMessageNotifyEvent(
      conversationId: json['conversationId'] as String? ?? '',
      isRoom: (json['isRoom'] as bool?) ?? false,
      from: json['from'] as String? ?? '',
      senderName: json['senderName'] as String? ?? '',
      messageId: json['messageId'] as String? ?? '',
      contentType: json['contentType'] as String? ?? 'text',
      text: json['text'] as String? ?? '',
      attachmentName:
          (rawAttachmentName != null && rawAttachmentName.isNotEmpty)
          ? rawAttachmentName
          : null,
      mentionedUserIds: (json['mentionedUserIds'] as List?)
          ?.whereType<String>()
          .toList(),
      mentionsAll: (json['mentionsAll'] as bool?) ?? false,
      at:
          (json['at'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}

/// Nhắc hẹn tới giờ, phát riêng cho từng người nhận trên kênh `system:<userId>`.
///
/// Tách khỏi pill trong hội thoại vì pill không tới được mọi người cần nhắc:
/// người tạo bị lọc như "tin của chính mình", và khi nhắc riêng thì không có pill.
/// Client dựng dải cảnh báo dính từ event này, không qua luật "đang xem thì thôi báo".
class AppointmentReminderEvent extends ChatEvent {
  final String appointmentId;
  final String title;

  /// Hội thoại chứa nhắc hẹn: roomId với nhóm, userId người còn lại với DM.
  final String chatId;
  final bool isRoom;

  /// Tên nhóm / người liên quan, để dải cảnh báo nêu rõ nhắc hẹn thuộc đâu.
  final String contextName;
  final int at;

  /// Avatar 64px của hội thoại (nhóm / người còn lại) cho thông báo hệ thống.
  /// null khi hội thoại chưa có avatar → thông báo dùng icon app.
  final String? avatarUrl;

  const AppointmentReminderEvent({
    required this.appointmentId,
    required this.title,
    required this.chatId,
    required this.isRoom,
    required this.contextName,
    required this.at,
    this.avatarUrl,
  });

  factory AppointmentReminderEvent.fromJson(
    Map<String, dynamic> json,
  ) => AppointmentReminderEvent(
    appointmentId: json['appointmentId'] as String? ?? '',
    title: json['title'] as String? ?? '',
    chatId: json['chatId'] as String? ?? '',
    isRoom: (json['isRoom'] as bool?) ?? false,
    contextName: json['contextName'] as String? ?? '',
    at: (json['at'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    avatarUrl: json['avatarUrl'] as String?,
  );
}

/// Feature 014 — Event quản lý nhóm phát trên kênh `chat:room:{id}`
/// (thêm/xoá thành viên, đổi role, đổi tên, xoá nhóm, chuyển quyền chủ nhóm).
///
/// Consumer chủ yếu invalidate provider để re-fetch dữ liệu chuẩn từ REST, nên
/// event chỉ cần giữ `type`/`roomId`/`userId` đủ để biết "về ai". Trước đây các
/// event này rơi vào nhánh mặc định `ChatMessage.fromJson` và ném `TypeError`
/// (payload không có `id`/`ts`), khiến màn hình đang mở không tự cập nhật.
class RoomManagementEvent extends ChatEvent {
  /// Một trong: room.member_added | room.member_removed |
  /// room.member_role_changed | room.updated | room.deleted |
  /// room.owner_transferred | room.user_blocked | room.user_unblocked |
  /// room.join_request.created | room.join_request.resolved (037).
  final String type;
  final String roomId;

  /// Thành viên liên quan (nếu event mang thông tin về một user cụ thể).
  final String? userId;
  final int at;

  const RoomManagementEvent({
    required this.type,
    required this.roomId,
    this.userId,
    required this.at,
  });

  bool get isDeleted => type == 'room.deleted';
  bool get isMemberRemoved =>
      type == 'room.member_removed' || type == 'room.user_blocked';
  bool get isMemberAdded => type == 'room.member_added';
  bool get isUserBlocked => type == 'room.user_blocked';
  bool get isUserUnblocked => type == 'room.user_unblocked';

  /// Feature 037 — hàng chờ duyệt thành viên vừa đổi. Chỉ ảnh hưởng danh sách
  /// chờ, không đụng thành viên hay thông tin nhóm, nên nơi nhận nên dừng sớm
  /// thay vì nạp lại mọi thứ.
  bool get isJoinRequestChange =>
      type == 'room.join_request.created' ||
      type == 'room.join_request.resolved';
}

class ChatAppointmentUpdatedEvent extends ChatEvent {
  final String appointmentId;
  final String title;
  final int appointmentTime;
  final int at;

  const ChatAppointmentUpdatedEvent({
    required this.appointmentId,
    required this.title,
    required this.appointmentTime,
    required this.at,
  });
}

class ChatAppointmentCancelledEvent extends ChatEvent {
  final String appointmentId;
  final int at;

  const ChatAppointmentCancelledEvent({
    required this.appointmentId,
    required this.at,
  });
}

/// Feature Bình chọn — kết quả poll thay đổi (vote/đóng). Mang full snapshot
/// poll để client thay thế trạng thái bubble tương ứng.
class ChatPollUpdatedEvent extends ChatEvent {
  final Poll poll;
  final int at;

  const ChatPollUpdatedEvent({required this.poll, required this.at});
}

/// Feature 027 — ghi chú của hội thoại vừa được tạo / sửa / xoá.
///
/// Payload chỉ mang id: người nhận nạp lại danh sách ghi chú thay vì vá tại
/// chỗ, vì bảng tin là màn hiếm khi mở nên một lần gọi lại rẻ hơn việc đồng bộ
/// từng trường.
/// Feature 029 — Cấu hình nhóm vừa đổi. Mang TOÀN BỘ các cờ ở giá trị mới nhất
/// chứ không phải phần thay đổi, nên mỗi sự kiện là một lần đồng bộ hoàn chỉnh:
/// lỡ một sự kiện thì sự kiện kế tiếp tự sửa xong.
class RoomSettingsUpdatedEvent extends ChatEvent {
  final String conversationId;
  final RoomSettings settings;

  const RoomSettingsUpdatedEvent({
    required this.conversationId,
    required this.settings,
  });
}

class ChatNoteEvent extends ChatEvent {
  /// "created" | "updated" | "deleted".
  final String action;
  final String noteId;
  final String conversationId;
  final int at;

  const ChatNoteEvent({
    required this.action,
    required this.noteId,
    required this.conversationId,
    required this.at,
  });
}

/// Feature 017 (call) — Lời mời cuộc gọi (đổ chuông), đến trên kênh cá nhân
/// `system:<userId>` của từng người được mời. Mọi thiết bị của user cùng nhận
/// (FR-021); overlay tự đóng sau timeout nếu không có `call.ring.stop`.
class CallInviteEvent extends ChatEvent {
  final String callId;
  final String conversationId;
  final bool isRoom;

  /// `audio` | `video`.
  final String mediaType;
  final String initiatorId;
  final String initiatorName;
  final String? initiatorAvatarUrl;

  /// Tên nhóm do server gửi kèm (chỉ có với cuộc gọi nhóm). Dùng khi client
  /// không tra được từ danh sách hội thoại — khách được mời vào cuộc gọi KHÔNG
  /// phải thành viên nhóm nên không có hội thoại đó trong danh sách.
  final String? conversationName;
  final int at;

  const CallInviteEvent({
    required this.callId,
    required this.conversationId,
    required this.isRoom,
    required this.mediaType,
    required this.initiatorId,
    required this.initiatorName,
    this.initiatorAvatarUrl,
    this.conversationName,
    required this.at,
  });

  factory CallInviteEvent.fromJson(Map<String, dynamic> json) {
    final initiator = json['initiator'] as Map<String, dynamic>? ?? const {};
    return CallInviteEvent(
      callId: json['callId'] as String,
      conversationId: json['conversationId'] as String? ?? '',
      isRoom: (json['isRoom'] as bool?) ?? false,
      mediaType: json['mediaType'] as String? ?? 'audio',
      initiatorId: initiator['id'] as String? ?? '',
      initiatorName: initiator['displayName'] as String? ?? '',
      initiatorAvatarUrl: initiator['avatarUrl'] as String?,
      conversationName: json['conversationName'] as String?,
      at:
          (json['at'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}

/// Feature 017 (call) — Dừng đổ chuông trên các thiết bị còn lại: user đã
/// nhận/từ chối ở thiết bị khác, người gọi hủy, timeout hoặc call kết thúc.
class CallRingStopEvent extends ChatEvent {
  final String callId;

  /// accepted_elsewhere | declined_elsewhere | cancelled | timeout | ended.
  final String reason;

  const CallRingStopEvent({required this.callId, required this.reason});
}

/// Feature 017 (call) — Trạng thái cuộc gọi của một hội thoại, phát trên kênh
/// `chat:room:*` / `chat:dm:*`. Nguồn cho banner "cuộc gọi đang diễn ra"
/// (FR-013) và cập nhật số người tham gia.
class CallStatusEvent extends ChatEvent {
  final String callId;

  /// ringing | active | ended.
  final String status;
  final String mediaType;
  final int participantCount;
  final List<String> participantIds;

  const CallStatusEvent({
    required this.callId,
    required this.status,
    required this.mediaType,
    required this.participantCount,
    required this.participantIds,
  });

  bool get isLive => status != 'ended';

  factory CallStatusEvent.fromJson(Map<String, dynamic> json) {
    return CallStatusEvent(
      callId: json['callId'] as String,
      status: json['status'] as String? ?? 'ended',
      mediaType: json['mediaType'] as String? ?? 'audio',
      participantCount: (json['participantCount'] as num?)?.toInt() ?? 0,
      participantIds: (json['participantIds'] as List<dynamic>? ?? const [])
          .cast<String>(),
    );
  }
}

/// Feature 022 — Sự kiện bình chọn trong cuộc gọi, đến trên kênh cá nhân
/// `system:{userId}` của từng participant (envelope versioned, reliable). Dùng
/// chung cho `opened` / `results` / `closed`; `subtype` phân nhánh xử lý ở
/// controller. Client khử trùng theo `poll.id` (Outbox at-least-once).
class CallPollEvent extends ChatEvent {
  /// opened | results | closed.
  final String subtype;
  final String callId;

  /// Snapshot poll trong payload. Với `results`/`closed`, payload chỉ có
  /// `id`/`closed`/`options` nên `question`/`type`/`myVote` sẽ rỗng — controller
  /// gộp vào poll đang có thay vì thay mới (xem [PollView.applyResults]).
  final PollView poll;

  const CallPollEvent({
    required this.subtype,
    required this.callId,
    required this.poll,
  });

  bool get isOpened => subtype == 'opened';
}

/// Feature 022 — Sự kiện Hỏi–Đáp. `created` mang câu hỏi đầy đủ; `updated` chỉ
/// mang thay đổi (answered / upvoteCount) để controller gộp vào câu hỏi đang có.
class CallQaEvent extends ChatEvent {
  /// created | updated.
  final String subtype;
  final String callId;
  final String questionId;

  /// Chỉ có với `created` — câu hỏi mới đầy đủ.
  final QuestionView? created;

  /// Chỉ có với `updated`.
  final bool? answered;
  final int? upvoteCount;

  const CallQaEvent({
    required this.subtype,
    required this.callId,
    required this.questionId,
    this.created,
    this.answered,
    this.upvoteCount,
  });

  bool get isCreated => subtype == 'created';
}

/// Đóng gói kết nối Centrifugo: lấy JWT từ backend, connect, subscribe kênh DM.
///
/// Mọi sự kiện kết nối / lỗi đều được log qua `dart:developer` và phát ra
/// `stateStream` để UI có thể hiển thị banner trạng thái.
/// Tạo client Centrifugo từ URL + cấu hình — tách ra để test thay bằng client giả.
typedef CentrifugoClientFactory =
    cent.Client Function(String url, cent.ClientConfig config);

class CentrifugoService {
  static const _logName = 'centrifugo';

  /// Nghỉ giữa hai lần thử kết nối khi một listener đang chờ client đầu tiên.
  static const _connectRetryDelay = Duration(seconds: 5);

  final CentrifugoRepository _centrifugoRepo;
  final CentrifugoClientFactory _createClient;
  cent.Client? _client;
  final Map<String, cent.Subscription> _subs = {};
  final Map<String, int> _refCounts = {};

  /// Kênh mà listener cuối cùng vừa rời và đang được huỷ ở phía client.
  ///
  /// Trong lúc huỷ, client vẫn còn giữ subscription cũ: listener mới tới đúng
  /// lúc đó mà dùng lại nó thì sẽ nghe trên một subscription sắp bị đóng và
  /// không bao giờ nhận tin. Listener mới phải chờ việc huỷ xong rồi tạo lại.
  final Map<String, Future<void>> _pendingRemovals = {};
  final StreamController<CentrifugoState> _stateCtrl =
      StreamController<CentrifugoState>.broadcast();
  final List<StreamSubscription<dynamic>> _clientListeners = [];
  CentrifugoState _currentState = CentrifugoState.disconnected;
  Future<void>? _connectFuture;
  String? _lastWsUrl;
  bool _disposed = false;

  CentrifugoService(
    this._centrifugoRepo, {
    CentrifugoClientFactory createClient = cent.createClient,
  }) : _createClient = createClient;

  Stream<CentrifugoState> get stateStream => _stateCtrl.stream;

  /// State hiện tại — dùng cho subscriber mới khởi tạo banner đúng ngay frame
  /// đầu, vì `stateStream` (broadcast) không replay event cũ. Nếu kết nối đã
  /// `connected` từ trước khi listen, không có cách nào khác để biết.
  CentrifugoState get currentState => _currentState;

  void _setState(CentrifugoState s) {
    _currentState = s;
    if (!_stateCtrl.isClosed) {
      _stateCtrl.add(s);
    }
  }

  Future<void> connect() async {
    if (_client != null) {
      if (_currentState == CentrifugoState.connected ||
          _currentState == CentrifugoState.connecting) {
        return;
      }
    }
    if (_connectFuture != null) {
      return _connectFuture;
    }

    final completer = Completer<void>();
    _connectFuture = completer.future;
    // Bỏ qua lỗi uncaught của completer.future để tránh crash Unhandled Exception
    // khi không có listeners nào khác lắng nghe connectFuture
    completer.future.ignore();

    try {
      _setState(CentrifugoState.connecting);

      final Map<String, dynamic> tokenInfo;
      tokenInfo = await _centrifugoRepo.connectToken();
      final wsUrl = resolveCentrifugoWsUrl(
        configuredWsUrl: Env.centrifugoWsUrl,
        serverWsUrl: tokenInfo['wsUrl'] as String,
        isAndroid: !kIsWeb && Platform.isAndroid,
        isDebugBuild: kDebugMode,
      );
      final token = tokenInfo['token'] as String;

      if (_client != null && _lastWsUrl != wsUrl) {
        developer.log(
          'wsUrl changed from $_lastWsUrl to $wsUrl, recreating client',
          name: _logName,
        );
        try {
          await _client!.disconnect();
        } catch (_) {}
        _client = null;
      }

      _lastWsUrl = wsUrl;

      if (_client == null) {
        final client = _createClient(
          wsUrl,
          cent.ClientConfig(
            token: token,
            getToken: (event) async {
              try {
                final tokenInfo = await _centrifugoRepo.connectToken();
                return tokenInfo['token'] as String;
              } catch (e) {
                developer.log(
                  'Lấy Centrifugo token trong getToken callback thất bại',
                  name: _logName,
                  error: e,
                );
                rethrow;
              }
            },
          ),
        );
        _client = client;
        _wireClientListeners(client);
      }

      await _client!.connect();
      completer.complete();
    } catch (e, st) {
      developer.log(
        'Lấy Centrifugo token hoặc connect thất bại',
        name: _logName,
        error: e,
        stackTrace: st,
      );
      _setState(CentrifugoState.failed);
      completer.completeError(e, st);
      rethrow;
    } finally {
      _connectFuture = null;
    }
  }

  Future<void> disconnect() async {
    final client = _client;
    if (client != null) {
      developer.log('Disconnecting Centrifugo client...', name: _logName);
      try {
        await client.disconnect();
      } catch (e, st) {
        developer.log(
          'Disconnecting client failed',
          name: _logName,
          error: e,
          stackTrace: st,
        );
      }
    }
  }

  Future<void> forceReconnect({bool force = false}) async {
    try {
      final client = _client;
      if (client == null) {
        developer.log(
          'Client is null during forceReconnect, connecting from scratch...',
          name: _logName,
        );
        await connect();
        return;
      }
      if (force) {
        developer.log(
          'Forced Centrifugo reconnect requested, disconnecting first...',
          name: _logName,
        );
        try {
          await client.disconnect();
        } catch (_) {}
      }
      if (force ||
          _currentState == CentrifugoState.disconnected ||
          _currentState == CentrifugoState.failed) {
        developer.log('Forcing Centrifugo reconnect...', name: _logName);
        await client.connect();
      }
    } catch (e, st) {
      developer.log(
        'Forcing reconnect failed internally',
        name: _logName,
        error: e,
        stackTrace: st,
      );
      _setState(CentrifugoState.failed);
    }
  }

  void _wireClientListeners(cent.Client client) {
    _clientListeners.add(
      client.connecting.listen((e) {
        developer.log(
          'connecting: code=${e.code} reason=${e.reason}',
          name: _logName,
        );
        _setState(CentrifugoState.connecting);
      }),
    );
    _clientListeners.add(
      client.connected.listen((e) {
        developer.log(
          'connected client=${e.client} version=${e.version}',
          name: _logName,
        );
        _setState(CentrifugoState.connected);
      }),
    );
    _clientListeners.add(
      client.disconnected.listen((e) {
        developer.log(
          'disconnected: code=${e.code} reason=${e.reason}',
          name: _logName,
        );
        _setState(CentrifugoState.disconnected);
      }),
    );
    _clientListeners.add(
      client.error.listen((e) {
        developer.log('client error: ${e.error}', name: _logName);
        _setState(CentrifugoState.failed);
      }),
    );
  }

  /// Subscribe kênh chat hoặc typing, trả về stream sự kiện đã phân loại
  /// (message / reaction / recall / pin / typing). Backend đặt field `type`
  /// trong payload nên client có thể fan-out đơn giản theo channel bất kỳ.
  ///
  /// Alias `subscribeChannel` thân thiện hơn khi subscribe kênh typing.
  Stream<ChatEvent> subscribeChannel(String channel) => subscribeDm(channel);

  /// Mỗi listener là một "người thuê" của subscription dùng chung theo kênh:
  /// subscription chỉ bị huỷ khi người thuê cuối cùng rời đi.
  ///
  /// Không viết bằng `async*`: generator không biết mình đã bị huỷ khi đang
  /// `await` (chỉ biết ở lần `yield` kế tiếp), nên màn đã đóng trong lúc chờ kết
  /// nối vẫn thử kết nối lại mãi và giữ chỗ thuê không bao giờ trả.
  Stream<ChatEvent> subscribeDm(String channel) {
    var cancelled = false;
    Future<void> Function()? release;
    late final StreamController<ChatEvent> controller;
    controller = StreamController<ChatEvent>(
      onListen: () {
        unawaited(() async {
          final detach = await _attachListener(
            channel,
            controller,
            isCancelled: () => cancelled,
          );
          if (detach == null) return;
          if (cancelled) {
            await detach();
            return;
          }
          release = detach;
        }());
      },
      onCancel: () async {
        cancelled = true;
        final detach = release;
        release = null;
        await detach?.call();
      },
    );
    return controller.stream;
  }

  /// Gắn [controller] vào subscription của [channel], tạo và subscribe khi cần.
  /// Trả về hàm trả chỗ thuê, hoặc null khi listener đã huỷ trước khi gắn được.
  Future<Future<void> Function()?> _attachListener(
    String channel,
    StreamController<ChatEvent> controller, {
    required bool Function() isCancelled,
  }) async {
    final client = await _awaitClientFor(channel, isCancelled);
    if (client == null) return null;

    // Từ đây tới hết hàm không có `await`: tra cứu, tăng số người thuê và nối
    // listener diễn ra liền một mạch, không listener nào khác chen vào giữa.
    final sub =
        _subs[channel] ??
        client.getSubscription(channel) ??
        client.newSubscription(channel, _subscriptionConfig(channel));
    _subs[channel] = sub;
    _refCounts[channel] = (_refCounts[channel] ?? 0) + 1;
    final listeners = _forwardSubscriptionEvents(channel, sub, controller);

    // Theo trạng thái thật chứ không theo "kênh mới hay cũ": subscription từng
    // bị server từ chối vĩnh viễn nằm lại ở `unsubscribed`, người thuê sau phải
    // subscribe lại được thay vì nghe mãi trên một subscription chết.
    if (sub.state == cent.SubscriptionState.unsubscribed) {
      unawaited(_subscribe(channel, sub, controller));
    }
    return () => _detachListener(client, channel, sub, listeners);
  }

  /// Chờ tới khi có client để subscribe [channel]: đợi lượt huỷ kênh đang dở
  /// (xem [_pendingRemovals]) và thử kết nối nếu chưa có client.
  Future<cent.Client?> _awaitClientFor(
    String channel,
    bool Function() isCancelled,
  ) async {
    while (!isCancelled() && !_disposed) {
      final pendingRemoval = _pendingRemovals[channel];
      if (pendingRemoval != null) {
        await pendingRemoval;
        continue;
      }
      final client = _client;
      if (client != null) return client;
      try {
        await connect();
      } catch (e) {
        developer.log(
          'Centrifugo client not initialized, connect failed for $channel. '
          'Retrying in ${_connectRetryDelay.inSeconds} seconds...',
          name: _logName,
          error: e,
        );
        await Future<void>.delayed(_connectRetryDelay);
      }
    }
    return null;
  }

  cent.SubscriptionConfig _subscriptionConfig(String channel) {
    return cent.SubscriptionConfig(
      joinLeave: channel.startsWith('chat:'),
      getToken: (event) async {
        try {
          final tokenInfo = await _centrifugoRepo.subscribeToken(channel);
          return tokenInfo['token'] as String;
        } catch (e) {
          developer.log(
            'Lấy Centrifugo subscribe token cho $channel thất bại',
            name: _logName,
            error: e,
          );
          rethrow;
        }
      },
    );
  }

  List<StreamSubscription<dynamic>> _forwardSubscriptionEvents(
    String channel,
    cent.Subscription sub,
    StreamController<ChatEvent> controller,
  ) {
    return [
      sub.publication.listen(
        (event) => _forwardPublication(channel, event, controller),
      ),
      sub.join.listen((event) => controller.add(ChatJoinEvent(event.user))),
      sub.leave.listen((event) => controller.add(ChatLeaveEvent(event.user))),
      sub.error.listen((e) {
        developer.log(
          'subscription error channel=$channel: ${e.error}',
          name: _logName,
        );
        if (!_isTransientSubscriptionError(e.error)) {
          controller.addError(e.error);
        }
      }),
      sub.subscribed.listen((event) {
        developer.log(
          'Subscription success channel=$channel recovered=${event.recovered}',
          name: _logName,
        );
        controller.add(
          ChatSubscriptionRecoveredEvent(
            channel: channel,
            recovered: event.recovered,
          ),
        );
      }),
    ];
  }

  void _forwardPublication(
    String channel,
    cent.PublicationEvent event,
    StreamController<ChatEvent> controller,
  ) {
    try {
      final dynamic data = event.data;
      final dynamic decodedJson;
      if (data is String) {
        decodedJson = jsonDecode(data);
      } else if (data is List<int>) {
        decodedJson = jsonDecode(utf8.decode(data));
      } else {
        decodedJson = data;
      }
      final parsed = _parseEvent(_toDartMap(decodedJson));
      if (parsed != null) controller.add(parsed);
    } catch (e, st) {
      developer.log(
        'Parse publication thất bại channel=$channel',
        name: _logName,
        error: e,
        stackTrace: st,
      );
      controller.addError(e, st);
    }
  }

  Future<void> _subscribe(
    String channel,
    cent.Subscription sub,
    StreamController<ChatEvent> controller,
  ) async {
    try {
      await sub.subscribe();
    } catch (e, st) {
      developer.log(
        'subscribe($channel) ném exception',
        name: _logName,
        error: e,
        stackTrace: st,
      );
      if (!_isTransientSubscriptionError(e)) {
        controller.addError(e, st);
      }
    }
  }

  /// Mã lỗi Centrifugo: token (kết nối hoặc kênh) đã hết hạn.
  static const _tokenExpiredErrorCode = 109;

  /// Lỗi mà thư viện tự khắc phục nên không đáng báo cho UI: client đang mất
  /// kết nối, subscription vừa bị huỷ, hoặc lần subscribe / làm mới token hỏng
  /// theo kiểu thư viện tự thử lại (xem `_resubscribe` / `_refreshToken` của gói
  /// centrifuge). Chỉ khi server từ chối hẳn (vd 103 — không có quyền) thì
  /// subscription mới chết và người dùng mới cần biết.
  ///
  /// Ca hay gặp nhất: tắt màn hình lâu hơn hạn token kênh (15 phút, SEC-10) rồi
  /// mở lại — lần subscribe lại dùng token cũ nên bị trả 109, ngay sau đó thư
  /// viện tự lấy token mới và subscribe lại thành công.
  static bool _isTransientSubscriptionError(Object error) {
    final errStr = error.toString();
    if (error is cent.ClientDisconnectedError ||
        errStr.contains('ClientDisconnectedError') ||
        errStr.contains('Client disconnected') ||
        errStr.contains('SubscriptionUnsubscribedError') ||
        errStr.contains('Subscription unsubscribed')) {
      return true;
    }
    final Object? cause = switch (error) {
      cent.SubscriptionSubscribeError(error: final Object? inner) => inner,
      cent.SubscriptionRefreshError(error: final Object? inner) => inner,
      _ => null,
    };
    if (cause == null) return false;
    if (cause is cent.Error) {
      return cause.temporary || cause.code == _tokenExpiredErrorCode;
    }
    // Không phải server từ chối mà là `getToken` của chính app hỏng (mạng chưa
    // kịp thông sau khi bật màn hình, HTTP lỗi) — thư viện tự thử lại.
    return true;
  }

  Future<void> _detachListener(
    cent.Client client,
    String channel,
    cent.Subscription sub,
    List<StreamSubscription<dynamic>> listeners,
  ) async {
    // Cập nhật sổ sách TRƯỚC mọi `await` để listener tới sau thấy ngay kênh
    // đang bị huỷ (qua _pendingRemovals) thay vì dùng lại subscription cũ.
    final remaining = (_refCounts[channel] ?? 1) - 1;
    final isLastListener = remaining <= 0 && identical(_subs[channel], sub);
    if (remaining > 0) {
      _refCounts[channel] = remaining;
    } else {
      _refCounts.remove(channel);
    }
    Future<void>? removal;
    if (isLastListener) {
      _subs.remove(channel);
      removal = _removeSubscription(client, channel, sub);
      _pendingRemovals[channel] = removal;
      unawaited(
        removal.whenComplete(() {
          if (identical(_pendingRemovals[channel], removal)) {
            _pendingRemovals.remove(channel);
          }
        }),
      );
    }
    for (final listener in listeners) {
      await listener.cancel();
    }
    await removal;
  }

  /// Không bao giờ ném: listener khác đang `await` future này để tạo lại kênh.
  Future<void> _removeSubscription(
    cent.Client client,
    String channel,
    cent.Subscription sub,
  ) async {
    try {
      await client.removeSubscription(sub);
    } catch (e) {
      developer.log(
        'unsubscribe($channel) or removeSubscription failed on cancel',
        name: _logName,
        error: e,
      );
    }
  }

  ChatEvent? _parseEvent(Map<String, dynamic> json) {
    // Tương thích ngược: payload không có "type" → coi như message thường.
    final type = json['type'] as String? ?? 'message';
    if (type == 'typing') {
      final dmKey = json['dmKey'] as String?;
      final conversationId = json['conversationId'] as String?;
      final ts =
          (json['ts'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch;
      // Phân biệt 3 dạng để consumer fan-out đúng:
      // - `dmKey` (kênh system:<myId>, DM) → conversations list.
      // - `conversationId` (kênh system:<myId>, ROOM) → conversations list.
      // - không cả hai (kênh typing:dm|room:*) → chat screen đang mở.
      if (dmKey != null) {
        return SystemTypingEvent(
          userId: json['userId'] as String,
          dmKey: dmKey,
          ts: ts,
        );
      }
      if (conversationId != null) {
        return SystemRoomTypingEvent(
          userId: json['userId'] as String,
          conversationId: conversationId,
          ts: ts,
        );
      }
      return ChatTypingEvent(userId: json['userId'] as String, ts: ts);
    }
    if (type == 'reaction') {
      return ChatReactionEvent(
        messageId: json['messageId'] as String,
        userId: json['userId'] as String,
        emoji: json['emoji'] as String?,
        ts:
            (json['ts'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'message.recalled') {
      return ChatRecalledEvent(
        messageId: json['messageId'] as String,
        recalledAt:
            (json['recalledAt'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'message.link_preview.updated') {
      // Feature 017 — Backend fetch OG metadata async hoàn tất.
      final raw = json['preview'] as Map<String, dynamic>?;
      if (raw == null) return null;
      return ChatLinkPreviewUpdatedEvent(
        messageId: json['messageId'] as String,
        preview: LinkPreview.fromJson(raw),
      );
    }
    if (type == 'avatar.updated') {
      return AvatarUpdatedEvent(
        subject: json['subject'] as String? ?? 'user',
        id: json['id'] as String,
        avatar: Avatar.fromJsonOrNull(json['avatar']),
        ts:
            (json['at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'profile.updated') {
      return ProfileUpdatedEvent.fromJson(json);
    }
    if (type == 'user.account_status') {
      return AccountStatusChangedEvent.fromJson(json);
    }
    if (type == 'appointment.updated') {
      return ChatAppointmentUpdatedEvent(
        appointmentId: json['appointmentId'] as String,
        title: json['title'] as String,
        appointmentTime: (json['appointmentTime'] as num).toInt(),
        at: (json['at'] as num).toInt(),
      );
    }
    if (type == 'appointment.cancelled') {
      return ChatAppointmentCancelledEvent(
        appointmentId: json['appointmentId'] as String,
        at: (json['at'] as num).toInt(),
      );
    }
    if (type == 'poll.updated') {
      return ChatPollUpdatedEvent(
        poll: Poll.fromJson(json['poll'] as Map<String, dynamic>),
        at: (json['at'] as num?)?.toInt() ?? 0,
      );
    }
    if (type == 'note.created' ||
        type == 'note.updated' ||
        type == 'note.deleted') {
      return ChatNoteEvent(
        action: type.substring('note.'.length),
        noteId: json['noteId'] as String,
        conversationId: (json['conversationId'] as String?) ?? '',
        at: (json['at'] as num?)?.toInt() ?? 0,
      );
    }
    if (type == 'room.settings.updated') {
      return RoomSettingsUpdatedEvent(
        conversationId: (json['conversationId'] as String?) ?? '',
        settings: RoomSettings.fromJson(
          (json['settings'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
      );
    }
    if (type == 'message.notify') {
      return SystemMessageNotifyEvent.fromJson(json);
    }
    if (type == 'appointment.reminder') {
      return AppointmentReminderEvent.fromJson(json);
    }
    // Feature 017 (call) — contract: specs/017-livekit-call/contracts/realtime-events.md
    if (type == 'call.invite') {
      return CallInviteEvent.fromJson(json);
    }
    if (type == 'call.ring.stop') {
      return CallRingStopEvent(
        callId: json['callId'] as String,
        reason: json['reason'] as String? ?? 'ended',
      );
    }
    if (type == 'call.status') {
      return CallStatusEvent.fromJson(json);
    }
    // Feature 022 — poll/Q&A đi qua envelope versioned: {v,type,callId,ts,payload}.
    // Contract: specs/022-call-polls-qa/contracts/realtime-events.md.
    if (type == kEventPollOpened ||
        type == kEventPollResults ||
        type == kEventPollClosed) {
      final payload = json['payload'] as Map<String, dynamic>? ?? const {};
      return CallPollEvent(
        subtype: type.substring('call.poll.'.length),
        callId: json['callId'] as String? ?? '',
        poll: PollView.fromJson(payload),
      );
    }
    if (type == kEventQaCreated) {
      final payload = json['payload'] as Map<String, dynamic>? ?? const {};
      return CallQaEvent(
        subtype: 'created',
        callId: json['callId'] as String? ?? '',
        questionId: payload['id'] as String? ?? '',
        created: QuestionView.fromJson(payload),
      );
    }
    if (type == kEventQaUpdated) {
      final payload = json['payload'] as Map<String, dynamic>? ?? const {};
      return CallQaEvent(
        subtype: 'updated',
        callId: json['callId'] as String? ?? '',
        questionId: payload['id'] as String? ?? '',
        answered: payload['answered'] as bool?,
        upvoteCount: (payload['upvoteCount'] as num?)?.toInt(),
      );
    }
    if (type == 'room.joined' ||
        type == 'room.kicked' ||
        type == 'room.left' ||
        type == 'conversation.joined') {
      return SystemConversationEvent(
        type: type,
        conversationId:
            json['roomId'] as String? ??
            json['conversationId'] as String? ??
            '',
        at:
            (json['at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'pin') {
      // Pin event hỗ trợ 2 shape:
      // (a) Pin/unpin chủ động: có đủ eventId/action/actorId/pinned/pinnedAt
      // (b) Auto-unpin do recall: chỉ có action='unpinned' + reason='recall'
      //     → coi như pinned=false; eventId/actorId synth client-side.
      final action = json['action'] as String? ?? 'pin';
      final reason = json['reason'] as String?;
      final isAutoUnpin = reason == 'recall' || action == 'unpinned';
      return ChatPinEvent(
        messageId: json['messageId'] as String,
        pinned: (json['pinned'] as bool?) ?? !isAutoUnpin,
        pinnedBy: json['pinnedBy'] as String?,
        pinnedAt: (json['pinnedAt'] as num?)?.toInt(),
        eventId:
            json['eventId'] as String? ??
            'auto-${json['messageId']}-${DateTime.now().microsecondsSinceEpoch}',
        action: isAutoUnpin ? 'unpin' : action,
        actorId: json['actorId'] as String? ?? '',
        messagePreview: json['messagePreview'] as String? ?? '',
        ts:
            (json['ts'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'message.read') {
      return ChatReadEvent(
        conversationId: json['conversationId'] as String? ?? '',
        userId: json['userId'] as String? ?? '',
        lastReadMessageId: json['lastReadMessageId'] as String? ?? '',
        lastReadMessageTs: (json['lastReadMessageTs'] as num?)?.toInt() ?? 0,
      );
    }
    if (type == 'read_all_sync') {
      return ChatReadAllSyncEvent(
        userId: json['userId'] as String? ?? '',
        ts:
            (json['at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'conversation.history_cleared') {
      return ChatHistoryClearedEvent(
        conversationId: json['conversationId'] as String? ?? '',
        at:
            (json['at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'conversation.deleted') {
      return ChatConversationDeletedEvent(
        conversationId: json['conversationId'] as String? ?? '',
        at:
            (json['at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'message.hidden' || type == 'message.unhidden') {
      return ChatMessagesHiddenEvent(
        conversationId: json['conversationId'] as String? ?? '',
        messageIds:
            (json['messageIds'] as List?)?.map((e) => e as String).toList() ??
            const [],
        hidden: type == 'message.hidden',
        at:
            (json['at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'documents.items_removed') {
      return MyDocumentsItemsRemovedEvent(
        messageIds:
            (json['messageIds'] as List?)?.map((e) => e as String).toList() ??
            const [],
        reason: json['reason'] as String? ?? 'manual',
        usedBytes: (json['usedBytes'] as num?)?.toInt() ?? 0,
        at:
            (json['at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'documents.item_kept') {
      return MyDocumentsItemKeptEvent(
        messageId: json['messageId'] as String? ?? '',
        usedBytes: (json['usedBytes'] as num?)?.toInt() ?? 0,
        at:
            (json['at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (type == 'room.member_added' ||
        type == 'room.member_removed' ||
        type == 'room.member_role_changed' ||
        type == 'room.updated' ||
        type == 'room.deleted' ||
        type == 'room.owner_transferred' ||
        type == 'room.user_blocked' ||
        type == 'room.user_unblocked' ||
        type == 'room.join_request.created' ||
        type == 'room.join_request.resolved') {
      // Parse khoan dung: consumer re-fetch qua REST nên chỉ type/roomId là bắt
      // buộc; không ép kiểu cứng để không bao giờ ném cho payload thiếu field.
      return RoomManagementEvent(
        type: type,
        roomId: json['roomId'] as String? ?? '',
        userId: json['userId'] as String?,
        at:
            (json['at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    }
    if (json['id'] != null) {
      return ChatMessageEvent(ChatMessage.fromJson(json));
    }
    return null;
  }

  Map<String, dynamic> _toDartMap(dynamic obj) {
    if (obj is Map) {
      return obj.map((k, v) => MapEntry(k.toString(), _toDartValue(v)));
    }
    // Hỗ trợ trường hợp obj là JS Object thô (không kế thừa Map của Dart ở Web)
    try {
      final map = obj as Map;
      return map.map((k, v) => MapEntry(k.toString(), _toDartValue(v)));
    } catch (_) {
      throw ArgumentError(
        'Object is not a Map: $obj (type: ${obj.runtimeType})',
      );
    }
  }

  dynamic _toDartValue(dynamic v) {
    if (v is Map) {
      return _toDartMap(v);
    } else if (v is List) {
      return v.map(_toDartValue).toList();
    }
    return v;
  }

  Future<void> dispose() async {
    _disposed = true;
    for (final l in _clientListeners) {
      await l.cancel();
    }
    _clientListeners.clear();
    final subsList = List<cent.Subscription>.from(_subs.values);
    for (final s in subsList) {
      try {
        await s.unsubscribe();
      } catch (e) {
        developer.log('Error unsubscribing', name: _logName, error: e);
      }
      try {
        _client?.removeSubscription(s);
      } catch (_) {}
    }
    _subs.clear();
    _refCounts.clear();
    _pendingRemovals.clear();
    try {
      await _client?.disconnect();
    } catch (e) {
      developer.log('Error disconnecting', name: _logName, error: e);
    }
    _client = null;
    await _stateCtrl.close();
  }
}
