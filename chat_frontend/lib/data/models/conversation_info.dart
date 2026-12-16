import 'avatar.dart';
import 'room.dart';
import 'user_summary.dart';

/// Feature 014 — Snapshot 1 thành viên trong room info panel.
/// Trả ở field `topMembers` (admin trước, joinedAt ASC). Backend bản cũ chỉ
/// trả 5 người đầu — server chưa nâng cấp vẫn vậy.
class RoomInfoMember {
  final String userId;
  final String username;
  final String displayName;
  final Avatar? avatar;
  final String role; // "admin" | "member"
  final DateTime joinedAt;
  final String? lastReadMessageId;
  final int? lastReadMessageTs;

  const RoomInfoMember({
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatar,
    required this.role,
    required this.joinedAt,
    this.lastReadMessageId,
    this.lastReadMessageTs,
  });

  bool get isAdmin => role == 'admin';

  factory RoomInfoMember.fromJson(Map<String, dynamic> json) => RoomInfoMember(
    userId: json['userId'] as String,
    username: json['username'] as String,
    displayName: json['displayName'] as String,
    avatar: Avatar.fromJsonOrNull(json['avatar']),
    role: (json['role'] as String?) ?? 'member',
    joinedAt: DateTime.parse(json['joinedAt'] as String),
    lastReadMessageId: json['lastReadMessageId'] as String?,
    lastReadMessageTs: (json['lastReadMessageTs'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'username': username,
    'displayName': displayName,
    if (avatar != null) 'avatar': avatar!.toJson(),
    'role': role,
    'joinedAt': joinedAt.toIso8601String(),
    if (lastReadMessageId != null) 'lastReadMessageId': lastReadMessageId,
    if (lastReadMessageTs != null) 'lastReadMessageTs': lastReadMessageTs,
  };
}

/// DTO phía FE — Feature 013/014 panel "Thông tin hội thoại".
/// Mirror `ConversationInfoDto` ở backend (`chat/conversation/info/`).
class ConversationInfo {
  final String conversationId;
  final String type; // "dm" | "room"
  final UserSummary? peer; // non-null cho DM, null cho ROOM
  final String? peerLastReadMessageId;
  final int? peerLastReadMessageTs;

  // Feature 014 — ROOM specific (null cho DM)
  final String? name;
  final Avatar? avatar;
  final int? memberCount;
  final String? myRole; // "admin" | "member" của caller
  final String? createdBy; // userId của Trưởng nhóm (creator)
  /// True khi caller chính là Trưởng nhóm (createdBy == myUserId) — backend
  /// đã tính sẵn để FE không cần load myUserId riêng.
  final bool amIOwner;
  final List<RoomInfoMember>? topMembers;

  final bool isPinned;
  final DateTime? pinnedAt;
  final DateTime? mutedUntil;
  final int mediaCount;
  final int fileCount;
  final int linkCount;

  const ConversationInfo({
    required this.conversationId,
    required this.type,
    this.peer,
    this.peerLastReadMessageId,
    this.peerLastReadMessageTs,
    this.name,
    this.avatar,
    this.memberCount,
    this.myRole,
    this.createdBy,
    this.amIOwner = false,
    this.topMembers,
    required this.isPinned,
    this.pinnedAt,
    this.mutedUntil,
    required this.mediaCount,
    required this.fileCount,
    required this.linkCount,
  });

  bool get isRoom => type == 'room';

  /// Feature 030 — Kho cá nhân: không có đối phương, không có thành viên khác.
  bool get isSelfStore => type == 'self';
  bool get isDm => type == 'dm';
  bool get amIAdmin => myRole == 'admin';

  /// True khi người dùng được mời ra, chặn hoặc đổi vai trò [member] — một
  /// thành viên KHÁC. Bản sao của `RoomMembershipService.verifyCanActOn` ở
  /// backend: trưởng nhóm bất khả xâm phạm, và chỉ trưởng nhóm tác động được
  /// lên phó nhóm khác. Hiện nút mà backend chặn thì phó nhóm bấm chỉ nhận 403.
  ///
  /// Luôn false với chính mình — tự rời nhóm hay tự thôi làm phó nhóm là
  /// quyết định riêng của mỗi màn.
  bool canManageMember(RoomMember member) {
    if (!amIAdmin || member.userId == createdBy) return false;
    return amIOwner || !member.isAdmin;
  }

  /// Tiền tố id conversation thật do backend sinh (`c_` + ULID).
  static const String realIdPrefix = 'c_';

  /// True khi [id] là id conversation có thật trong DB. Với DM chưa từng nhắn
  /// tin, backend chưa tạo conversation nên trả dm-key tổng hợp
  /// `"<userA>_<userB>"` — id đó không có hàng `conversation_members` nào.
  static bool isRealConversationId(String id) => id.startsWith(realIdPrefix);

  /// False khi hội thoại chưa tồn tại phía server (DM chưa có tin nhắn nào).
  /// Mọi thao tác ghi theo hội thoại — ghim, tắt thông báo, tên gợi nhớ — chỉ
  /// khả dụng sau tin nhắn đầu tiên, vì chúng lưu trên hàng thành viên.
  bool get hasRealConversation => isRealConversationId(conversationId);

  /// [clearMutedUntil] = true xoá hẳn `mutedUntil` (unmute). Cần cờ riêng vì
  /// truyền `mutedUntil: null` không phân biệt được với "giữ nguyên".
  ConversationInfo copyWith({
    bool? isPinned,
    DateTime? mutedUntil,
    bool clearMutedUntil = false,
  }) => ConversationInfo(
    conversationId: conversationId,
    type: type,
    peer: peer,
    peerLastReadMessageId: peerLastReadMessageId,
    peerLastReadMessageTs: peerLastReadMessageTs,
    name: name,
    avatar: avatar,
    memberCount: memberCount,
    myRole: myRole,
    createdBy: createdBy,
    amIOwner: amIOwner,
    topMembers: topMembers,
    isPinned: isPinned ?? this.isPinned,
    pinnedAt: pinnedAt,
    mutedUntil: clearMutedUntil ? null : (mutedUntil ?? this.mutedUntil),
    mediaCount: mediaCount,
    fileCount: fileCount,
    linkCount: linkCount,
  );

  /// True khi mute đang hiệu lực ở thời điểm hiện tại. Client-side so sánh
  /// với `DateTime.now()` để tự coi mute hết hạn là không mute (FR-013).
  bool isMutedNow() =>
      mutedUntil != null && mutedUntil!.isAfter(DateTime.now());

  factory ConversationInfo.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['topMembers'] as List<dynamic>?;
    final peerJson = json['peer'] as Map<String, dynamic>?;
    return ConversationInfo(
      conversationId: json['conversationId'] as String,
      type: json['type'] as String,
      peer: peerJson == null ? null : UserSummary.fromJson(peerJson),
      peerLastReadMessageId: peerJson?['lastReadMessageId'] as String?,
      peerLastReadMessageTs: (peerJson?['lastReadMessageTs'] as num?)?.toInt(),
      name: json['name'] as String?,
      avatar: Avatar.fromJsonOrNull(json['avatar']),
      memberCount: (json['memberCount'] as num?)?.toInt(),
      myRole: json['myRole'] as String?,
      createdBy: json['createdBy'] as String?,
      amIOwner: json['amIOwner'] as bool? ?? false,
      topMembers: rawMembers
          ?.cast<Map<String, dynamic>>()
          .map(RoomInfoMember.fromJson)
          .toList(),
      isPinned: json['isPinned'] as bool? ?? false,
      pinnedAt: _ts(json['pinnedAt']),
      mutedUntil: _ts(json['mutedUntil']),
      mediaCount: (json['mediaCount'] as num?)?.toInt() ?? 0,
      fileCount: (json['fileCount'] as num?)?.toInt() ?? 0,
      linkCount: (json['linkCount'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'conversationId': conversationId,
    'type': type,
    if (peer != null) 'peer': peer!.toJson(),
    if (peerLastReadMessageId != null)
      'peerLastReadMessageId': peerLastReadMessageId,
    if (peerLastReadMessageTs != null)
      'peerLastReadMessageTs': peerLastReadMessageTs,
    if (name != null) 'name': name,
    if (avatar != null) 'avatar': avatar!.toJson(),
    if (memberCount != null) 'memberCount': memberCount,
    if (myRole != null) 'myRole': myRole,
    if (createdBy != null) 'createdBy': createdBy,
    'amIOwner': amIOwner,
    if (topMembers != null)
      'topMembers': topMembers!.map((m) => m.toJson()).toList(),
    'isPinned': isPinned,
    if (pinnedAt != null) 'pinnedAt': pinnedAt!.toIso8601String(),
    if (mutedUntil != null) 'mutedUntil': mutedUntil!.toIso8601String(),
    'mediaCount': mediaCount,
    'fileCount': fileCount,
    'linkCount': linkCount,
  };

  static DateTime? _ts(dynamic v) {
    if (v == null) return null;
    if (v is String) return DateTime.tryParse(v);
    if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
    return null;
  }
}
