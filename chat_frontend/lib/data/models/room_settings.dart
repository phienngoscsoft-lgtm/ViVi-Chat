/// Feature 029 — Các cờ quyền & hiển thị của một nhóm (037 thêm cờ thứ 8
/// [requireMemberApproval]).
///
/// Bất biến; mỗi lần gạt một cờ sinh một bản mới qua [copyWith] để cập nhật lạc
/// quan có thể trả về giá trị cũ khi server từ chối.
class RoomSettings {
  const RoomSettings({
    required this.allowMemberEditProfile,
    required this.allowMemberPin,
    required this.allowMemberCreateNote,
    required this.allowMemberCreatePoll,
    required this.allowMemberSendMessage,
    required this.highlightAdminMessages,
    required this.allowNewMemberReadHistory,
    required this.requireMemberApproval,
  });

  /// Bộ mặc định — phải khớp DEFAULT trong migration V55 và giá trị khởi tạo
  /// của `RoomSettingsEntity`. Dùng khi provider chưa nạp xong để giao diện
  /// không nhấp nháy giữa hai trạng thái.
  ///
  /// `allowMemberEditProfile` là cờ duy nhất mặc định tắt: đổi tên và ảnh nhóm
  /// vốn chỉ quản trị viên làm được, mặc định phải tái tạo đúng hành vi đó.
  ///
  /// `requireMemberApproval` mặc định bật (V69): thành viên thường thêm người
  /// thì phải chờ trưởng/phó nhóm duyệt, không nhóm nào bị nới quyền âm thầm.
  static const RoomSettings defaults = RoomSettings(
    allowMemberEditProfile: false,
    allowMemberPin: true,
    allowMemberCreateNote: true,
    allowMemberCreatePoll: true,
    allowMemberSendMessage: true,
    highlightAdminMessages: true,
    allowNewMemberReadHistory: true,
    requireMemberApproval: true,
  );

  final bool allowMemberEditProfile;
  final bool allowMemberPin;
  final bool allowMemberCreateNote;
  final bool allowMemberCreatePoll;
  final bool allowMemberSendMessage;
  final bool highlightAdminMessages;
  final bool allowNewMemberReadHistory;

  /// Feature 037 — Người do thành viên thường thêm vào phải chờ duyệt.
  final bool requireMemberApproval;

  factory RoomSettings.fromJson(Map<String, dynamic> json) {
    bool read(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    return RoomSettings(
      allowMemberEditProfile: read(
        'allowMemberEditProfile',
        defaults.allowMemberEditProfile,
      ),
      allowMemberPin: read('allowMemberPin', defaults.allowMemberPin),
      allowMemberCreateNote: read(
        'allowMemberCreateNote',
        defaults.allowMemberCreateNote,
      ),
      allowMemberCreatePoll: read(
        'allowMemberCreatePoll',
        defaults.allowMemberCreatePoll,
      ),
      allowMemberSendMessage: read(
        'allowMemberSendMessage',
        defaults.allowMemberSendMessage,
      ),
      highlightAdminMessages: read(
        'highlightAdminMessages',
        defaults.highlightAdminMessages,
      ),
      allowNewMemberReadHistory: read(
        'allowNewMemberReadHistory',
        defaults.allowNewMemberReadHistory,
      ),
      requireMemberApproval: read(
        'requireMemberApproval',
        defaults.requireMemberApproval,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'allowMemberEditProfile': allowMemberEditProfile,
    'allowMemberPin': allowMemberPin,
    'allowMemberCreateNote': allowMemberCreateNote,
    'allowMemberCreatePoll': allowMemberCreatePoll,
    'allowMemberSendMessage': allowMemberSendMessage,
    'highlightAdminMessages': highlightAdminMessages,
    'allowNewMemberReadHistory': allowNewMemberReadHistory,
    'requireMemberApproval': requireMemberApproval,
  };

  RoomSettings copyWith({
    bool? allowMemberEditProfile,
    bool? allowMemberPin,
    bool? allowMemberCreateNote,
    bool? allowMemberCreatePoll,
    bool? allowMemberSendMessage,
    bool? highlightAdminMessages,
    bool? allowNewMemberReadHistory,
    bool? requireMemberApproval,
  }) {
    return RoomSettings(
      allowMemberEditProfile:
          allowMemberEditProfile ?? this.allowMemberEditProfile,
      allowMemberPin: allowMemberPin ?? this.allowMemberPin,
      allowMemberCreateNote:
          allowMemberCreateNote ?? this.allowMemberCreateNote,
      allowMemberCreatePoll:
          allowMemberCreatePoll ?? this.allowMemberCreatePoll,
      allowMemberSendMessage:
          allowMemberSendMessage ?? this.allowMemberSendMessage,
      highlightAdminMessages:
          highlightAdminMessages ?? this.highlightAdminMessages,
      allowNewMemberReadHistory:
          allowNewMemberReadHistory ?? this.allowNewMemberReadHistory,
      requireMemberApproval:
          requireMemberApproval ?? this.requireMemberApproval,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoomSettings &&
          other.allowMemberEditProfile == allowMemberEditProfile &&
          other.allowMemberPin == allowMemberPin &&
          other.allowMemberCreateNote == allowMemberCreateNote &&
          other.allowMemberCreatePoll == allowMemberCreatePoll &&
          other.allowMemberSendMessage == allowMemberSendMessage &&
          other.highlightAdminMessages == highlightAdminMessages &&
          other.allowNewMemberReadHistory == allowNewMemberReadHistory &&
          other.requireMemberApproval == requireMemberApproval;

  @override
  int get hashCode => Object.hash(
    allowMemberEditProfile,
    allowMemberPin,
    allowMemberCreateNote,
    allowMemberCreatePoll,
    allowMemberSendMessage,
    highlightAdminMessages,
    allowNewMemberReadHistory,
    requireMemberApproval,
  );
}
