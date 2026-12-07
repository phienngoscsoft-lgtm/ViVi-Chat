import 'avatar.dart';
import 'message.dart';
import 'user_summary.dart';
import '../../core/l10n/current_l10n.dart';

class ConversationSummary {
  final String conversationId;

  /// Feature 014 — "dm" | "room". Default "dm" để backward-compat với fromJson cũ.
  final String type;

  /// Cho DM. Null khi `type == "room"`.
  final UserSummary? peer;

  /// Feature 014 — Tên nhóm; null cho DM.
  final String? name;

  /// Feature 015 — Avatar đa-size: DM lấy của peer, room lấy của nhóm; null nếu chưa có.
  final Avatar? avatar;

  /// Feature 014 — Số thành viên nhóm; null cho DM.
  final int? memberCount;

  /// Feature 014 — Tên người gửi tin cuối trong nhóm (null khi DM hoặc viewer
  /// là sender — UI tự render "Bạn: ...").
  final String? lastMessageSenderDisplayName;
  final LastMessagePreview lastMessage;

  // Các field dưới là mock UI cho giai đoạn 002-dm-conversations-ux:
  // backend chưa trả nên `fromJson` luôn default an toàn. Khi backend
  // thêm cột chỉ cần map thêm — UI không phải đổi.
  final int unreadCount;
  final bool isVerified;

  // Feature 013 — Pin/Mute per-user. Backend trả từ V14 trở đi.
  final bool isPinned;
  final DateTime? mutedUntil;

  /// Feature 028 — id thẻ phân loại viewer đã gán; null nếu chưa phân loại.
  /// Tên và màu tra từ `tagsByIdProvider` chứ không suy ra từ id.
  final String? assignedTagId;

  /// Trạng thái cuộc hội thoại đã được chuyển sang mục "Khác".
  final bool isMovedToKhac;

  const ConversationSummary({
    required this.conversationId,
    this.type = 'dm',
    this.peer,
    this.name,
    this.avatar,
    this.memberCount,
    this.lastMessageSenderDisplayName,
    required this.lastMessage,
    this.unreadCount = 0,
    this.isVerified = false,
    this.isPinned = false,
    this.mutedUntil,
    this.assignedTagId,
    this.isMovedToKhac = false,
  });

  bool get isRoom => type == 'room';

  /// Feature 030 — Kho cá nhân "My Documents": hội thoại chỉ có mình người
  /// dùng. Không có `peer` nên [chatKey] tự trả về `conversationId`, và mọi
  /// nhánh giả định "có đối phương" phải bỏ qua nó.
  bool get isSelf => type == 'self';

  /// Khoá dùng cho điều hướng (`/chat/:peerId`), cache tin nhắn và id local
  /// notification: DM lấy id đối phương, nhóm lấy chính conversationId.
  ///
  /// Backend gửi cùng khoá này trong `data.chatId` của push (xem
  /// `MessagePushHandler` / `ReadSyncPushHandler`) — thông báo được vẽ theo nó và
  /// cũng được gỡ theo nó, nên hai phía lệch nhau là thông báo không bao giờ
  /// được dọn. Mọi nơi cần khoá này phải dùng getter thay vì tự ghép lại.
  String get chatKey => peer?.id ?? conversationId;

  /// Đối phương của một DM, đảm bảo có ảnh đại diện.
  ///
  /// Với DM, avatar của peer xuất hiện ở cả `peer.avatar` lẫn [avatar] cấp hội
  /// thoại; cache cục bộ ghi từ bản cũ chỉ có cái sau. Mọi màn chọn người từ
  /// danh sách hội thoại (thêm thành viên, tạo nhóm, chuyển tiếp, lọc người
  /// gửi) dùng getter này để không nơi nào tự vá fallback theo kiểu riêng.
  UserSummary? get peerWithAvatar {
    final p = peer;
    if (p == null || p.avatar != null || avatar == null) return p;
    return UserSummary(
      id: p.id,
      username: p.username,
      displayName: p.displayName,
      avatar: avatar,
    );
  }

  /// True khi mute đang hiệu lực ở thời điểm hiện tại (FR-013).
  bool isMutedNow() =>
      mutedUntil != null && mutedUntil!.isAfter(DateTime.now());

  factory ConversationSummary.fromJson(Map<String, dynamic> json) =>
      ConversationSummary(
        conversationId: json['conversationId'] as String,
        type: (json['type'] as String?) ?? 'dm',
        peer: json['peer'] == null
            ? null
            : UserSummary.fromJson(json['peer'] as Map<String, dynamic>),
        name: json['name'] as String?,
        avatar: Avatar.fromJsonOrNull(json['avatar']),
        memberCount: (json['memberCount'] as num?)?.toInt(),
        lastMessageSenderDisplayName:
            json['lastMessageSenderDisplayName'] as String?,
        lastMessage: json['lastMessage'] == null
            ? const LastMessagePreview(
                id: '',
                text: '',
                ts: 0,
                senderIsMe: false,
              )
            : LastMessagePreview.fromJson(
                json['lastMessage'] as Map<String, dynamic>,
              ),
        unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
        isVerified: json['isVerified'] as bool? ?? false,
        isPinned: json['isPinned'] as bool? ?? false,
        mutedUntil: _parseTs(json['mutedUntil']),
        assignedTagId: json['assignedTagId'] as String?,
        isMovedToKhac: json['isMovedToKhac'] as bool? ?? false,
      );

  static DateTime? _parseTs(dynamic v) {
    if (v == null) return null;
    if (v is String) return DateTime.tryParse(v);
    if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
    return null;
  }

  ConversationSummary copyWith({
    String? type,
    UserSummary? peer,
    String? name,
    Avatar? avatar,
    bool clearAvatar = false,
    int? memberCount,
    String? lastMessageSenderDisplayName,
    LastMessagePreview? lastMessage,
    int? unreadCount,
    bool? isVerified,
    bool? isPinned,
    DateTime? mutedUntil,
    bool clearMutedUntil = false,
    String? assignedTagId,
    bool clearAssignedTag = false,
    bool? isMovedToKhac,
  }) => ConversationSummary(
    conversationId: conversationId,
    type: type ?? this.type,
    peer: peer ?? this.peer,
    name: name ?? this.name,
    avatar: clearAvatar ? null : (avatar ?? this.avatar),
    memberCount: memberCount ?? this.memberCount,
    lastMessageSenderDisplayName:
        lastMessageSenderDisplayName ?? this.lastMessageSenderDisplayName,
    lastMessage: lastMessage ?? this.lastMessage,
    unreadCount: unreadCount ?? this.unreadCount,
    isVerified: isVerified ?? this.isVerified,
    isPinned: isPinned ?? this.isPinned,
    mutedUntil: clearMutedUntil ? null : (mutedUntil ?? this.mutedUntil),
    assignedTagId: clearAssignedTag
        ? null
        : (assignedTagId ?? this.assignedTagId),
    isMovedToKhac: isMovedToKhac ?? this.isMovedToKhac,
  );

  Map<String, dynamic> toJson() => {
    'conversationId': conversationId,
    'type': type,
    if (peer != null) 'peer': peer!.toJson(),
    if (name != null) 'name': name,
    if (avatar != null) 'avatar': avatar!.toJson(),
    if (memberCount != null) 'memberCount': memberCount,
    if (lastMessageSenderDisplayName != null)
      'lastMessageSenderDisplayName': lastMessageSenderDisplayName,
    'lastMessage': lastMessage.toJson(),
    'unreadCount': unreadCount,
    'isVerified': isVerified,
    'isPinned': isPinned,
    if (mutedUntil != null) 'mutedUntil': mutedUntil!.toIso8601String(),
    if (assignedTagId != null) 'assignedTagId': assignedTagId,
    'isMovedToKhac': isMovedToKhac,
  };
}

class LastMessagePreview {
  final String id;
  final String text;

  /// Loại nội dung tin cuối ("text", "image", "sticker", "contact", "poll"…).
  /// Cho phép dựng nhãn preview ("[Sticker]", "[Danh thiếp]"…) khi [text] rỗng
  /// — trường hợp tải danh sách từ server, tin media không kèm text. Default
  /// "text" để backward-compat với dữ liệu cache cũ chưa có field này.
  final String contentType;
  final int ts;
  final bool senderIsMe;

  /// Tin cuối đã bị thu hồi. Cần cờ riêng vì tin thu hồi có [text] rỗng nhưng
  /// [contentType] vẫn là loại gốc — thiếu nó thì preview hiện "[Hình ảnh]"
  /// cho một tin không còn nội dung.
  final bool recalled;

  const LastMessagePreview({
    required this.id,
    required this.text,
    this.contentType = 'text',
    required this.ts,
    required this.senderIsMe,
    this.recalled = false,
  });

  factory LastMessagePreview.fromJson(Map<String, dynamic> json) =>
      LastMessagePreview(
        id: json['id'] as String,
        text: json['text'] as String? ?? '',
        contentType: json['contentType'] as String? ?? 'text',
        ts: (json['ts'] as num).toInt(),
        senderIsMe: json['senderIsMe'] as bool,
        recalled: json['recalled'] as bool? ?? false,
      );

  LastMessagePreview copyWith({String? text, bool? recalled}) =>
      LastMessagePreview(
        id: id,
        text: text ?? this.text,
        contentType: contentType,
        ts: ts,
        senderIsMe: senderIsMe,
        recalled: recalled ?? this.recalled,
      );

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(ts);

  /// Chuỗi để hiển thị trong danh sách hội thoại: [text] nếu có, ngược lại nhãn
  /// theo [contentType] (vd "[Sticker]"). Dùng chung [contentTypeSnippet] với
  /// tin realtime nên preview không lệch giữa "tải lần đầu" và "tin đến mới".
  ///
  /// Hội thoại chưa có tin nào (contentType mặc định "text" + text rỗng) → trả
  /// chuỗi rỗng thay vì "[Phương tiện]".
  String get displayText {
    if (recalled) return currentL10n().recalledMessage;
    if (text.isNotEmpty) return text;
    if (contentType == 'text') return '';
    return contentTypeSnippet(contentType);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'contentType': contentType,
    'ts': ts,
    'senderIsMe': senderIsMe,
    'recalled': recalled,
  };
}
