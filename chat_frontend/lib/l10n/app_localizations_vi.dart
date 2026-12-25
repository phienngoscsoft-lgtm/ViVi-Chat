// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appTitle => 'ViVi Chat';

  @override
  String get settings => 'Cài đặt';

  @override
  String get settingsGeneral => 'Cài đặt chung';

  @override
  String get settingsNotifications => 'Thông báo';

  @override
  String get settingsShortcuts => 'Phím tắt';

  @override
  String get settingsAbout => 'Giới thiệu';

  @override
  String get languageDisplay => 'Ngôn ngữ hiển thị';

  @override
  String get close => 'Đóng';

  @override
  String get startWithSystem => 'Khởi động cùng hệ thống';

  @override
  String get startWithSystemDesc => 'Tự động mở ứng dụng khi bật máy tính.';

  @override
  String get languageVi => 'Tiếng Việt';

  @override
  String get languageEn => 'English';

  @override
  String get settingsMessages => 'Tin nhắn';

  @override
  String get autoMentionOnReply => 'Tự động nhắc tên khi trả lời trong nhóm';

  @override
  String get autoMentionOnReplyDesc =>
      'Tự chèn @tên người được trả lời vào ô soạn tin khi bạn trả lời tin nhắn trong nhóm.';

  @override
  String get notificationConfig => 'Cấu hình thông báo';

  @override
  String get playNotificationSound => 'Phát âm thanh khi có tin nhắn mới';

  @override
  String get playNotificationSoundDesc =>
      'Ứng dụng sẽ phát ra âm thanh chuông báo.';

  @override
  String get desktopNotifications =>
      'Thông báo màn hình (Desktop Notifications)';

  @override
  String get showDesktopNotifications => 'Hiển thị thông báo khi có tin nhắn';

  @override
  String get showDesktopNotificationsDesc =>
      'Popup thông báo sẽ hiện góc màn hình.';

  @override
  String get previewMessage => 'Xem trước nội dung tin nhắn';

  @override
  String get previewMessageDesc =>
      'Hiện nội dung tin nhắn trong thông báo. Khi tắt, thông báo chỉ ghi \"Tin nhắn mới\".';

  @override
  String get shortcutList => 'Danh sách phím tắt';

  @override
  String get shortcutDesc => 'Sử dụng phím tắt giúp bạn nhắn tin nhanh hơn.';

  @override
  String get shortcutSendMessage => 'Gửi tin nhắn';

  @override
  String get shortcutNewLine => 'Xuống dòng';

  @override
  String get shortcutSearch => 'Tìm tin nhắn trong hội thoại đang mở';

  @override
  String get shortcutClose => 'Đóng cửa sổ hiện tại';

  @override
  String get aboutAppTitle => 'ViVi Chat - Liên lạc nội bộ';

  @override
  String aboutVersion(String version, String build) {
    return 'Phiên bản $version (build $build)';
  }

  @override
  String get aboutDesc =>
      'Ứng dụng liên lạc và làm việc nội bộ doanh nghiệp. Mọi dữ liệu của bạn được bảo mật tuyệt đối.';

  @override
  String get aboutCopyright => '© 2026 Nội bộ Công ty. All rights reserved.';

  @override
  String get messages => 'Tin nhắn';

  @override
  String get contacts => 'Danh bạ';

  @override
  String get contactsComingSoon => 'Danh bạ — tính năng đang phát triển';

  @override
  String get importantMessages => 'Tin nhắn quan trọng';

  @override
  String get fileCabinet => 'Tủ tài liệu';

  @override
  String get fileCabinetComingSoon => 'Tủ tài liệu — tính năng đang phát triển';

  @override
  String get work => 'Công việc';

  @override
  String get workComingSoon => 'Công việc — tính năng đang phát triển';

  @override
  String get accountInfo => 'Thông tin tài khoản';

  @override
  String get myProfile => 'Hồ sơ của bạn';

  @override
  String get logout => 'Đăng xuất';

  @override
  String get unpin => 'Bỏ ghim';

  @override
  String get pin => 'Ghim hội thoại';

  @override
  String get moveToPriority => 'Chuyển sang mục Ưu tiên';

  @override
  String get moveToOther => 'Chuyển sang mục Khác';

  @override
  String get assignedTagRemoved => 'Đã bỏ phân loại hội thoại';

  @override
  String assignedTagAdded(String tag) {
    return 'Đã phân loại hội thoại vào nhóm: $tag';
  }

  @override
  String get manageTags => 'Quản lý thẻ phân loại';

  @override
  String get classify => 'Phân loại';

  @override
  String get markAsRead => 'Đánh dấu đã đọc';

  @override
  String get markAsUnread => 'Đánh dấu chưa đọc';

  @override
  String get conversationOptions => 'Tùy chọn';

  @override
  String get swipeActionMore => 'Thêm';

  @override
  String get swipeActionDelete => 'Xóa';

  @override
  String get swipeActionRead => 'Đã đọc';

  @override
  String get swipeActionUnread => 'Chưa đọc';

  @override
  String get inviteToGroup => 'Thêm vào nhóm';

  @override
  String get muteConversation => 'Tắt thông báo';

  @override
  String get unmuteConversation => 'Bật thông báo';

  @override
  String get deleteHistory => 'Xóa lịch sử trò chuyện';

  @override
  String get deleteHistoryConfirm => 'Xóa lịch sử trò chuyện?';

  @override
  String get cannotUndo => 'Hành động này không thể hoàn tác.';

  @override
  String get delete => 'Xóa';

  @override
  String get cancel => 'Hủy';

  @override
  String get toastMuteEnabled => 'Đã tắt thông báo hội thoại';

  @override
  String get toastMuteDisabled => 'Đã bật thông báo hội thoại';

  @override
  String get loginSubTitle =>
      'Đăng nhập tài khoản ViViChat\nđể kết nối và trao đổi công việc cùng đồng nghiệp';

  @override
  String get loginWithPassword => 'Đăng nhập với mật khẩu';

  @override
  String get username => 'Username';

  @override
  String get password => 'Mật khẩu';

  @override
  String get noAccountRegisterNow => 'Chưa có tài khoản? Đăng ký ngay';

  @override
  String get registerSubTitle =>
      'Đăng ký tài khoản ViViChat\nđể kết nối và trao đổi công việc cùng đồng nghiệp';

  @override
  String get register => 'Đăng ký';

  @override
  String get usernameRegisterHint => 'Username (3-32, chữ/số/_)';

  @override
  String get passwordRegisterHint => 'Mật khẩu (tối thiểu 8 ký tự)';

  @override
  String get displayNameHint => 'Tên hiển thị';

  @override
  String get createAccount => 'Tạo tài khoản';

  @override
  String get alreadyHaveAccount => 'Đã có tài khoản? Đăng nhập ngay';

  @override
  String get errInvalidCredentials => 'Sai username hoặc password';

  @override
  String get errUsernameLength => 'Username phải dài 3-32 ký tự';

  @override
  String get errUsernameFormat => 'Username chỉ gồm chữ, số, dấu gạch dưới';

  @override
  String get errPasswordLength => 'Password phải đủ 8 ký tự trở lên';

  @override
  String get emptyOtherConversations => 'Chưa có hội thoại trong mục Khác';

  @override
  String get emptyConversations => 'Chưa có cuộc trò chuyện';

  @override
  String get addConversation => 'Thêm cuộc trò chuyện';

  @override
  String errLoadConversations(Object error) {
    return 'Không tải được danh sách: $error';
  }

  @override
  String get retry => 'Thử lại';

  @override
  String get search => 'Tìm kiếm';

  @override
  String get createGroup => 'Tạo nhóm';

  @override
  String get tabPriority => 'Ưu tiên';

  @override
  String get tabOther => 'Khác';

  @override
  String get unread => 'Chưa đọc';

  @override
  String get filtering => 'Đang lọc';

  @override
  String get byStatus => 'Theo trạng thái';

  @override
  String get all => 'Tất cả';

  @override
  String get byTags => 'Theo thẻ phân loại';

  @override
  String get options => 'Tuỳ chọn';

  @override
  String get confirm => 'Xác nhận';

  @override
  String get confirmMarkAllAsRead =>
      'Bạn có chắc chắn muốn đánh dấu đã đọc cho tất cả cuộc trò chuyện?';

  @override
  String get cancelCaps => 'HỦY';

  @override
  String get markAllAsReadCaps => 'ĐÁNH DẤU ĐÃ ĐỌC';

  @override
  String featureComingSoon(String label) {
    return '$label — tính năng đang phát triển';
  }

  @override
  String get hideConversation => 'Ẩn cuộc trò chuyện';

  @override
  String get hideConversationDesc =>
      'Nhập mã PIN 4 chữ số để ẩn cuộc trò chuyện này:';

  @override
  String get setupPinTitle => 'Đặt mã PIN 4 số';

  @override
  String get setupPinDesc =>
      'Tạo mã PIN 4 chữ số để bảo vệ các cuộc trò chuyện bị ẩn:';

  @override
  String get confirmPinTitle => 'Xác nhận mã PIN';

  @override
  String get confirmPinDesc => 'Nhập lại mã PIN 4 chữ số để xác nhận:';

  @override
  String get enterPinToUnlock => 'Nhập mã PIN để mở cuộc trò chuyện bị ẩn:';

  @override
  String get pinMismatchError => 'Mã PIN không trùng khớp. Vui lòng thử lại!';

  @override
  String get incorrectPinError => 'Mã PIN không đúng. Vui lòng thử lại!';

  @override
  String get unhideConversation => 'Bỏ ẩn cuộc trò chuyện';

  @override
  String get unhideConversationDesc =>
      'Bạn có chắc chắn muốn hiển thị lại cuộc trò chuyện này trong danh sách tin nhắn?';

  @override
  String get toastUnhideSuccess => 'Đã hiện lại cuộc trò chuyện';

  @override
  String get hiddenConversationsSection => 'Cuộc trò chuyện bị ẩn';

  @override
  String get enterPin => 'Nhập mã PIN';

  @override
  String get hide => 'ẨN';

  @override
  String get deleteConversation => 'Xóa cuộc trò chuyện';

  @override
  String get deleteConversationDesc =>
      'Bạn có chắc chắn muốn xóa cuộc trò chuyện này? Toàn bộ lịch sử tin nhắn sẽ bị xóa và không thể khôi phục.';

  @override
  String get reportViolation => 'Báo cáo vi phạm';

  @override
  String get reportViolationDesc =>
      'Bạn có chắc chắn muốn báo cáo tài khoản/nhóm này vì hành vi vi phạm điều khoản dịch vụ của hệ thống?';

  @override
  String get report => 'BÁO CÁO';

  @override
  String get reportViolationSuccess =>
      'Cảm ơn bạn đã báo cáo. Chúng tôi sẽ xem xét trong thời gian sớm nhất.';

  @override
  String get toastMute1h => 'Đã tắt thông báo trong 1 giờ';

  @override
  String get toastMute4h => 'Đã tắt thông báo trong 4 giờ';

  @override
  String get toastMute8h => 'Đã tắt thông báo trong 8 giờ';

  @override
  String get toastMuteForever => 'Đã tắt thông báo vĩnh viễn';

  @override
  String get mute1h => 'Trong 1 giờ';

  @override
  String get mute4h => 'Trong 4 giờ';

  @override
  String get mute8h => 'Trong 8 giờ';

  @override
  String get muteForever => 'Cho đến khi được mở lại';

  @override
  String get toastMuteOff => 'Đã bật thông báo hội thoại';

  @override
  String get toastMuteOn => 'Đã tắt thông báo hội thoại';

  @override
  String get toastHideSuccess => 'Đã ẩn trò chuyện';

  @override
  String get toastDeleteSuccess => 'Đã xóa cuộc trò chuyện';

  @override
  String get toastAutoDeleteOff => 'Đã tắt tự động xóa tin nhắn';

  @override
  String get toastAutoDelete1d => 'Đã thiết lập tin nhắn tự xóa sau 1 ngày';

  @override
  String get toastAutoDelete7d => 'Đã thiết lập tin nhắn tự xóa sau 7 ngày';

  @override
  String get toastAutoDelete30d => 'Đã thiết lập tin nhắn tự xóa sau 30 ngày';

  @override
  String get noAutoDelete => 'Không tự xóa';

  @override
  String get autoDelete1d => 'Tự xóa sau 1 ngày';

  @override
  String get autoDelete7d => 'Tự xóa sau 7 ngày';

  @override
  String get autoDelete30d => 'Tự xóa sau 30 ngày';

  @override
  String get autoDeleteMessages => 'Tin nhắn tự xóa';

  @override
  String get deleteConversationMenu => 'Xóa hội thoại';

  @override
  String get clearChatHistoryMenu => 'Xóa lịch sử trò chuyện';

  @override
  String get clearChatHistoryTitle => 'Xóa lịch sử trò chuyện';

  @override
  String get clearChatHistoryDesc =>
      'Toàn bộ tin nhắn trong cuộc trò chuyện này sẽ bị xóa chỉ ở phía bạn. Đối phương vẫn giữ nguyên tin nhắn. Bạn có chắc chắn?';

  @override
  String get clearChatHistoryConfirm => 'XÓA LỊCH SỬ';

  @override
  String get toastClearHistorySuccess => 'Đã xóa lịch sử trò chuyện';

  @override
  String get clearChatHistoryFailed => 'Không thể xóa lịch sử trò chuyện';

  @override
  String get reportViolationMenu => 'Báo xấu';

  @override
  String get groupChat => 'Nhóm chat';

  @override
  String youWithColon(String text) {
    return 'Bạn: $text';
  }

  @override
  String get you => 'Bạn';

  @override
  String get muteNotification => 'Tắt thông báo';

  @override
  String get unmuteNotification => 'Bật thông báo';

  @override
  String get strangerLabel => 'người dùng';

  @override
  String get importantMessagesTitle => 'Tin nhắn quan trọng';

  @override
  String toastLoadBookmarksError(Object error) {
    return 'Lỗi tải bookmark: $error';
  }

  @override
  String get messageRecalled => 'Tin nhắn đã thu hồi';

  @override
  String get emptyLabel => '(rỗng)';

  @override
  String get today => 'Hôm nay';

  @override
  String get yesterday => 'Hôm qua';

  @override
  String get noImportantMessages =>
      'Chưa có tin nhắn quan trọng nào.\nGiữ một tin và chọn \"Đánh dấu tin nhắn\" để lưu lại.';

  @override
  String get bookmarksSidebarTitle => 'Tin đánh dấu';

  @override
  String get removeBookmark => 'Bỏ đánh dấu';

  @override
  String toastRemoveBookmarkError(Object error) {
    return 'Không bỏ đánh dấu được: $error';
  }

  @override
  String get addConversationTooltip => 'Thêm cuộc trò chuyện';

  @override
  String get exitSelectionMode => 'Thoát chế độ chọn';

  @override
  String selectedMessagesCount(int count) {
    return 'Đã chọn $count tin nhắn';
  }

  @override
  String get copySelected => 'Copy các tin đã chọn';

  @override
  String copiedMessagesCount(int count) {
    return 'Đã copy $count tin nhắn';
  }

  @override
  String get shareSelected => 'Chia sẻ các tin đã chọn';

  @override
  String get recallSelected => 'Thu hồi các tin đã chọn';

  @override
  String recalledMessagesCount(int count) {
    return 'Đã thu hồi $count tin nhắn';
  }

  @override
  String get recallSelectedConfirmAction => 'Thu hồi';

  @override
  String get recallSelectedConfirmTitle => 'Thu hồi tin nhắn?';

  @override
  String recallSelectedConfirmBody(int count) {
    return '$count tin nhắn sẽ được thu hồi với mọi người trong cuộc trò chuyện. Không thể hoàn tác.';
  }

  @override
  String get deleteForYou => 'Xoá ở phía bạn';

  @override
  String get inviteToGroupTitle => 'Mời tham gia nhóm';

  @override
  String get searchGroupHint => 'Tìm nhóm theo tên';

  @override
  String get noMatchingGroup => 'Không tìm thấy nhóm phù hợp';

  @override
  String inviteSentTo(String name) {
    return 'Đã gửi lời mời tham gia nhóm đến $name';
  }

  @override
  String get adminPermissionRequired =>
      'Chỉ quản trị viên mới có quyền thêm thành viên';

  @override
  String inviteToGroupError(String error) {
    return 'Không thể mời vào nhóm: $error';
  }

  @override
  String addedToGroupSuccess(int successCount, int failCount) {
    return 'Đã thêm vào $successCount nhóm, thất bại $failCount nhóm (yêu cầu quyền Admin)';
  }

  @override
  String get invite => 'Mới';

  @override
  String get chatsTab => 'Trò chuyện';

  @override
  String get groupsTab => 'Nhóm';

  @override
  String errLoadMoreHistory(Object error) {
    return 'Không tải thêm được lịch sử: $error';
  }

  @override
  String get errMessageNotFound =>
      'Không tìm thấy tin nhắn hoặc tin nhắn quá cũ';

  @override
  String get errMessageDeleted => 'Tin nhắn không tồn tại hoặc đã bị xóa';

  @override
  String get jumpingToMessage => 'Đang mở tin nhắn…';

  @override
  String get errJumpToMessage =>
      'Chưa cuộn tới được tin nhắn — thử lại giúp mình';

  @override
  String errRealtimeConnect(Object error) {
    return 'Không kết nối được realtime: $error';
  }

  @override
  String errLoadHistory(Object error) {
    return 'Không tải được lịch sử: $error';
  }

  @override
  String errRealtimeError(Object error) {
    return 'Realtime lỗi: $error';
  }

  @override
  String errUnpinFailed(Object error) {
    return 'Không bỏ ghim được: $error';
  }

  @override
  String errReactionFailed(Object error) {
    return 'Không lưu được biểu cảm: $error';
  }

  @override
  String errImageSelectFailed(Object error) {
    return 'Không mở được trình chọn ảnh: $error';
  }

  @override
  String errImageSendFailed(String name, Object error) {
    return 'Gửi ảnh \"$name\" lỗi: $error';
  }

  @override
  String errFileSelectFailed(Object error) {
    return 'Không mở được trình chọn tệp: $error';
  }

  @override
  String errFileReadFailed(String name) {
    return 'Không đọc được tệp \"$name\"';
  }

  @override
  String get filePickerStillBusy => 'Đang chuẩn bị tệp đã chọn, vui lòng chờ';

  @override
  String get filePickerPreparing => 'Đang tải tệp đã chọn về máy…';

  @override
  String errFileTooLarge(String name, int maxMb) {
    return 'Tệp \"$name\" vượt quá ${maxMb}MB, không gửi được';
  }

  @override
  String errFileSendFailed(String name, Object error) {
    return 'Gửi tệp \"$name\" lỗi: $error';
  }

  @override
  String errCardSendFailed(Object error) {
    return 'Gửi danh thiếp lỗi: $error';
  }

  @override
  String errStickerSendFailed(Object error) {
    return 'Gửi sticker lỗi: $error';
  }

  @override
  String errSendFailed(Object error) {
    return 'Gửi lỗi: $error';
  }

  @override
  String membersCount(int count) {
    return '$count thành viên';
  }

  @override
  String get connectingWithDots => 'Đang kết nối…';

  @override
  String get disconnected => 'Mất kết nối';

  @override
  String get inactive => 'Không hoạt động';

  @override
  String get active => 'Đang hoạt động';

  @override
  String lastSeenMinutesAgo(int count) {
    return 'Truy cập $count phút trước';
  }

  @override
  String lastSeenHoursAgo(int count) {
    return 'Truy cập $count giờ trước';
  }

  @override
  String lastSeenDaysAgo(int count) {
    return 'Truy cập $count ngày trước';
  }

  @override
  String get repliedToYou => 'chính bạn';

  @override
  String get noMessagesGetStarted =>
      'Chưa có tin nhắn — gửi lời chào để bắt đầu nhé';

  @override
  String toastDeleteMessagesSuccess(int count) {
    return 'Đã xoá $count tin nhắn ở phía bạn';
  }

  @override
  String toastDeleteMessagesError(Object error) {
    return 'Xoá lỗi: $error';
  }

  @override
  String get shareComingSoon => 'Chia sẻ — tính năng đang phát triển';

  @override
  String get repliedOriginalMessageRecalled =>
      'Tin nhắn gốc đã thu hồi — đã huỷ trích dẫn';

  @override
  String get quickLikeTooltip => 'Thả 👍 nhanh';

  @override
  String get isTyping => 'đang soạn tin...';

  @override
  String get justNow => 'vừa xong';

  @override
  String minutesAgo(int count) {
    return '$count phút';
  }

  @override
  String hoursAgo(int count) {
    return '$count giờ';
  }

  @override
  String daysAgo(int count) {
    return '$count ngày';
  }

  @override
  String get send => 'Gửi';

  @override
  String get sticker => 'Sticker';

  @override
  String get stickerComingSoon => 'Sticker (sắp ra mắt)';

  @override
  String get images => 'Gửi ảnh';

  @override
  String get imagesComingSoon => 'Gửi ảnh (sắp ra mắt)';

  @override
  String get photosAndVideos => 'Ảnh/Video';

  @override
  String get composerFileAction => 'File';

  @override
  String get attachFile => 'Đính kèm tệp';

  @override
  String get attachFileComingSoon => 'Đính kèm (sắp ra mắt)';

  @override
  String get formatText => 'Định dạng văn bản';

  @override
  String get shareContact => 'Chia sẻ danh thiếp';

  @override
  String get voiceMessage => 'Tin nhắn thoại';

  @override
  String get moreOptions => 'Tuỳ chọn khác';

  @override
  String get moreOptionsComingSoon => 'Tuỳ chọn khác (sắp ra mắt)';

  @override
  String get inputMessageHint => 'Nhập tin nhắn...';

  @override
  String get group => 'Nhóm';

  @override
  String chatWith(String name) {
    return 'Chat với $name';
  }

  @override
  String get messageDetails => 'Chi tiết tin nhắn';

  @override
  String get sender => 'Người gửi';

  @override
  String get time => 'Thời gian';

  @override
  String get length => 'Độ dài';

  @override
  String charactersCount(int count) {
    return '$count ký tự';
  }

  @override
  String get back => 'Quay lại';

  @override
  String get members => 'Thành viên';

  @override
  String get addMember => 'Thêm thành viên';

  @override
  String membersListWithCount(int count) {
    return 'Danh sách thành viên ($count)';
  }

  @override
  String get groupOwner => 'Trưởng nhóm';

  @override
  String get memberDeactivated => 'Đã khoá';

  @override
  String get groupAdmin => 'Phó nhóm';

  @override
  String get transferOwnershipAndLeave => 'Chuyển quyền và rời nhóm';

  @override
  String get transferOwnershipAndLeaveConfirm =>
      'Quyền trưởng nhóm sẽ được chuyển cho thành viên đã chọn, sau đó bạn rời nhóm. Tiếp tục?';

  @override
  String get leaveRoom => 'Rời nhóm';

  @override
  String get leaveRoomConfirm =>
      'Bạn có chắc muốn rời nhóm này? Bạn sẽ không nhận được tin mới từ nhóm sau khi rời.';

  @override
  String transferOwnershipFailed(Object error) {
    return 'Chuyển quyền thất bại: $error';
  }

  @override
  String get leftRoomToast => 'Đã rời nhóm';

  @override
  String leaveRoomFailed(Object error) {
    return 'Rời nhóm thất bại: $error';
  }

  @override
  String promotedToAdminToast(String name) {
    return 'Đã thăng cấp $name thành phó nhóm';
  }

  @override
  String demotedToMemberToast(String name) {
    return 'Đã hạ $name thành thành viên';
  }

  @override
  String changeRoleFailed(Object error) {
    return 'Đổi vai trò thất bại: $error';
  }

  @override
  String get removeFromGroup => 'Xoá khỏi nhóm';

  @override
  String removeFromGroupConfirm(String name) {
    return 'Bạn có chắc muốn xoá $name khỏi nhóm?';
  }

  @override
  String get remove => 'Xoá';

  @override
  String removedFromGroupToast(String name) {
    return 'Đã xoá $name khỏi nhóm';
  }

  @override
  String removeFailed(Object error) {
    return 'Xoá thất bại: $error';
  }

  @override
  String get demoteAdmin => 'Hạ phó nhóm';

  @override
  String get promoteToAdmin => 'Thêm phó nhóm';

  @override
  String get copyGroup => 'Copy nhóm';

  @override
  String noSearchResults(String query) {
    return 'Không tìm thấy kết quả cho \"$query\"';
  }

  @override
  String get filterBy => 'Lọc theo:';

  @override
  String get messagesTab => 'Tin nhắn';

  @override
  String get filesTab => 'File';

  @override
  String searchError(Object error) {
    return 'Lỗi tìm kiếm: $error';
  }

  @override
  String get dateSent => 'Ngày gửi';

  @override
  String fromWithDate(String date) {
    return 'Từ $date';
  }

  @override
  String toWithDate(String date) {
    return 'Đến $date';
  }

  @override
  String get last7Days => '7 ngày qua';

  @override
  String get last30Days => '30 ngày qua';

  @override
  String get last90Days => '90 ngày qua';

  @override
  String get selectTimeRange => 'Chọn khoảng thời gian';

  @override
  String get fromDate => 'Từ ngày';

  @override
  String get toDate => 'Đến ngày';

  @override
  String get suggestedTime => 'Gợi ý thời gian';

  @override
  String get weekdayCn => 'CN';

  @override
  String get weekdayT2 => 'T2';

  @override
  String get weekdayT3 => 'T3';

  @override
  String get weekdayT4 => 'T4';

  @override
  String get weekdayT5 => 'T5';

  @override
  String get weekdayT6 => 'T6';

  @override
  String get weekdayT7 => 'T7';

  @override
  String get searchEmptyHint =>
      'Hãy nhập từ khóa để bắt đầu tìm kiếm\ntin nhắn và file trong trò chuyện';

  @override
  String get searchInConversation => 'Tìm kiếm trong trò chuyện';

  @override
  String get enterKeywordsToSearch => 'Nhập từ khóa để tìm kiếm';

  @override
  String get clearTooltip => 'Xóa';

  @override
  String get unnamedFile => '(tệp không tên)';

  @override
  String get clearFilter => 'Bỏ lọc';

  @override
  String failedToLoad(Object error) {
    return 'Không tải được: $error';
  }

  @override
  String get globalSearchTabContacts => 'Liên hệ';

  @override
  String get globalSearchError => 'Đã xảy ra lỗi';

  @override
  String get globalSearchSeeAllMessages => 'Xem tất cả tin nhắn';

  @override
  String get globalSearchGroupNotSupported => 'Tính năng nhóm chưa được hỗ trợ';

  @override
  String get globalSearchFileSearchComingSoon =>
      'Tính năng tìm kiếm file đang được phát triển';

  @override
  String get globalSearchEmptyResult => 'Không tìm thấy kết quả';

  @override
  String get globalSearchEmptyHint => 'Vui lòng thử lại từ khóa khác';

  @override
  String get globalSearchInitialHint =>
      'Nhập từ khóa để tìm kiếm liên hệ, tin nhắn';

  @override
  String get globalSearchRecentTitle => 'Tìm gần đây';

  @override
  String get globalSearchRecentRemove => 'Xoá khỏi danh sách tìm gần đây';

  @override
  String get globalSearchFilterFileType => 'Loại';

  @override
  String get globalSearchFilterFileTypeFilterLabel => 'Lọc loại file';

  @override
  String get globalSearchFilterDateFilterLabel => 'Lọc ngày gửi';

  @override
  String get senderFilterTitle => 'Chọn người gửi';

  @override
  String get senderFilterMe => 'Tôi';

  @override
  String senderFilterMeWithDisplay(String displayName) {
    return 'Tôi ($displayName)';
  }

  @override
  String get dateFilterClear => 'Xoá lọc';

  @override
  String get dateFilterApply => 'Áp dụng';

  @override
  String get last365Days => '365 ngày qua';

  @override
  String get personal => 'Cá nhân';

  @override
  String get tagCustomer => 'Khách hàng';

  @override
  String get tagFamily => 'Gia đình';

  @override
  String get tagWork => 'Công việc';

  @override
  String get tagFriends => 'Bạn bè';

  @override
  String get tagReplyLater => 'Trả lời sau';

  @override
  String get tagColleagues => 'Đồng nghiệp';

  @override
  String get searchFieldPlaceholder => 'Số điện thoại / Username';

  @override
  String get searchInitialPrompt =>
      'Nhập số điện thoại hoặc Username để tìm kiếm đồng nghiệp.';

  @override
  String get searchResultsTitle => 'Kết quả tìm kiếm';

  @override
  String get sendMessageButton => 'Nhắn tin';

  @override
  String get profileCallButton => 'Gọi điện';

  @override
  String get profilePersonalInfo => 'Thông tin cá nhân';

  @override
  String get profilePhotos => 'Hình ảnh';

  @override
  String get profileNoPersonalInfo => 'Chưa cập nhật thông tin';

  @override
  String get coverChange => 'Đổi ảnh bìa';

  @override
  String get coverRemove => 'Gỡ ảnh bìa';

  @override
  String get coverUpdateTitle => 'Cập nhật ảnh bìa';

  @override
  String get coverUpdated => 'Đã cập nhật ảnh bìa';

  @override
  String get coverRemoved => 'Đã gỡ ảnh bìa';

  @override
  String get coverRemoveConfirmTitle => 'Gỡ ảnh bìa?';

  @override
  String get coverRemoveConfirmMessage =>
      'Hồ sơ của bạn sẽ quay về nền màu mặc định.';

  @override
  String createGroupFailed(Object error) {
    return 'Tạo nhóm thất bại: $error';
  }

  @override
  String get groupNameHint => 'Nhập tên nhóm...';

  @override
  String get searchMemberHint => 'Tìm theo tên hoặc @username';

  @override
  String get noRecentChatsToGroup =>
      'Chưa có trò chuyện nào — gõ tên/@username để tìm đồng nghiệp thêm vào nhóm.';

  @override
  String get recentChats => 'Trò chuyện gần đây';

  @override
  String noMembersFound(String query) {
    return 'Không có ai khớp với \"$query\"';
  }

  @override
  String get deselectTooltip => 'Bỏ chọn';

  @override
  String get creating => 'Đang tạo…';

  @override
  String get selected => 'Đã chọn';

  @override
  String get statusMuted => 'Đang tắt';

  @override
  String get statusPinned => 'Đã ghim';

  @override
  String get toastPinEnabled => 'Đã ghim hội thoại';

  @override
  String get toastPinDisabled => 'Đã bỏ ghim';

  @override
  String cannotUpdate(Object error) {
    return 'Không cập nhật được: $error';
  }

  @override
  String get searchNoResultsFound =>
      'Không tìm thấy tài khoản phù hợp với từ khóa này.';

  @override
  String get copy => 'Copy';

  @override
  String pinnedListWithCount(int count) {
    return 'Danh sách ghim ($count)';
  }

  @override
  String get collapse => 'Thu gọn';

  @override
  String get message => 'Tin nhắn';

  @override
  String get note => 'Ghi chú';

  @override
  String get poll => 'Bình chọn';

  @override
  String get appointment => 'Nhắc hẹn';

  @override
  String morePins(int count) {
    return '+$count ghim';
  }

  @override
  String get unpinMessage => 'Bỏ ghim tin nhắn';

  @override
  String get pinMessage => 'Ghim tin nhắn';

  @override
  String get toastPinGroupEnabled => 'Đã ghim nhóm';

  @override
  String errPinFailed(Object error) {
    return 'Không lưu được ghim: $error';
  }

  @override
  String get verbPinned => 'đã ghim';

  @override
  String get verbUnpinned => 'đã bỏ ghim';

  @override
  String get fallbackMessagePreview => 'tin nhắn';

  @override
  String get view => 'Xem';

  @override
  String get permissionPinDesc =>
      'Ghim tin nhắn, ghi chú, bình chọn lên đầu hội thoại';

  @override
  String get conversationInfo => 'Thông tin hội thoại';

  @override
  String errLoadConversation(Object error) {
    return 'Không tải được hội thoại: $error';
  }

  @override
  String get errNoPeerData => 'Panel không có dữ liệu peer.';

  @override
  String get mediaPhotosVideos => 'Ảnh/Video';

  @override
  String errLoadMedia(Object error) {
    return 'Lỗi tải Ảnh/Video: $error';
  }

  @override
  String get viewAll => 'Xem tất cả';

  @override
  String get mediaFiles => 'File';

  @override
  String errLoadFiles(Object error) {
    return 'Lỗi tải File: $error';
  }

  @override
  String get mediaLinks => 'Link';

  @override
  String errLoadLinks(Object error) {
    return 'Lỗi tải Link: $error';
  }

  @override
  String errLoadInfo(Object error) {
    return 'Không tải được thông tin: $error';
  }

  @override
  String get muteUntil8AM => 'Cho đến 8:00 AM';

  @override
  String get unmuteLabel => 'Bỏ tắt thông báo';

  @override
  String get muteConfirmDesc => 'Bạn có chắc muốn tắt thông báo hội thoại này:';

  @override
  String get agree => 'Đồng ý';

  @override
  String get select => 'Chọn';

  @override
  String get noLinksShared => 'Chưa có Link được chia sẻ trong hội thoại này';

  @override
  String get noFilesShared => 'Chưa có File được chia sẻ trong hội thoại này';

  @override
  String get noMediaShared =>
      'Chưa có Ảnh/Video được chia sẻ trong hội thoại này';

  @override
  String get viewOriginalMessage => 'Xem tin nhắn gốc';

  @override
  String get downloadToDevice => 'Tải về máy';

  @override
  String get deleteForMeOnly => 'Xoá chỉ ở phía tôi';

  @override
  String get recallForEveryone => 'Xoá ở cả người nhận (Thu hồi)';

  @override
  String get toastLinkCopied => 'Đã chép liên kết';

  @override
  String get toastMessageHidden => 'Đã ẩn tin nhắn';

  @override
  String errHideFailed(Object error) {
    return 'Ẩn thất bại: $error';
  }

  @override
  String get toastRecallSuccess => 'Đã thu hồi tin nhắn';

  @override
  String errRecallFailed(Object error) {
    return 'Thu hồi thất bại: $error';
  }

  @override
  String featureUnderDevelopment(String feature) {
    return '$feature — tính năng đang phát triển';
  }

  @override
  String get filterBySender => 'Lọc theo người gửi';

  @override
  String get filterByDate => 'Lọc theo ngày gửi';

  @override
  String errorWithMessage(String message) {
    return 'Lỗi: $message';
  }

  @override
  String get noPhotosOrVideos => 'Chưa có ảnh hoặc video';

  @override
  String get noFiles => 'Chưa có File';

  @override
  String get noLinks => 'Chưa có Link';

  @override
  String dateGroupHeader(int day, int month) {
    return 'Ngày $day Tháng $month';
  }

  @override
  String get storageArchive => 'Kho lưu trữ';

  @override
  String get editNicknameTooltip => 'Đổi tên gợi nhớ';

  @override
  String get needFirstMessage =>
      'Hãy gửi tin nhắn đầu tiên để dùng tính năng này';

  @override
  String get toastEditNicknameComingSoon =>
      'Đổi tên gợi nhớ — tính năng đang phát triển';

  @override
  String get share => 'Chia sẻ';

  @override
  String get viewProfile => 'Trang\ncá nhân';

  @override
  String get hrInfo => 'Thông tin nhân sự';

  @override
  String get hrInfoDesc => 'Xem phòng ban, mã nhân viên, chức danh';

  @override
  String get personalDrive => 'Tài liệu của tôi';

  @override
  String get personalDriveDesc => 'Lưu trữ tệp tin, tài liệu công việc';

  @override
  String get workCalendar => 'Lịch làm việc & Nhiệm vụ';

  @override
  String get workCalendarDesc => 'Quản lý lịch họp, tiến độ dự án';

  @override
  String get accountSecurity => 'Bảo mật tài khoản';

  @override
  String get accountSecurityDesc => 'Thiết lập mật khẩu, thiết bị truy cập';

  @override
  String get systemSettingsDesc => 'Ngôn ngữ, giao diện sáng/tối, phím tắt';

  @override
  String get personalDriveComingSoon =>
      'Tính năng lưu trữ tài liệu đang được phát triển';

  @override
  String get workCalendarComingSoon =>
      'Tính năng lịch làm việc đang được phát triển';

  @override
  String get accountSecurityComingSoon =>
      'Tính năng bảo mật tài khoản đang được phát triển';

  @override
  String get updateHrInfoComingSoon =>
      'Cập nhật thông tin nhân sự — sắp ra mắt';

  @override
  String get staffId => 'Mã nhân viên';

  @override
  String get department => 'Phòng ban';

  @override
  String get jobTitle => 'Chức danh';

  @override
  String get workEmail => 'Email công sở';

  @override
  String get deptBoardOfDirectors => 'Ban Giám đốc';

  @override
  String get deptSoftwareDev => 'Phòng Phát triển Phần mềm';

  @override
  String get titleCto => 'Giám đốc Công nghệ';

  @override
  String get titleSoftwareEngineer => 'Kỹ sư phần mềm';

  @override
  String get update => 'Cập nhật';

  @override
  String get logoutConfirm => 'Bạn có chắc chắn muốn đăng xuất không?';

  @override
  String get discover => 'Khám phá';

  @override
  String get diary => 'Nhật ký';

  @override
  String errorLoadingProfile(String error) {
    return 'Không tải được hồ sơ: $error';
  }

  @override
  String get loadingPersonalInfo => 'Đang tải thông tin cá nhân...';

  @override
  String get mockContactsSearchHint => 'Tìm đồng nghiệp, tin nhắn...';

  @override
  String get mockContactsFriendRequests => 'Lời mời kết bạn';

  @override
  String get mockContactsDeviceContacts => 'Danh bạ máy';

  @override
  String get mockContactsGroups => 'Nhóm';

  @override
  String get mockContactsOfficialAccount => 'Official Account';

  @override
  String get mockContactsFriendList => 'Danh sách đồng nghiệp';

  @override
  String mockContactsOnlineAgo(int minutes) {
    return 'Hoạt động $minutes phút trước';
  }

  @override
  String get mockContactsActiveNow => 'Đang hoạt động';

  @override
  String get mockDiscoverySearchHint => 'Khám phá tiện ích...';

  @override
  String get mockDiscoveryMiniApps => 'Mini Apps';

  @override
  String get mockDiscoveryMiniAppsDesc =>
      'Trải nghiệm hàng trăm dịch vụ tiện ích ngay trên ứng dụng mà không cần cài đặt thêm.';

  @override
  String get mockDiscoveryPopularServices => 'Dịch vụ phổ biến';

  @override
  String get mockDiscoveryWallet => 'Ví liên kết';

  @override
  String get mockDiscoveryEntertainment => 'Giải trí';

  @override
  String get mockDiscoveryGifts => 'Quà tặng';

  @override
  String get mockDiscoveryEducation => 'Học tập';

  @override
  String get mockDiscoveryFlightTickets => 'Vé máy bay';

  @override
  String get mockDiscoveryShopping => 'Mua sắm';

  @override
  String get mockDiscoveryPublicServices => 'Dịch vụ công';

  @override
  String get mockDiscoveryHealth => 'Sức khỏe';

  @override
  String get mockNewsfeedStatusHint => 'Hôm nay bạn thế nào?';

  @override
  String get mockNewsfeedOneHourAgo => '1 giờ trước';

  @override
  String get mockNewsfeedFiveHoursAgo => '5 giờ trước';

  @override
  String get mockNewsfeedPost1 =>
      'Chuyến du lịch hè thật tuyệt vời cùng mọi người! 🌊🏖️';

  @override
  String get mockNewsfeedPost2 =>
      'Hoàn thành xong dự án chat cực kỳ mượt mà. Cảm ơn mọi người đã đồng hành!';

  @override
  String get mockNewsfeedLike => 'Thích';

  @override
  String get mockNewsfeedComment => 'Bình luận';

  @override
  String comingSoonFeatureTitle(String name) {
    return 'Tính năng \"$name\"';
  }

  @override
  String get comingSoonFeatureDesc =>
      'Tính năng này đang được phát triển và chưa sẵn sàng sử dụng. Vui lòng quay lại sau!';

  @override
  String get comingSoonBackToMessages => 'Quay lại Tin nhắn';

  @override
  String errorPickImage(String error) {
    return 'Không mở được trình chọn ảnh: $error';
  }

  @override
  String get errorReadImage => 'Không đọc được ảnh';

  @override
  String get errorImageTooLarge => 'Ảnh tối đa 5 MB';

  @override
  String get toastAvatarUpdated => 'Đã cập nhật ảnh đại diện';

  @override
  String errorUploadFailed(String error) {
    return 'Tải lên thất bại: $error';
  }

  @override
  String get toastAvatarDeleted => 'Đã xoá ảnh đại diện';

  @override
  String errorDeleteFailed(String error) {
    return 'Xoá thất bại: $error';
  }

  @override
  String errorLoadPresetFailed(int statusCode) {
    return 'Không tải được ảnh mẫu: HTTP $statusCode';
  }

  @override
  String errorLoadPresetGeneric(String error) {
    return 'Lỗi khi tải ảnh mẫu: $error';
  }

  @override
  String get avatarPresetLibrary => 'Thư viện';

  @override
  String get currentAvatarTitle => 'Ảnh đại diện hiện tại';

  @override
  String get deleteAvatarBtn => 'Xoá ảnh';

  @override
  String get updateAvatarTitle => 'Cập nhật ảnh đại diện';

  @override
  String get avatarEmptyStateText => 'Bạn chưa cập nhật ảnh đại diện nào';

  @override
  String get deleteAvatarConfirmTitle => 'Xoá ảnh đại diện?';

  @override
  String get deleteAvatarConfirmMessage =>
      'Sau khi xoá, ảnh đại diện sẽ trở về chữ cái đầu của tên.';

  @override
  String get uploadFromComputer => 'Tải lên từ máy tính';

  @override
  String get changePassword => 'Đổi mật khẩu';

  @override
  String get oldPassword => 'Mật khẩu hiện tại';

  @override
  String get newPassword => 'Mật khẩu mới';

  @override
  String get confirmNewPassword => 'Xác nhận mật khẩu mới';

  @override
  String get changePasswordOtherDevicesNotice =>
      'Sau khi đổi, các thiết bị khác đang đăng nhập sẽ bị đăng xuất.';

  @override
  String get changePasswordSuccess => 'Đổi mật khẩu thành công!';

  @override
  String get passwordsDoNotMatch => 'Mật khẩu xác nhận không khớp';

  @override
  String get errOldPasswordIncorrect => 'Mật khẩu hiện tại không chính xác';

  @override
  String get changePasswordBtn => 'Cập nhật mật khẩu';

  @override
  String get errPasswordLengthShort =>
      'Mật khẩu mới phải dài từ 8 ký tự trở lên';

  @override
  String get meetingsTab => 'Lịch họp';

  @override
  String get tasksTab => 'Nhiệm vụ';

  @override
  String get noMeetings => 'Không có cuộc họp nào sắp diễn ra';

  @override
  String get noTasks => 'Không có nhiệm vụ nào cần làm';

  @override
  String get createMeeting => 'Tạo cuộc họp';

  @override
  String get createTask => 'Tạo nhiệm vụ';

  @override
  String get taskTitle => 'Tiêu đề công việc';

  @override
  String get meetingTitle => 'Tiêu đề cuộc họp';

  @override
  String get meetingTime => 'Thời gian họp';

  @override
  String get meetingLocation => 'Địa điểm / Liên kết';

  @override
  String get assignee => 'Người thực hiện';

  @override
  String get dueDate => 'Hạn hoàn thành';

  @override
  String get description => 'Mô tả';

  @override
  String get accept => 'Tham gia';

  @override
  String get decline => 'Từ chối';

  @override
  String get statusAccepted => 'Đã tham gia';

  @override
  String get statusDeclined => 'Đã từ chối';

  @override
  String get statusPending => 'Chưa phản hồi';

  @override
  String get statusTodo => 'Cần làm';

  @override
  String get statusInProgress => 'Đang làm';

  @override
  String get statusDone => 'Đã xong';

  @override
  String get toastCreateSuccess => 'Tạo thành công!';

  @override
  String get toastUpdateSuccess => 'Cập nhật thành công!';

  @override
  String get overdue => 'Quá hạn';

  @override
  String get startTimeLabel => 'Bắt đầu';

  @override
  String get endTimeLabel => 'Kết thúc';

  @override
  String get yourTags => 'Thẻ của bạn';

  @override
  String get addTag => 'Thêm thẻ';

  @override
  String get addTagTitle => 'Thêm thẻ mới';

  @override
  String get editTagTitle => 'Sửa thẻ';

  @override
  String get tagNameLabel => 'Tên thẻ';

  @override
  String get tagNameHint => 'Nhập tên thẻ';

  @override
  String get tagColorLabel => 'Màu thẻ';

  @override
  String get tagConversations => 'Hội thoại đã gán';

  @override
  String get addConversationToTag => 'Thêm hội thoại';

  @override
  String get noConversationInTag => 'Chưa gán hội thoại nào';

  @override
  String get selectConversations => 'Chọn hội thoại';

  @override
  String get saveTag => 'Lưu thẻ';

  @override
  String get deleteTagTitle => 'Xoá thẻ phân loại?';

  @override
  String get tagDeleted => 'Đã xoá thẻ';

  @override
  String get tagSaveFailed => 'Không lưu được thẻ, thử lại sau';

  @override
  String get emptyTagList => 'Chưa có thẻ nào';

  @override
  String get doneLabel => 'Xong';

  @override
  String deleteTagBody(int count) {
    return '$count hội thoại sẽ bị bỏ phân loại. Thao tác này không hoàn tác được.';
  }

  @override
  String get pollEnterQuestion => 'Nhập câu hỏi bình chọn';

  @override
  String get pollNeedMinOptions => 'Cần ít nhất 2 phương án';

  @override
  String get pollCreateTitle => 'Tạo bình chọn';

  @override
  String get pollQuestionLabel => 'Câu hỏi bình chọn';

  @override
  String get pollOptionLabel => 'Phương án';

  @override
  String pollOptionPlaceholder(int number) {
    return 'Phương án $number';
  }

  @override
  String get pollDeleteOption => 'Xoá phương án';

  @override
  String get pollAddOption => 'Thêm phương án';

  @override
  String get pollAllowMultiple => 'Chọn nhiều phương án';

  @override
  String get pollAllowSingle => 'Chọn một phương án';

  @override
  String get pollDetailTitle => 'Chi tiết bình chọn';

  @override
  String get pollNoVotersYet => 'Chưa có ai bình chọn';

  @override
  String pollVoterCount(int count) {
    return '$count người đã bình chọn';
  }

  @override
  String pollVoterSelectionSummary(int voters, int selections) {
    return '$voters người đã bình chọn · $selections lượt chọn';
  }

  @override
  String get pollOptionsHeader => 'Tuỳ chọn bình chọn';

  @override
  String get pollViewVotes => 'Xem bình chọn';

  @override
  String get pollViewDetails => 'Xem chi tiết';

  @override
  String get pollUnpin => 'Bỏ ghim bình chọn';

  @override
  String get pollPin => 'Ghim bình chọn';

  @override
  String get pollShareToGroup => 'Chia sẻ vào nhóm';

  @override
  String get pollEnd => 'Kết thúc bình chọn';

  @override
  String get pollUserLeftGroup => 'Người dùng đã rời nhóm';

  @override
  String get pollQuickLike => 'Thả 👍 nhanh';

  @override
  String stickerLoadError(String error) {
    return 'Không tải được bộ sticker: $error';
  }

  @override
  String get stickerStoreComingSoon => 'Tính năng Kho sticker sẽ sớm ra mắt';

  @override
  String get stickerRecent => 'Sticker gần đây';

  @override
  String get stickerMinimize => 'Thu nhỏ';

  @override
  String get stickerExpand => 'Mở rộng';

  @override
  String get stickerSearchHint => 'Tìm kiếm sticker';

  @override
  String get stickerNoRecent => 'Chưa có sticker gần đây';

  @override
  String get stickerNoPacks => 'Chưa có bộ sticker nào';

  @override
  String get stickerPackEmpty => 'Bộ này chưa có sticker';

  @override
  String get stickerManage => 'Quản lý sticker';

  @override
  String get stickerManageComingSoon =>
      'Tính năng Quản lý sticker sẽ sớm ra mắt';

  @override
  String get stickerAdd => 'Thêm sticker';

  @override
  String get viewerNoPermission => 'Bạn không có quyền xem tài liệu này';

  @override
  String get viewerCannotPreview => 'Không xem nhanh được tài liệu này';

  @override
  String get viewerEmptyFile => '(tệp rỗng)';

  @override
  String viewerCsvRowsInfo(int current, int total) {
    return 'Hiển thị $current/$total dòng — tải về để xem đầy đủ';
  }

  @override
  String get videoCannotPlay => 'Không phát được video này';

  @override
  String unreadMessagesCount(int count) {
    return '$count tin nhắn chưa đọc';
  }

  @override
  String get unreadMessagesLabel => 'Tin nhắn chưa đọc';

  @override
  String userIsTyping(String who) {
    return '$who đang soạn tin...';
  }

  @override
  String usersAreTyping(int count) {
    return '$count người đang soạn tin...';
  }

  @override
  String reactionsTitle(int count) {
    return 'Biểu cảm ($count)';
  }

  @override
  String andMoreUsers(int count) {
    return 'và $count người khác';
  }

  @override
  String replyingTo(String name) {
    return 'Đang trả lời $name';
  }

  @override
  String get cancelReply => 'Huỷ trả lời';

  @override
  String get forwardTag => '[Đã chuyển tiếp]';

  @override
  String forwardSuccessCount(int count) {
    return 'Đã chuyển tiếp tới $count cuộc trò chuyện';
  }

  @override
  String forwardError(String error) {
    return 'Chuyển tiếp lỗi: $error';
  }

  @override
  String get forwardTitle => 'Chuyển tiếp tin nhắn';

  @override
  String forwardCountTitle(int count) {
    return 'Chuyển tiếp $count tin nhắn';
  }

  @override
  String get addNoteHint => 'Thêm lời nhắn...';

  @override
  String get forwardIncludeCaption => 'Đính kèm mô tả';

  @override
  String forwardImagesTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Chia sẻ $count hình ảnh',
      one: 'Chia sẻ hình ảnh',
    );
    return '$_temp0';
  }

  @override
  String get shareSystemTitle => 'Nhận chia sẻ từ hệ thống';

  @override
  String shareUploadingProgress(int current, int total) {
    return 'Đang tải lên tệp $current/$total...';
  }

  @override
  String get sharePreparing => 'Đang chuẩn bị...';

  @override
  String get shareFailedAll => 'Chia sẻ thất bại tới mọi người nhận';

  @override
  String shareSuccessCount(int count) {
    return 'Đã chia sẻ tới $count người nhận';
  }

  @override
  String get shareSearchRecipient => 'Tìm kiếm người nhận...';

  @override
  String searchNoResultsFor(String query) {
    return 'Không tìm thấy ai khớp với \"$query\"';
  }

  @override
  String get searchAllFileTypes => 'Tất cả loại file';

  @override
  String timeDaysAgo(int count) {
    return '$count ngày';
  }

  @override
  String licenseExpiredAlert(String deadline) {
    return 'Bản quyền hệ thống đã hết hạn. Hệ thống sẽ ngừng hoạt động sau $deadline nữa. Vui lòng liên hệ quản trị viên để gia hạn.';
  }

  @override
  String licenseWillExpireAlert(String remaining) {
    return 'Bản quyền hệ thống sẽ hết hạn $remaining. Vui lòng liên hệ quản trị viên để gia hạn.';
  }

  @override
  String get licenseSystemStopped => 'Hệ thống đã ngừng hoạt động';

  @override
  String get hideNotification => 'Ẩn thông báo';

  @override
  String get updateProfileSuccess => 'Cập nhật thông tin cá nhân thành công';

  @override
  String updateProfileFailed(String error) {
    return 'Cập nhật thất bại: $error';
  }

  @override
  String get updateProfileTitle => 'Cập nhật thông tin';

  @override
  String get displayNameRequired => 'Tên hiển thị *';

  @override
  String get displayNameEmptyError => 'Tên hiển thị không được để trống';

  @override
  String get sysNotifications => 'Thông báo hệ thống';

  @override
  String get sysNotificationsDesc => 'Nhận thông báo khi có tin nhắn gửi đến.';

  @override
  String get assigneeRequired => 'Vui lòng chọn người thực hiện';

  @override
  String get searchAssigneeHint => 'Tìm theo tên hoặc username...';

  @override
  String selectedAssignee(String name) {
    return 'Đã chọn: $name';
  }

  @override
  String get selectDueDate => 'Chọn hạn hoàn thành...';

  @override
  String dueDateLabel(String date) {
    return 'Hạn: $date';
  }

  @override
  String get meetingEndTimeAfterStart =>
      'Thời gian kết thúc phải sau thời gian bắt đầu';

  @override
  String get inviteParticipants => 'Mời thành viên tham gia';

  @override
  String get searchParticipantsHint => 'Tìm và thêm người tham gia...';

  @override
  String get meetingCreator => 'Người tạo cuộc họp';

  @override
  String get invalidFilePath => 'Đường dẫn tệp không hợp lệ';

  @override
  String get downloadingFile => 'Đang tải tệp xuống...';

  @override
  String downloadingFileNamed(String fileName) {
    return 'Đang tải $fileName';
  }

  @override
  String get downloadCancelled => 'Đã huỷ tải tệp';

  @override
  String downloadFileFailed(String error) {
    return 'Tải tệp xuống thất bại: $error';
  }

  @override
  String get fileSavedSuccess => 'Đã lưu tệp thành công';

  @override
  String get selectSaveDirectory => 'Chọn thư mục lưu tệp tin';

  @override
  String get saveFileDialogTitle => 'Lưu tệp về máy';

  @override
  String fileSavedTo(String fileName) {
    return 'Đã lưu $fileName';
  }

  @override
  String fileDownloadedToDownloads(String fileName) {
    return 'Đã tải xong $fileName — xem trong thư mục Tải xuống';
  }

  @override
  String fileDownloadedToFilesApp(String fileName) {
    return 'Đã tải xong $fileName — xem trong ứng dụng Tệp';
  }

  @override
  String get openContainingFolder => 'Mở thư mục';

  @override
  String get openFolderFailed => 'Không mở được thư mục chứa tệp';

  @override
  String get openAppTitle => 'Mở ViVi Chat';

  @override
  String get exit => 'Thoát';

  @override
  String get recalledMessage => 'Tin nhắn đã được thu hồi';

  @override
  String get groupBoard => 'Bảng tin nhóm';

  @override
  String get conversationBoard => 'Bảng tin hội thoại';

  @override
  String get reminderBoard => 'Nhắc hẹn';

  @override
  String get pinnedNotesPolls => 'Ghim, ghi chú, bình chọn';

  @override
  String get groupMembers => 'Thành viên nhóm';

  @override
  String get unmuteSuccess => 'Đã bỏ tắt thông báo';

  @override
  String get muteGroupSuccess => 'Đã tắt thông báo nhóm';

  @override
  String get adminOnlyAddMember =>
      'Chỉ quản trị viên mới có quyền thêm thành viên';

  @override
  String get leaveGroupConfirmTitle => 'Rời nhóm';

  @override
  String get leaveGroupConfirmMessage =>
      'Bạn có chắc muốn rời nhóm này? Bạn sẽ không nhận được tin mới từ nhóm sau khi rời.';

  @override
  String get leaveGroupSuccess => 'Đã rời nhóm';

  @override
  String leaveGroupFailed(String error) {
    return 'Rời nhóm thất bại: $error';
  }

  @override
  String get mutedStatus => 'Đang tắt';

  @override
  String get muteNotifications => 'Tắt thông báo';

  @override
  String get addMemberButton => 'Thêm\nthành viên';

  @override
  String get manageGroupButton => 'Quản lý\nnhóm';

  @override
  String get leaveGroupButton => 'Rời nhóm';

  @override
  String get renameGroupSuccess => 'Đã đổi tên nhóm';

  @override
  String renameGroupFailed(String error) {
    return 'Đổi tên thất bại: $error';
  }

  @override
  String get changeAlias => 'Đổi biệt danh';

  @override
  String createGroupWith(String name) {
    return 'Tạo nhóm với $name';
  }

  @override
  String get searchMessages => 'Tìm\ntin nhắn';

  @override
  String get changeBackground => 'Đổi\nhình nền';

  @override
  String get unmute => 'Bỏ tắt tiếng';

  @override
  String get mute => 'Tắt tiếng';

  @override
  String get createPollButton => 'Tạo bình chọn';

  @override
  String get createNoteButton => 'Tạo ghi chú';

  @override
  String get boardTabAll => 'Tất cả';

  @override
  String get boardTabPinned => 'Tin đã ghim';

  @override
  String get boardTabNote => 'Ghi chú';

  @override
  String get boardTabPoll => 'Bình chọn';

  @override
  String get boardEmptyAll => 'Chưa có nội dung nào trong bảng tin';

  @override
  String get boardEmptyPinned => 'Chưa có tin nhắn nào được ghim';

  @override
  String get boardEmptyNote => 'Chưa có ghi chú nào';

  @override
  String get boardEmptyPoll => 'Chưa có bình chọn nào';

  @override
  String get boardLoadFailed => 'Không tải được bảng tin';

  @override
  String get userHasLeft => 'Người dùng đã rời nhóm';

  @override
  String get pinnedMessageTag => 'Tin đã ghim';

  @override
  String get noteTag => 'Ghi chú';

  @override
  String get viewMessage => 'Xem tin nhắn';

  @override
  String get noteOptions => 'Tuỳ chọn ghi chú';

  @override
  String get editLabel => 'Sửa';

  @override
  String get pinNote => 'Ghim ghi chú';

  @override
  String get unpinNote => 'Bỏ ghim';

  @override
  String get deleteLabel => 'Xoá';

  @override
  String get editedLabel => 'đã chỉnh sửa';

  @override
  String get timeToday => 'Hôm nay';

  @override
  String get timeAt => 'lúc';

  @override
  String get photoTag => '[Hình ảnh]';

  @override
  String get videoTag => '[Video]';

  @override
  String get fileTag => '[Tệp đính kèm]';

  @override
  String get stickerTag => '[Nhãn dán]';

  @override
  String get locationTag => '[Vị trí]';

  @override
  String get messageTag => '[Tin nhắn]';

  @override
  String get createNew => 'Tạo mới';

  @override
  String get noTextsShared => 'Chưa có tin nhắn văn bản nào';

  @override
  String get noVoicesShared => 'Chưa có tin nhắn thoại nào';

  @override
  String get noRemindersShared => 'Chưa có nhắc hẹn nào trong hội thoại này';

  @override
  String noFilesCategoryMatch(String category) {
    return 'Không có tệp nào thuộc nhóm \"$category\"';
  }

  @override
  String get sessionNotSavedTitle => 'Không lưu được đăng nhập trên máy này';

  @override
  String get sessionNotSavedBody =>
      'Bạn vẫn dùng bình thường lúc này, nhưng khi đóng ứng dụng sẽ phải đăng nhập lại từ đầu. Nguyên nhân thường gặp: phần mềm diệt virus hoặc chính sách bảo mật của công ty không cho ứng dụng ghi tệp đăng nhập trên máy này.';

  @override
  String sessionNotSavedErrorCode(String code) {
    return 'Mã lỗi: $code';
  }

  @override
  String get sessionNotSavedLogHint =>
      'Gửi tệp nhật ký này cho bộ phận kỹ thuật:';

  @override
  String get sessionNotSavedCopyLog => 'Sao chép đường dẫn';

  @override
  String get sessionNotSavedCopied => 'Đã sao chép đường dẫn tệp nhật ký';

  @override
  String get sessionNotSavedDismiss => 'Đã hiểu';

  @override
  String get connectionBlameClient => 'Do mạng của bạn';

  @override
  String get connectionBlameServer => 'Do máy chủ';

  @override
  String get connectionBlameUndetermined => 'Chưa xác định được nguyên nhân';

  @override
  String get connectionDeviceOfflineTitle =>
      'Thiết bị của bạn đang không có mạng';

  @override
  String get connectionDeviceOfflineHint =>
      'Hãy bật Wi-Fi hoặc dữ liệu di động, rồi thử lại.';

  @override
  String get connectionNetworkBrokenTitle =>
      'Mạng của bạn không tới được máy chủ';

  @override
  String get connectionNetworkBrokenHint =>
      'Thiết bị có mạng nhưng không tìm được đường tới máy chủ. Hãy kiểm tra Wi-Fi, VPN hoặc DNS.';

  @override
  String get connectionServerUnavailableTitle => 'Máy chủ đang không phản hồi';

  @override
  String get connectionServerUnavailableHint =>
      'Mạng của bạn vẫn tốt — máy chủ mới là bên đang ngừng phục vụ. Vui lòng báo quản trị viên hệ thống.';

  @override
  String get connectionServerDegradedTitle => 'Máy chủ đang gặp sự cố';

  @override
  String get connectionServerDegradedHint =>
      'Máy chủ có trả lời nhưng một thành phần bên trong đang hỏng. Vui lòng báo quản trị viên hệ thống.';

  @override
  String get connectionRealtimeUnavailableTitle =>
      'Tin nhắn tức thời đang gián đoạn';

  @override
  String get connectionRealtimeUnavailableHint =>
      'Máy chủ vẫn tốt nhưng máy này không mở được kênh tin nhắn tức thời — thường do tường lửa hoặc proxy chặn. Tin nhắn mới có thể đến chậm.';

  @override
  String get connectionSlowLinkTitle => 'Mạng chậm hoặc chập chờn';

  @override
  String get connectionSlowLinkHint =>
      'Máy chủ vẫn trả lời được nhưng đường truyền tới máy này rất chậm hoặc hay đứt quãng. Tin nhắn có thể đến trễ. Thử đổi sang Wi-Fi khác hoặc di chuyển tới chỗ sóng tốt hơn.';

  @override
  String get connectionBlameLikelyNetwork => 'Nhiều khả năng do đường truyền';

  @override
  String get connectionUndeterminedTitle => 'Không kết nối được tới máy chủ';

  @override
  String get connectionUndeterminedHint =>
      'Yêu cầu gửi đi không có hồi đáp nên chưa thể khẳng định lỗi ở phía bạn hay phía máy chủ.';

  @override
  String get connectionDetailsTitle => 'Chi tiết kết nối';

  @override
  String get connectionCheckDevice => 'Mạng của thiết bị';

  @override
  String get connectionCheckServer => 'Máy chủ trả lời';

  @override
  String get connectionCheckDatabase => 'Cơ sở dữ liệu máy chủ';

  @override
  String get connectionCheckRealtime => 'Kênh tin nhắn tức thời';

  @override
  String get connectionCheckOk => 'Bình thường';

  @override
  String get connectionCheckFailed => 'Không đạt';

  @override
  String get connectionCheckUnknown => 'Chưa rõ';

  @override
  String get connectionRecheck => 'Kiểm tra lại';

  @override
  String get connectionChecking => 'Đang kiểm tra…';

  @override
  String get connectionTechnicalDetail => 'Chi tiết kỹ thuật';

  @override
  String connectionLastChecked(String time) {
    return 'Kiểm tra lúc $time';
  }

  @override
  String connectionHttpStatus(int status) {
    return 'Máy chủ trả mã HTTP $status';
  }

  @override
  String connectionLatency(int ms) {
    return 'Máy chủ trả lời sau $ms ms';
  }

  @override
  String get deviceFilePickerTitle => 'Gần đây';

  @override
  String get deviceFilePickerSearchHint => 'Tìm kiếm';

  @override
  String deviceFilePickerSend(int count) {
    return 'Gửi ($count)';
  }

  @override
  String get deviceFilePickerSelectAll => 'Chọn tất cả';

  @override
  String get deviceFilePickerDeselectAll => 'Bỏ chọn';

  @override
  String get deviceFilePickerBrowseMore => 'Duyệt thêm…';

  @override
  String get deviceFilePickerEmpty => 'Chưa có tệp nào';

  @override
  String get deviceFilePickerNoResults => 'Không tìm thấy tệp';

  @override
  String get deviceFilePickerLoadFailed => 'Không tải được danh sách tệp';

  @override
  String deviceFilePickerLimitReached(int max) {
    return 'Chỉ gửi tối đa $max tệp mỗi lần';
  }

  @override
  String get deviceFilePickerGridView => 'Dạng lưới';

  @override
  String get deviceFilePickerListView => 'Dạng danh sách';

  @override
  String get fileAccessExplainerTitle => 'Cho phép truy cập tệp';

  @override
  String get fileAccessExplainerBody =>
      'Để hiện các tệp gần đây trên máy và gửi nhanh, ứng dụng cần quyền \"Truy cập tất cả tệp\". Ứng dụng chỉ đọc nội dung những tệp bạn chọn gửi.';

  @override
  String get fileAccessExplainerAllow => 'Bật quyền';

  @override
  String get fileAccessExplainerUseSystemPicker => 'Dùng trình chọn của máy';

  @override
  String get fileAccessExplainerDontAskAgain => 'Không hỏi lại';

  @override
  String get errGeneric => 'Đã có lỗi xảy ra, vui lòng thử lại';

  @override
  String get errNetwork =>
      'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại';

  @override
  String get errTimeout => 'Máy chủ phản hồi quá lâu, vui lòng thử lại';

  @override
  String get errServer =>
      'Máy chủ đang bận hoặc gặp sự cố, vui lòng thử lại sau';

  @override
  String get errSessionExpired =>
      'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại';

  @override
  String get errForbidden => 'Bạn không có quyền thực hiện thao tác này';

  @override
  String get errNotFound => 'Nội dung không còn tồn tại';

  @override
  String get errPayloadTooLarge => 'Tệp vượt quá dung lượng cho phép';

  @override
  String get errTooManyRequests =>
      'Bạn thao tác quá nhanh, vui lòng thử lại sau ít phút';

  @override
  String get errWidgetFailed =>
      'Phần này chưa hiển thị được.\nHãy thử mở lại hoặc khởi động lại ứng dụng.';

  @override
  String get previewFile => '[Tài liệu]';

  @override
  String get previewAudio => '[Tin nhắn thoại]';

  @override
  String get previewSticker => '[Sticker]';

  @override
  String get previewContact => '[Danh thiếp]';

  @override
  String get previewPoll => '[Bình chọn]';

  @override
  String get previewAppointment => '[Lịch hẹn]';

  @override
  String get previewCall => '[Cuộc gọi]';

  @override
  String get previewMedia => '[Phương tiện]';

  @override
  String get storageKindImage => 'Ảnh';

  @override
  String get storageKindVideo => 'Video';

  @override
  String get storageKindFile => 'Tệp';

  @override
  String get adminFilterLocked => 'Đã khoá';

  @override
  String get callOngoingTitle => 'Đang trong cuộc gọi';

  @override
  String get callOngoingVideo => 'Cuộc gọi video đang diễn ra';

  @override
  String get callOngoingVoice => 'Cuộc gọi thoại đang diễn ra';

  @override
  String get callOngoingChannelName => 'Cuộc gọi đang diễn ra';

  @override
  String get callOngoingChannelDesc =>
      'Giữ cuộc gọi hoạt động khi màn hình tắt';

  @override
  String get callKindVideo => 'Cuộc gọi video';

  @override
  String get callKindVoice => 'Cuộc gọi thoại';

  @override
  String get incomingCall => 'Cuộc gọi đến';

  @override
  String get missedCall => 'Cuộc gọi nhỡ';

  @override
  String get answer => 'Nghe';

  @override
  String get notifChannelMessagesSilent => 'Tin nhắn (không âm thanh)';

  @override
  String get notifChannelMessagesDesc => 'Thông báo tin nhắn trò chuyện mới';

  @override
  String get notifChannelMessagesSilentDesc =>
      'Thông báo tin nhắn khi bạn đã tắt âm thanh trong Cài đặt';

  @override
  String get notifSenderAvatarAlt => 'Ảnh đại diện người gửi';

  @override
  String get newMessage => 'Tin nhắn mới';

  @override
  String get unnamedSource => 'Không tên';

  @override
  String downloadFailed(String error) {
    return 'Tải tệp xuống thất bại: $error';
  }

  @override
  String savedFileName(String name) {
    return 'Đã lưu $name';
  }

  @override
  String get cannotDownloadFile => 'Không tải được tệp';

  @override
  String get cannotLoadTextFile => 'Không tải được nội dung tệp văn bản';

  @override
  String get appointmentNotificationTitle => '⏰ Nhắc hẹn';

  @override
  String get unknownMember => 'Thành viên';

  @override
  String get mentionedPrefix => '[@Nhắc đến] ';

  @override
  String get newGroup => 'Nhóm mới';

  @override
  String get youWereAddedToGroup => 'Đã thêm bạn vào nhóm';

  @override
  String get callEnded => 'Cuộc gọi đã kết thúc';

  @override
  String get callNoAnswer => 'Không trả lời';

  @override
  String get groupCreated => 'Nhóm đã được tạo';

  @override
  String get outboxLegacyFailure => 'Tin nhắn chưa gửi được';

  @override
  String get outboxExpired => 'Không gửi được trong 24 giờ';

  @override
  String get sendFailedGeneric => 'Không gửi được tin nhắn';

  @override
  String get sendFailedLocalFileMissing =>
      'Không còn tệp trên máy — hãy chọn lại tệp';

  @override
  String get roomSettingsSaveFailed =>
      'Không lưu được cài đặt nhóm, vui lòng thử lại';

  @override
  String searchFailed(String error) {
    return 'Không tìm được: $error';
  }

  @override
  String get adminScreenTitle => 'Quản lý nhân viên';

  @override
  String get adminGrantAdmin => 'Cấp quyền quản trị';

  @override
  String get adminUnlockAccount => 'Mở khoá tài khoản';

  @override
  String get adminRevokeAdminTitle => 'Thu quyền quản trị?';

  @override
  String get adminRevoke => 'Thu quyền';

  @override
  String adminAccountCount(int count) {
    return '$count tài khoản';
  }

  @override
  String get adminSearchShortHint => 'Tìm nhân viên...';

  @override
  String get adminPaneDescription =>
      'Xem danh sách, chỉnh sửa thông tin, phân quyền hoặc khoá tài khoản nhân sự trong hệ thống chat.';

  @override
  String get adminSearchHint =>
      'Tìm kiếm nhân viên theo tên, tài khoản, phòng ban...';

  @override
  String adminLoadListFailed(String error) {
    return 'Lỗi tải danh sách: $error';
  }

  @override
  String get adminNoMatchingEmployees => 'Không tìm thấy nhân viên nào phù hợp';

  @override
  String get adminNoLockedAccounts => 'Chưa có tài khoản nào bị khoá';

  @override
  String get adminNoEmployees => 'Chưa có nhân viên nào';

  @override
  String get adminColAccount => 'TÀI KHOẢN / NHÂN VIÊN';

  @override
  String get adminColDepartment => 'PHÒNG BAN';

  @override
  String get adminColJobTitle => 'CHỨC DANH / VỊ TRÍ';

  @override
  String get adminColWorkEmail => 'EMAIL CÔNG VIỆC';

  @override
  String get adminColStatus => 'TRẠNG THÁI';

  @override
  String get adminColActions => 'THAO TÁC';

  @override
  String get adminEditInfo => 'Sửa thông tin';

  @override
  String get adminMoreActions => 'Thao tác khác';

  @override
  String get adminResetPassword => 'Đặt lại mật khẩu';

  @override
  String get adminRevokeAdmin => 'Thu quyền quản trị';

  @override
  String get adminLockAccount => 'Khoá tài khoản';

  @override
  String get adminResetPasswordTitle => 'Đặt lại mật khẩu?';

  @override
  String adminResetPasswordBody(String name, String username) {
    return 'Hệ thống sẽ sinh mật khẩu tạm cho \"$name\" (@$username) và hiện ra để bạn đọc lại cho họ.\n\nMật khẩu hiện tại của họ mất hiệu lực ngay, mọi thiết bị bị đăng xuất, và họ buộc phải đổi mật khẩu ở lần đăng nhập kế tiếp.';
  }

  @override
  String get adminResetPasswordFailed => 'Lỗi khi đặt lại mật khẩu';

  @override
  String get adminGrantAdminTitle => 'Cấp quyền quản trị?';

  @override
  String adminGrantAdminBody(String name, String username) {
    return '\"$name\" (@$username) sẽ quản lý được toàn bộ tài khoản nhân sự, gồm cả việc cấp quyền cho người khác.';
  }

  @override
  String adminRevokeAdminBody(String name, String username) {
    return '\"$name\" (@$username) sẽ mất quyền vào màn quản lý nhân viên ngay lập tức.';
  }

  @override
  String get adminGrant => 'Cấp quyền';

  @override
  String adminGrantedToast(String name) {
    return 'Đã cấp quyền quản trị cho \"$name\"';
  }

  @override
  String adminRevokedToast(String name) {
    return 'Đã thu quyền quản trị của \"$name\"';
  }

  @override
  String get adminChangeRoleFailed => 'Lỗi khi đổi quyền';

  @override
  String adminLockedToast(String name) {
    return 'Đã khoá tài khoản \"$name\"';
  }

  @override
  String get adminLockFailed => 'Lỗi khi khoá tài khoản';

  @override
  String get adminLockAccountTitle => 'Khoá tài khoản?';

  @override
  String adminLockAccountBody(String name, String username) {
    return 'Tài khoản \"$name\" (@$username) sẽ bị đăng xuất khỏi mọi thiết bị và không đăng nhập được nữa. Lịch sử tin nhắn giữ nguyên, và bạn mở khoá lại được bất cứ lúc nào.';
  }

  @override
  String get adminCheckingOwnedGroups =>
      'Đang kiểm tra nhóm họ đang làm trưởng…';

  @override
  String get adminCheckOwnedGroupsFailed =>
      'Không kiểm tra được họ đang làm trưởng nhóm nào. Vẫn khoá được, nhưng hệ thống sẽ tự chọn trưởng nhóm thay cho bạn.';

  @override
  String adminTransferOwnershipCount(int count) {
    return 'Chuyển quyền trưởng nhóm ($count nhóm)';
  }

  @override
  String get adminTransferOwnershipHint =>
      'Mở khoá sẽ KHÔNG trả lại quyền này. Chạm vào một nhóm để đổi người.';

  @override
  String adminStrandedRooms(int count, String names) {
    return '$count nhóm chỉ còn mình họ nên giữ nguyên trưởng nhóm: $names.';
  }

  @override
  String adminRoomSubtitle(int count, String names) {
    return '$count thành viên · $names';
  }

  @override
  String get adminNotChosen => 'Chưa chọn';

  @override
  String adminSuccessorLocked(String name) {
    return '$name · đang bị khoá';
  }

  @override
  String get adminChange => 'Đổi';

  @override
  String adminNewOwnerFor(String room) {
    return 'Trưởng nhóm mới cho \"$room\"';
  }

  @override
  String get adminSearchMember => 'Tìm thành viên';

  @override
  String get adminNoMatch => 'Không có ai khớp';

  @override
  String get adminCandidateLocked => 'Đang bị khoá — không thể làm trưởng nhóm';

  @override
  String get adminCreateUserSuccess => 'Tạo tài khoản nhân viên thành công';

  @override
  String get adminCreateUser => 'Thêm nhân viên mới';

  @override
  String get adminUsernameLabel => 'Tên đăng nhập (Username)';

  @override
  String get adminUsernameHelper =>
      'Nhập chữ thường không dấu, số, dấu gạch dưới';

  @override
  String get adminUsernameRequired => 'Vui lòng nhập tên đăng nhập';

  @override
  String get adminMin3Chars => 'Tối thiểu 3 ký tự';

  @override
  String get adminPasswordHint => 'Nhập tối thiểu 8 ký tự';

  @override
  String get adminPasswordRequired => 'Vui lòng nhập mật khẩu';

  @override
  String get adminMin8Chars => 'Tối thiểu 8 ký tự';

  @override
  String get adminDisplayNameLabel => 'Tên hiển thị (Display Name)';

  @override
  String get adminDisplayNameHint => 'Ví dụ: Nguyễn Văn A';

  @override
  String get adminDisplayNameRequired => 'Vui lòng nhập tên hiển thị';

  @override
  String get adminUpdateSuccess => 'Cập nhật thông tin thành công';

  @override
  String adminEditUserTitle(String username) {
    return 'Sửa thông tin: @$username';
  }

  @override
  String get adminDepartmentHint =>
      'Ví dụ: Kế toán, Nhân sự, Phát triển phần mềm';

  @override
  String get adminJobTitleLabel => 'Chức danh / Vị trí công việc';

  @override
  String get adminJobTitleHint => 'Ví dụ: Trưởng phòng, Lập trình viên Flutter';

  @override
  String get adminWorkEmailLabel => 'Email công việc';

  @override
  String get adminWorkEmailHint => 'Ví dụ: employee@company.com';

  @override
  String get adminInvalidEmail => 'Định dạng email không hợp lệ';

  @override
  String get adminResetPasswordOptional =>
      'Đặt lại mật khẩu (Để trống nếu giữ nguyên)';

  @override
  String get adminResetPasswordMin8 =>
      'Mật khẩu đặt lại phải tối thiểu 8 ký tự';

  @override
  String get saveChanges => 'Lưu thay đổi';

  @override
  String adminUnlockedToast(String name) {
    return 'Đã mở khoá tài khoản \"$name\"';
  }

  @override
  String get adminUnlockTitle => 'Mở khoá tài khoản?';

  @override
  String adminUnlockBody(String name, String username) {
    return '\"$name\" (@$username) sẽ đăng nhập lại được bằng mật khẩu cũ.';
  }

  @override
  String get adminNewPasswordOptional => 'Đặt mật khẩu mới (không bắt buộc)';

  @override
  String get adminNewPasswordMin8 => 'Mật khẩu mới phải tối thiểu 8 ký tự';

  @override
  String get adminUnlock => 'Mở khoá';

  @override
  String get adminPasswordResetDone => 'Đã đặt lại mật khẩu';

  @override
  String adminTempPasswordOf(String name, String username) {
    return 'Mật khẩu tạm của \"$name\" (@$username):';
  }

  @override
  String get copyAction => 'Sao chép';

  @override
  String get adminTempPasswordCopied => 'Đã sao chép mật khẩu tạm';

  @override
  String get adminTempPasswordNote =>
      'Mật khẩu này chỉ hiện một lần — đóng hộp thoại là không xem lại được, phải đặt lại lần nữa. Nhân viên sẽ buộc phải đổi mật khẩu ngay khi đăng nhập.';

  @override
  String get currentPasswordRequired => 'Vui lòng nhập mật khẩu hiện tại';

  @override
  String get sessionEndedPasswordChanged => 'Mật khẩu đã được thay đổi';

  @override
  String get sessionEndedPasswordReset => 'Mật khẩu đã được đặt lại';

  @override
  String get sessionEndedDeviceLimit => 'Đã đăng nhập trên thiết bị khác';

  @override
  String get sessionEndedGeneric => 'Phiên đăng nhập đã kết thúc';

  @override
  String get sessionEndedBackToLogin => 'Về màn đăng nhập';

  @override
  String get sessionEndedSignInAgain => 'Đăng nhập lại';

  @override
  String appUpdateAvailable(String version) {
    return 'Đã có bản mới $version';
  }

  @override
  String get appUpdateRequiredNote =>
      'Bản đang dùng đã hết hỗ trợ, vui lòng cập nhật để tiếp tục sử dụng.';

  @override
  String shareUploadingCount(int count) {
    return 'Đang tải lên $count tệp...';
  }

  @override
  String shareDeliveredPrefix(int count) {
    return 'Đã gửi tới $count người nhận. ';
  }

  @override
  String forwardCountMessages(int count) {
    return 'Chuyển tiếp $count tin nhắn';
  }

  @override
  String get appUpdateOptionalNote =>
      'Tải và cài đè bản mới, dữ liệu và phiên đăng nhập được giữ nguyên.';

  @override
  String get licenseWithinToday => 'trong hôm nay';

  @override
  String get passwordChangedSuccess => 'Đổi mật khẩu thành công';

  @override
  String get forcedChangeWrongCurrent =>
      'Mật khẩu hiện tại không đúng. Kiểm tra lại với quản trị viên.';

  @override
  String get forcedChangeTitle => 'Đổi mật khẩu để tiếp tục';

  @override
  String get forcedChangeBody =>
      'Mật khẩu hiện tại do quản trị viên cấp nên chỉ dùng được một lần. Hãy đặt mật khẩu riêng của bạn.';

  @override
  String get newPasswordRequired => 'Vui lòng nhập mật khẩu mới';

  @override
  String get retypeNewPassword => 'Nhập lại mật khẩu mới';

  @override
  String get retypePasswordMismatch => 'Mật khẩu nhập lại không khớp';

  @override
  String get forgotPasswordNotAvailable =>
      'Chức năng đặt lại mật khẩu đang được phát triển. Vui lòng liên hệ quản trị viên để được hỗ trợ.';

  @override
  String get forgotPasswordSubtitle =>
      'Nhập tên đăng nhập của bạn\nđể nhận hướng dẫn đặt lại mật khẩu';

  @override
  String get forgotPasswordTitle => 'Quên mật khẩu';

  @override
  String get usernameHint => 'Tên đăng nhập';

  @override
  String get sendRequest => 'Gửi yêu cầu';

  @override
  String get backToSignIn => 'Quay lại đăng nhập';

  @override
  String get accountLockedTitle => 'Tài khoản đã bị khoá';

  @override
  String sessionEndedAt(String time) {
    return 'Thời điểm: $time';
  }

  @override
  String appUpdateRequired(String version) {
    return 'Bắt buộc cập nhật — phiên bản $version';
  }

  @override
  String get appUpdateDownload => 'Tải bản mới';

  @override
  String get appUpdateLater => 'Để sau';

  @override
  String get appUpdateOpenFailed => 'Không mở được trang tải bản mới';

  @override
  String get noMatchingGroups => 'Không tìm thấy nhóm phù hợp';

  @override
  String memberCount(int count) {
    return '$count thành viên';
  }

  @override
  String daysShort(int count) {
    return '$count ngày';
  }

  @override
  String errorOccurredWith(String error) {
    return 'Đã có lỗi xảy ra: $error';
  }

  @override
  String get errorLabel => 'Lỗi';

  @override
  String get titleRequired => 'Vui lòng nhập tiêu đề';

  @override
  String get uploading => 'Đang tải lên...';

  @override
  String get compressingVideo => 'Đang nén video...';

  @override
  String shareFileMissing(String name) {
    return '$name (không còn trên máy)';
  }

  @override
  String shareFileTooLarge(String name, int maxMb) {
    return '$name (vượt ${maxMb}MB)';
  }

  @override
  String shareUploadFailed(String files) {
    return 'Chưa gửi — không tải lên được $files. Bấm Chia sẻ để thử lại.';
  }

  @override
  String shareDelivered(int count) {
    return 'Đã chia sẻ tới $count người nhận';
  }

  @override
  String get sending => 'Đang gửi...';

  @override
  String sharePartialFailure(String delivered, String names) {
    return '${delivered}Chưa gửi được tới $names. Bấm Chia sẻ để thử lại.';
  }

  @override
  String get recentTab => 'Gần đây';

  @override
  String get noGroups => 'Không có nhóm nào.';

  @override
  String noOneMatches(String query) {
    return 'Không tìm thấy ai khớp với \"$query\"';
  }

  @override
  String get noConversations => 'Không có cuộc trò chuyện nào.';

  @override
  String forwardedToCount(int count) {
    return 'Đã chuyển tiếp tới $count cuộc trò chuyện';
  }

  @override
  String get forwardFailed => 'Chuyển tiếp lỗi';

  @override
  String get searchHintDots => 'Tìm kiếm...';

  @override
  String get closeSearch => 'Đóng tìm kiếm';

  @override
  String get closeConversationInfo => 'Đóng thông tin hội thoại';

  @override
  String get groupInfo => 'Thông tin nhóm';

  @override
  String get callPermissionCameraMic =>
      'Cần cấp quyền camera/micro trong Cài đặt để gọi';

  @override
  String get callPermissionMic => 'Cần cấp quyền micro trong Cài đặt để gọi';

  @override
  String callFailedWith(String error) {
    return 'Không gọi được: $error';
  }

  @override
  String get showImageList => 'Hiện danh sách ảnh';

  @override
  String get hideImageList => 'Ẩn danh sách ảnh';

  @override
  String get bookmarkRemovedToast => 'Đã bỏ đánh dấu';

  @override
  String get bookmarkAddedToast => 'Đã đánh dấu tin nhắn';

  @override
  String get bookmarkMessage => 'Đánh dấu tin nhắn';

  @override
  String get bookmarkShort => 'Đánh dấu';

  @override
  String featureInDevelopment(String feature) {
    return '$feature — tính năng đang phát triển';
  }

  @override
  String featureRestrictedByOwner(String feature) {
    return '$feature — trưởng nhóm đã tắt quyền này với thành viên';
  }

  @override
  String get comingSoonShort => 'Sắp ra mắt';

  @override
  String get voiceCallTooltip => 'Gọi thoại';

  @override
  String get videoCallTooltip => 'Gọi video';

  @override
  String get callCalleeBusy => 'Máy bận — người nhận đang trong cuộc gọi khác';

  @override
  String get callCallerBusy => 'Bạn đang trong một cuộc gọi khác';

  @override
  String get callFull => 'Cuộc gọi đã đủ người';

  @override
  String get callFailed => 'Không gọi được';

  @override
  String get deletedForYouToast => 'Đã xoá ở phía bạn';

  @override
  String get deleteFailed => 'Xoá lỗi';

  @override
  String get recallImageConfirmBody =>
      'Cả hai phía sẽ không xem được ảnh này nữa. Reactions và pin gắn với tin sẽ tự bị gỡ.';

  @override
  String get recallFailed => 'Thu hồi lỗi';

  @override
  String get copyImage => 'Copy hình ảnh';

  @override
  String get cannotLoadVideo => 'Không thể tải video';

  @override
  String get copyLink => 'Chép liên kết';

  @override
  String get download => 'Tải xuống';

  @override
  String get zoomIn => 'Phóng to';

  @override
  String get zoomOut => 'Thu nhỏ';

  @override
  String get reactFailed => 'Thả cảm xúc lỗi';

  @override
  String get saveToDevice => 'Lưu về máy';

  @override
  String get maxAttachmentsReached => 'Chỉ được chọn tối đa 10 ảnh/file';

  @override
  String get micPermissionForVoice =>
      'Ứng dụng cần quyền micro để ghi âm tin nhắn thoại.';

  @override
  String messageTooLong(int max) {
    return 'Tin nhắn tối đa $max ký tự';
  }

  @override
  String get mentionAllName => 'Nhắc cả nhóm';

  @override
  String get mentionAllDesc => 'Gửi thông báo tới mọi người trong nhóm';

  @override
  String get mentionGifName => 'Tìm GIF';

  @override
  String get mentionGifDesc => 'Gửi ảnh động nhanh';

  @override
  String get mentionStickerName => 'Tìm sticker';

  @override
  String get mentionStickerDesc => 'Gửi sticker nhanh';

  @override
  String get location => 'Vị trí';

  @override
  String get document => 'Tài liệu';

  @override
  String get cancelRecording => 'Hủy ghi âm';

  @override
  String get recording => 'Đang ghi âm...';

  @override
  String get sendVoiceMessage => 'Gửi tin nhắn thoại';

  @override
  String get exitGifSearch => 'Thoát tìm GIF';

  @override
  String get messageCopied => 'Đã copy tin nhắn';

  @override
  String get bookmarkFailed => 'Đánh dấu lỗi';

  @override
  String get recallTooOld => 'Không thể thu hồi tin nhắn đã gửi quá 24 giờ';

  @override
  String get undoFailed => 'Hoàn tác lỗi';

  @override
  String get reply => 'Trả lời';

  @override
  String get saveToMyDocuments => 'Lưu vào My Documents';

  @override
  String get copyMessage => 'Copy tin nhắn';

  @override
  String get showInFolder => 'Hiển thị trong thư mục';

  @override
  String get selectMultipleMessages => 'Chọn nhiều tin nhắn';

  @override
  String get forwardShort => 'Chuyển tiếp';

  @override
  String get saveToStoreShort => 'Lưu kho';

  @override
  String get copyImageShort => 'Copy ảnh';

  @override
  String get selectMultipleShort => 'Chọn nhiều';

  @override
  String get detailsShort => 'Chi tiết';

  @override
  String get savedToMyDocuments => 'Đã lưu vào My Documents';

  @override
  String get saveToMyDocumentsFailed => 'Lưu vào My Documents thất bại';

  @override
  String get savedFileMissing => 'Tệp không còn ở nơi đã lưu — hãy tải lại';

  @override
  String get undo => 'Hoàn tác';

  @override
  String get recallMessageConfirmBody =>
      'Cả hai phía sẽ không xem được tin này nữa. Reactions và pin gắn với tin sẽ tự bị gỡ.';

  @override
  String get createAppointment => 'Tạo nhắc hẹn';

  @override
  String get turnedOff => 'Đã tắt';

  @override
  String stickerPacksLoadFailed(String error) {
    return 'Không tải được bộ sticker: $error';
  }

  @override
  String stickerLoadFailed(String error) {
    return 'Lỗi tải sticker: $error';
  }

  @override
  String appointmentWithOlder(int count) {
    return 'Nhắc hẹn (+$count nhắc hẹn khác)';
  }

  @override
  String get editAppointment => 'Sửa nhắc hẹn';

  @override
  String weekdayLong(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      '1': 'Thứ hai',
      '2': 'Thứ ba',
      '3': 'Thứ tư',
      '4': 'Thứ năm',
      '5': 'Thứ sáu',
      '6': 'Thứ bảy',
      'other': 'Chủ nhật',
    });
    return '$_temp0';
  }

  @override
  String weekdayShort(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      '1': 'T2',
      '2': 'T3',
      '3': 'T4',
      '4': 'T5',
      '5': 'T6',
      '6': 'T7',
      'other': 'CN',
    });
    return '$_temp0';
  }

  @override
  String monthLabel(String month) {
    return 'Tháng $month';
  }

  @override
  String monthYearLabel(String month, String year) {
    return 'Tháng $month, $year';
  }

  @override
  String appointmentWhen(String weekday, String date, String time) {
    return '$weekday $date lúc $time';
  }

  @override
  String get repeatDaily => 'Hàng ngày';

  @override
  String get repeatWeekly => 'Hàng tuần';

  @override
  String get repeatMonthly => 'Hàng tháng';

  @override
  String get repeatNone => 'Không lặp lại';

  @override
  String get repeatOnce => 'Một lần';

  @override
  String get remindEveryone => 'Nhắc tất cả mọi người';

  @override
  String remindSomePeople(int count) {
    return 'Nhắc riêng $count người';
  }

  @override
  String get appointmentCancelledStatus => 'Đã huỷ';

  @override
  String get appointmentRemindedStatus => 'Đã nhắc';

  @override
  String get appointmentUpcomingStatus => 'Sắp tới';

  @override
  String todayAt(String time) {
    return 'Hôm nay lúc $time';
  }

  @override
  String tomorrowAt(String time) {
    return 'Ngày mai lúc $time';
  }

  @override
  String dateAt(String date, String time) {
    return '$date lúc $time';
  }

  @override
  String get imageCopied => 'Đã copy hình ảnh';

  @override
  String get imageCopyFailed => 'Không copy được hình ảnh vào clipboard';

  @override
  String get gifDisabled => 'Tính năng GIF chưa được bật';

  @override
  String get gifLoadFailed => 'Không tải được GIF, thử lại nhé';

  @override
  String get noGifs => 'Chưa có GIF nào';

  @override
  String get noMatchingGifs => 'Không tìm thấy GIF phù hợp';

  @override
  String get gifImage => 'Ảnh GIF';

  @override
  String gifImageTitled(String title) {
    return 'Ảnh GIF $title';
  }

  @override
  String get gifKeywordSuggestions =>
      'hihi,buổi sáng,hello,oke,angry,cảm ơn,chúc mừng,khóc';

  @override
  String filePreviewTooLarge(int maxMb) {
    return 'File lớn (>${maxMb}MB) — hãy tải về để mở nhanh hơn';
  }

  @override
  String get previewAction => 'Xem trước';

  @override
  String get pollEnded => 'Đã kết thúc';

  @override
  String get pollChangeVote => 'Đổi lựa chọn';

  @override
  String pollVotersCount(int count) {
    return '$count người đã bình chọn';
  }

  @override
  String get pollSharedLabel => 'Bình chọn được chia sẻ';

  @override
  String get at9Tomorrow => '9:00 mai';

  @override
  String get createShort => 'Tạo';

  @override
  String get seenAction => 'Đã xem';

  @override
  String get cancelAppointment => 'Huỷ nhắc hẹn';

  @override
  String get appointmentDetails => 'Chi tiết nhắc hẹn';

  @override
  String get cancelAppointmentShort => 'Huỷ hẹn';

  @override
  String get appointmentContentRequired => 'Nhập nội dung nhắc hẹn';

  @override
  String get appointmentTimeRequired => 'Chọn thời gian nhắc';

  @override
  String get appointmentTimeInPast => 'Thời gian nhắc hẹn phải ở tương lai';

  @override
  String get appointmentContentLabel => 'Nhập nội dung';

  @override
  String get appointmentContentHint => 'Nhập nội dung hoặc dán link';

  @override
  String get chooseTime => 'Chọn thời gian';

  @override
  String get in15Minutes => '15 phút';

  @override
  String get in30Minutes => '30 phút';

  @override
  String get reminderDateTime => 'Ngày giờ nhắc';

  @override
  String get repeatLabel => 'Lặp lại';

  @override
  String get skip => 'Bỏ qua';

  @override
  String get timeNotChosen => 'Chưa chọn thời gian';

  @override
  String get reminderTime => 'Giờ nhắc';

  @override
  String get formatBold => 'Đậm';

  @override
  String get formatItalic => 'Nghiêng';

  @override
  String get formatStrike => 'Gạch ngang';

  @override
  String get addFriend => 'Thêm bạn';

  @override
  String get imageCopyFailedShort => 'Copy hình ảnh thất bại';

  @override
  String get documentNoPermission => 'Bạn không có quyền xem tài liệu này';

  @override
  String get documentPreviewFailed => 'Không xem nhanh được tài liệu này';

  @override
  String get gifByKlipy => 'GIF bởi KLIPY';

  @override
  String get searchGifHint => 'Tìm ảnh GIF';

  @override
  String get photoPermissionForSend =>
      'Ứng dụng cần quyền truy cập thư viện ảnh để gửi hình ảnh.';

  @override
  String get grantPermission => 'Cấp quyền';

  @override
  String get takePhoto => 'Chụp ảnh';

  @override
  String get photoLimitedAccessNotice =>
      'Bạn chỉ cho phép truy cập một số ảnh.';

  @override
  String get photoLimitedAccessManage => 'Quản lý';

  @override
  String get photoLimitedAccessSelectMore => 'Chọn thêm ảnh';

  @override
  String get photoLimitedAccessAllowAll => 'Cho phép truy cập tất cả ảnh';

  @override
  String selectedPhotosCount(int count) {
    return 'Đã chọn $count ảnh';
  }

  @override
  String sendWithCount(int count) {
    return 'Gửi ($count)';
  }

  @override
  String get fetchingLocation => 'Đang lấy vị trí hiện tại…';

  @override
  String get mentionKeyboardHint => 'Nhấn ↑, ↓ để chọn, Enter để dùng';

  @override
  String get forwardedLabel => 'Đã chuyển tiếp';

  @override
  String get sendFailedShort => 'Gửi lỗi';

  @override
  String get sentStatus => 'Đã gửi';

  @override
  String get sendFailedTapToRetry => 'Gửi lỗi. Nhấn để gửi lại.';

  @override
  String voicePlayFailed(String error) {
    return 'Không thể phát tin nhắn thoại: $error';
  }

  @override
  String get callBack => 'Gọi lại';

  @override
  String get thisIsYou => 'Đây là chính bạn';

  @override
  String get attachment => 'Tệp đính kèm';

  @override
  String get officePreviewProdOnly =>
      'Xem nhanh Office chỉ khả dụng trên bản production (không xem được ở local) — đang tải file về máy';

  @override
  String get sharedLocation => 'Vị trí đã chia sẻ';

  @override
  String get viewOnMap => 'Xem trên bản đồ';

  @override
  String get stickerUnavailable => 'Sticker không khả dụng';

  @override
  String get messageStatus => 'Trạng thái tin nhắn';

  @override
  String get noOneSeenYet => 'Chưa có ai xem tin này';

  @override
  String seenByCount(int count) {
    return 'Đã xem ($count)';
  }

  @override
  String get addReaction => 'Bày tỏ cảm xúc';

  @override
  String get sendFailedAction => 'Gửi thất bại';

  @override
  String openFailedWith(String error) {
    return 'Không mở được: $error';
  }

  @override
  String get documentViewerOpenFailed => 'Không mở được trình xem tài liệu';

  @override
  String get emojiSmileys => 'Cảm xúc';

  @override
  String get emojiAnimals => 'Động vật & Thiên nhiên';

  @override
  String get emojiFoods => 'Đồ ăn & Thức uống';

  @override
  String get emojiActivities => 'Hoạt động';

  @override
  String get emojiTravel => 'Du lịch & Địa điểm';

  @override
  String get emojiObjects => 'Đồ vật';

  @override
  String get emojiSymbols => 'Biểu tượng';

  @override
  String get emojiFlags => 'Cờ';

  @override
  String get unsentCancelSend => 'Huỷ gửi';

  @override
  String get unsentPending => 'Tin nhắn đang chờ gửi';

  @override
  String get chatSearchLoading => 'Đang tìm kiếm...';

  @override
  String chatSearchResultIndex(int index, int total) {
    return 'Kết quả $index / $total';
  }

  @override
  String get peerDeactivatedComposerReason =>
      'Tài khoản này đã bị khoá nên không nhận được tin nhắn mới';

  @override
  String get roomLockedComposerReason =>
      'Nhóm đang khoá, chỉ trưởng và phó nhóm gửi được tin nhắn';

  @override
  String get welcomeHintMessaging => 'Nhắn tin tức thì';

  @override
  String get welcomeHintCalls => 'Gọi thoại & video';

  @override
  String get welcomeHintDocuments => 'Chia sẻ tài liệu';

  @override
  String get unknownUser => 'Người dùng';

  @override
  String pollCreatedBy(String name, String when) {
    return 'Tạo bởi $name · $when';
  }

  @override
  String get pollNotInYourConversation =>
      'Bình chọn nằm trong hội thoại bạn không tham gia';

  @override
  String get groupDissolved => 'Nhóm đã được giải tán';

  @override
  String get removedFromGroup => 'Bạn đã bị xoá khỏi nhóm';

  @override
  String pollCreateFailed(String error) {
    return 'Tạo bình chọn thất bại: $error';
  }

  @override
  String pollVoteFailed(String error) {
    return 'Bình chọn thất bại: $error';
  }

  @override
  String get closePoll => 'Đóng bình chọn';

  @override
  String get closePollConfirm =>
      'Sau khi đóng, mọi người không thể bình chọn nữa.';

  @override
  String closePollFailed(String error) {
    return 'Đóng bình chọn thất bại: $error';
  }

  @override
  String get locationServiceOff => 'Hãy bật dịch vụ định vị (GPS) để chia sẻ';

  @override
  String get locationPermissionNeeded => 'Cần cấp quyền vị trí để chia sẻ';

  @override
  String get currentLocation => 'Vị trí hiện tại';

  @override
  String get locationUnavailable =>
      'Không xác định được vị trí, hãy thử lại ở nơi thoáng hơn';

  @override
  String locationFailed(String error) {
    return 'Không lấy được vị trí: $error';
  }

  @override
  String voiceSendFailed(String error) {
    return 'Gửi tin nhắn thoại thất bại: $error';
  }

  @override
  String appointmentCreateFailed(String error) {
    return 'Tạo nhắc hẹn thất bại: $error';
  }

  @override
  String get appointmentUpdated => 'Đã cập nhật nhắc hẹn';

  @override
  String appointmentUpdateFailed(String error) {
    return 'Cập nhật nhắc hẹn thất bại: $error';
  }

  @override
  String get cancelAppointmentConfirm =>
      'Bạn có chắc chắn muốn huỷ nhắc hẹn này không?';

  @override
  String get appointmentCancelled => 'Đã huỷ nhắc hẹn';

  @override
  String appointmentCancelFailed(String error) {
    return 'Huỷ nhắc hẹn thất bại: $error';
  }

  @override
  String get appointmentCannotForward => 'Không chuyển tiếp được nhắc hẹn';

  @override
  String deletedCountForYou(int count) {
    return 'Đã xoá $count tin nhắn ở phía bạn';
  }

  @override
  String undoFailedWith(String error) {
    return 'Hoàn tác lỗi: $error';
  }

  @override
  String deleteFailedWith(String error) {
    return 'Xoá lỗi: $error';
  }

  @override
  String gifSendFailed(String error) {
    return 'Không gửi được GIF: $error';
  }

  @override
  String noteCreateFailed(String error) {
    return 'Tạo ghi chú thất bại: $error';
  }

  @override
  String noteUnpinFailed(String error) {
    return 'Bỏ ghim ghi chú thất bại: $error';
  }

  @override
  String noteEditFailed(String error) {
    return 'Sửa ghi chú thất bại: $error';
  }

  @override
  String get dropFilesHere => 'Thả tệp tin tại đây để gửi';

  @override
  String get dropFilesHint => 'Hỗ trợ gửi hình ảnh và tài liệu tối đa 50MB';

  @override
  String get messageNoLongerInConversation =>
      'Tin nhắn này không còn trong cuộc trò chuyện của bạn';

  @override
  String get chatSearchPrompt => 'Tìm kiếm tin nhắn';

  @override
  String get welcomeTitle => 'Chào mừng đến với ViVi Chat';

  @override
  String get welcomeBody =>
      'Chọn một cuộc trò chuyện ở danh sách bên trái để bắt đầu, hoặc tìm kiếm đồng nghiệp bạn muốn nhắn tin.';

  @override
  String get resend => 'Gửi lại';

  @override
  String get contactSearchFailed => 'Không tìm được. Thử lại sau.';

  @override
  String get contactSearchHint => 'Tìm danh thiếp theo tên liên hệ';

  @override
  String get contactEmpty => 'Chưa có liên hệ nào — gõ tên để tìm người khác.';

  @override
  String contactNoMatch(String query) {
    return 'Không có ai khớp với \"$query\".';
  }

  @override
  String addMembersAddedAndPending(int added, int pending) {
    return 'Đã thêm $added thành viên, $pending người đang chờ trưởng/phó nhóm duyệt';
  }

  @override
  String addMembersAdded(int count) {
    return 'Đã thêm $count thành viên';
  }

  @override
  String get addMembersPendingOne =>
      'Đã gửi yêu cầu, chờ trưởng/phó nhóm duyệt';

  @override
  String addMembersPendingMany(int count) {
    return 'Đã gửi yêu cầu cho $count người, chờ trưởng/phó nhóm duyệt';
  }

  @override
  String addMembersSkipped(int count) {
    return '$count người không thể thêm vào nhóm';
  }

  @override
  String get adding => 'Đang thêm…';

  @override
  String get alreadyJoined => 'Đã tham gia';

  @override
  String get pendingApproval => 'Đang chờ duyệt';

  @override
  String membersWithCount(int count) {
    return 'Thành viên ($count)';
  }

  @override
  String promotedToAdmin(String name) {
    return 'Đã thăng cấp $name thành admin';
  }

  @override
  String demotedToMember(String name) {
    return 'Đã hạ $name thành thành viên';
  }

  @override
  String joinApproved(String name) {
    return 'Đã duyệt $name vào nhóm';
  }

  @override
  String joinRejected(String name) {
    return 'Đã từ chối $name';
  }

  @override
  String get approveFailed => 'Duyệt thất bại';

  @override
  String get rejectFailed => 'Từ chối thất bại';

  @override
  String joinRequestAddedBy(String name, String time) {
    return 'Do $name thêm · $time';
  }

  @override
  String joinRequestAccountLocked(String origin) {
    return '$origin · Tài khoản đã khoá';
  }

  @override
  String transferOwnershipConfirm(String name) {
    return 'Chuyển quyền trưởng nhóm cho $name? Bạn sẽ trở thành phó nhóm.';
  }

  @override
  String get thisMember => 'thành viên này';

  @override
  String get deputiesNoMembers => 'Nhóm chưa có thành viên nào để bổ nhiệm.';

  @override
  String deputiesNoMatch(String query) {
    return 'Không tìm thấy thành viên nào khớp \"$query\".';
  }

  @override
  String get welcomeChoose => 'Chọn ';

  @override
  String get welcomeReplyQuoted => '\"Trả lời\"';

  @override
  String get welcomeToQuote => ' để trích dẫn nội dung tin nhắn';

  @override
  String groupMaxMembers(int count) {
    return 'Nhóm tối đa $count thành viên';
  }

  @override
  String get groupAvatar => 'Ảnh đại diện nhóm';

  @override
  String get groupNoAvatar => 'Nhóm chưa có ảnh đại diện';

  @override
  String get groupAvatarDeleteTitle => 'Xoá ảnh đại diện nhóm?';

  @override
  String get groupAvatarDeleteBody => 'Nhóm sẽ trở về biểu tượng mặc định.';

  @override
  String get groupCreatedAvatarFailed =>
      'Đã tạo nhóm nhưng chưa đặt được ảnh đại diện. Bạn có thể thử lại trong phần Quản lý nhóm.';

  @override
  String get addMembersFailed => 'Thêm thành viên thất bại';

  @override
  String get noChatsYetSearchHint =>
      'Chưa có trò chuyện nào — gõ tên/@username để tìm đồng nghiệp.';

  @override
  String get changeRoleFailedAction => 'Đổi vai trò thất bại';

  @override
  String removeMemberConfirm(String name) {
    return 'Bạn có chắc muốn xoá $name khỏi nhóm?';
  }

  @override
  String memberRemoved(String name) {
    return 'Đã xoá $name khỏi nhóm';
  }

  @override
  String get removeFailedAction => 'Xoá thất bại';

  @override
  String get demoteToMember => 'Hạ thành thành viên';

  @override
  String get promoteToAdminLabel => 'Thăng cấp lên quản trị viên';

  @override
  String get administrator => 'Quản trị viên';

  @override
  String groupLoadFailed(String error) {
    return 'Không tải được nhóm: $error';
  }

  @override
  String groupNamedNoAvatar(String name) {
    return 'Nhóm \"$name\" chưa có ảnh đại diện';
  }

  @override
  String get groupAvatarDeleteBodyAll =>
      'Nhóm sẽ trở về biểu tượng mặc định cho mọi thành viên.';

  @override
  String get blockFromGroup => 'Chặn khỏi nhóm';

  @override
  String get blockedExplanation =>
      'Những người đã bị chặn không thể tham gia lại nhóm, trừ khi được trưởng, phó nhóm bỏ chặn hoặc thêm lại vào nhóm.';

  @override
  String get addToBlockList => 'Thêm vào danh sách chặn';

  @override
  String blockedListCount(int count) {
    return 'Danh sách bị chặn ($count)';
  }

  @override
  String get noMembersToBlock => 'Không có thành viên nào hợp lệ để chặn';

  @override
  String blockMemberConfirm(String name) {
    return 'Bạn có chắc chắn muốn chặn $name khỏi nhóm? Người này sẽ bị xoá khỏi nhóm và không thể tham gia lại cho đến khi được bỏ chặn.';
  }

  @override
  String get block => 'Chặn';

  @override
  String memberBlocked(String name) {
    return 'Đã chặn $name khỏi nhóm';
  }

  @override
  String get blockFailed => 'Chặn thất bại';

  @override
  String get unblockMember => 'Bỏ chặn thành viên';

  @override
  String unblockConfirm(String name) {
    return 'Bỏ chặn $name? Người này sẽ có thể được thêm lại vào nhóm.';
  }

  @override
  String get unblock => 'Bỏ chặn';

  @override
  String memberUnblocked(String name) {
    return 'Đã bỏ chặn $name';
  }

  @override
  String get unblockFailed => 'Bỏ chặn thất bại';

  @override
  String get searchMembers => 'Tìm kiếm thành viên';

  @override
  String get noMatchingMembers => 'Không tìm thấy thành viên phù hợp';

  @override
  String get blockMember => 'Chặn thành viên';

  @override
  String loadListFailed(String error) {
    return 'Tải danh sách thất bại: $error';
  }

  @override
  String get adjustDeputies => 'Điều chỉnh phó nhóm';

  @override
  String get renameGroup => 'Đổi tên nhóm';

  @override
  String get groupName => 'Tên nhóm';

  @override
  String joinRequestsPending(int count) {
    return '$count yêu cầu tham gia đang chờ duyệt';
  }

  @override
  String get reviewMembers => 'Duyệt thành viên';

  @override
  String pendingApprovalCount(int count) {
    return 'Đang chờ duyệt ($count)';
  }

  @override
  String get joinRequestAlreadyHandled => 'Yêu cầu này đã được xử lý';

  @override
  String get approve => 'Duyệt';

  @override
  String get noJoinRequests =>
      'Không có yêu cầu nào đang chờ duyệt.\nKhi thành viên thêm người vào nhóm, yêu cầu sẽ hiện ở đây.';

  @override
  String get ownerAndDeputies => 'Trưởng & phó nhóm';

  @override
  String deputiesCount(int count) {
    return 'Phó nhóm ($count)';
  }

  @override
  String get noDeputies => 'Nhóm chưa có phó nhóm nào.';

  @override
  String get transferOwnership => 'Chuyển quyền trưởng nhóm';

  @override
  String get transferOwnershipHint =>
      'Người được chọn sẽ thành trưởng nhóm. Bạn vẫn ở trong nhóm nhưng không lấy lại quyền này được nếu họ không trao lại.';

  @override
  String get transferShort => 'Chuyển quyền';

  @override
  String get ownershipTransferred => 'Đã chuyển quyền trưởng nhóm';

  @override
  String get transferFailed => 'Chuyển quyền thất bại';

  @override
  String get removeShort => 'Gỡ';

  @override
  String cannotLoadList(String error) {
    return 'Không tải được danh sách: $error';
  }

  @override
  String get manageGroup => 'Quản lý nhóm';

  @override
  String get deleteGroup => 'Xoá nhóm';

  @override
  String get allowMembersTo => 'Cho phép các thành viên trong nhóm:';

  @override
  String get permChangeNameAvatar => 'Thay đổi tên & ảnh đại diện của nhóm';

  @override
  String get permCreateNoteAppointment => 'Tạo mới ghi chú, nhắc hẹn';

  @override
  String get permCreatePoll => 'Tạo mới bình chọn';

  @override
  String get permSendMessages => 'Gửi tin nhắn';

  @override
  String get permRequireApproval => 'Chế độ phê duyệt thành viên mới';

  @override
  String get permHighlightAdmins => 'Đánh dấu tin nhắn từ trưởng/phó nhóm';

  @override
  String get permNewMembersReadHistory =>
      'Cho phép thành viên mới đọc tin nhắn gần nhất';

  @override
  String get permJoinLink => 'Cho phép dùng link tham gia nhóm';

  @override
  String get comingSoonBadge => 'Sắp có';

  @override
  String get changeGroupPhoto => 'Đổi ảnh nhóm';

  @override
  String get dissolveGroup => 'Giải tán nhóm';

  @override
  String get dissolveGroupConfirm =>
      'Mời tất cả mọi người rời nhóm và xóa tin nhắn? Nhóm đã giải tán sẽ KHÔNG THỂ khôi phục.';

  @override
  String get no => 'Không';

  @override
  String get groupDissolvedToast => 'Đã giải tán nhóm';

  @override
  String get transferAndLeaveConfirm =>
      'Quyền trưởng nhóm sẽ được chuyển cho thành viên đã chọn, sau đó bạn rời nhóm. Tiếp tục?';

  @override
  String get leaveGroupConfirm =>
      'Bạn có chắc muốn rời nhóm này? Bạn sẽ không nhận được tin mới từ nhóm sau khi rời.';

  @override
  String get leaveGroupFailedAction => 'Rời nhóm thất bại';

  @override
  String get chooseNewOwner => 'Chọn trưởng nhóm mới';

  @override
  String get transferBeforeLeaving =>
      'Bạn cần chuyển quyền trưởng nhóm cho thành viên khác trước khi rời nhóm.';

  @override
  String loadFailedWith(String error) {
    return 'Không tải được: $error';
  }

  @override
  String get noOneToTransferTo =>
      'Nhóm không còn ai để nhận quyền. Bạn cần dùng \"Giải tán nhóm\" thay vì rời.';

  @override
  String get continueAction => 'Tiếp tục';

  @override
  String get welcomeInvite => 'Mời thêm bạn';

  @override
  String get welcomeToGroup => ' vào nhóm ';

  @override
  String get welcomeType => 'Gõ ';

  @override
  String get welcomeTo => ' để ';

  @override
  String get welcomeMention => 'Nhắc đến và thu hút sự chú ý';

  @override
  String get welcomeOfColleagues => ' của đồng nghiệp trong nhóm';

  @override
  String get storeFullKeepFailed =>
      'Kho không còn chỗ — hãy dọn bớt rồi giữ lại mục này';

  @override
  String get keepFailed => 'Không giữ được mục này, thử lại sau';

  @override
  String get goToOriginalMessage => 'Về tin nhắn gốc';

  @override
  String get originalMessageGone => 'Tin nhắn gốc không còn';

  @override
  String get kindVoiceShort => 'Thoại';

  @override
  String get myDocumentsSubtitle => 'Lưu và đồng bộ dữ liệu giữa các thiết bị';

  @override
  String get tabLinks => 'Liên kết';

  @override
  String get tabTexts => 'Văn bản';

  @override
  String get storageFull =>
      'Kho đã đầy. Nội dung lưu mới sẽ tự xoá sau một thời gian — dọn bớt để giữ lại.';

  @override
  String get storageNearlyFull =>
      'Kho sắp đầy. Dọn bớt để nội dung mới vẫn được giữ dài hạn.';

  @override
  String get expiresToday => 'Hết hạn hôm nay';

  @override
  String daysLeft(int days) {
    return 'Còn $days ngày';
  }

  @override
  String get unpinShort => 'Gỡ ghim';

  @override
  String notePinToggleFailed(String action, String error) {
    return '$action ghi chú thất bại: $error';
  }

  @override
  String get pinVerb => 'Ghim';

  @override
  String get unpinVerb => 'Bỏ ghim';

  @override
  String createdByName(String name) {
    return 'Tạo bởi $name';
  }

  @override
  String noteCreatedBy(String name, String when) {
    return 'Tạo bởi $name - $when';
  }

  @override
  String get editedSuffix => ' · đã chỉnh sửa';

  @override
  String get saveNote => 'Lưu ghi chú';

  @override
  String get editNote => 'Sửa ghi chú';

  @override
  String get bgDefault => 'Mặc định';

  @override
  String get bgSoftBlue => 'Xanh lam dịu';

  @override
  String get bgFreshGreen => 'Lục tươi mát';

  @override
  String get bgDreamyPink => 'Hồng thơ mộng';

  @override
  String get bgWarmYellow => 'Vàng nắng ấm';

  @override
  String get bgMinimalGray => 'Xám tối giản';

  @override
  String get fileTypeAll => 'Loại tệp';

  @override
  String get fileTypeDocument => 'Văn bản';

  @override
  String get fileTypeSpreadsheet => 'Bảng tính';

  @override
  String get fileTypePresentation => 'Trình chiếu';

  @override
  String get fileTypeArchive => 'Nén';

  @override
  String get cleanUpStorage => 'Dọn dẹp kho';

  @override
  String get listLoadFailedPullToRetry =>
      'Không tải được danh sách. Kéo xuống để thử lại.';

  @override
  String get storageEmpty => 'Kho chưa có nội dung nào chiếm dung lượng.';

  @override
  String selectedItemsSize(int count, String size) {
    return 'Đã chọn $count mục · $size';
  }

  @override
  String get deleteFromStorageTitle => 'Xoá khỏi kho?';

  @override
  String deleteFromStorageBody(int count, String size) {
    return 'Xoá $count mục và giải phóng $size.\nNội dung đã xoá không khôi phục được.';
  }

  @override
  String freedSpace(String size) {
    return 'Đã giải phóng $size';
  }

  @override
  String get deleteUnsuccessful => 'Xoá không thành công, thử lại sau';

  @override
  String get movedToLongTerm => 'Đã chuyển sang lưu dài hạn';

  @override
  String get filePreviewUnavailable => 'Tệp không xem trước được';

  @override
  String get originalMessageUnavailable => 'Tin nhắn gốc không còn khả dụng';

  @override
  String get expiringSoon => 'Sắp hết hạn';

  @override
  String get keepLongTerm => 'Giữ dài hạn';

  @override
  String get openMyDocumentsFailed => 'Không mở được My Documents';

  @override
  String get myDocumentsIntroTitle => 'Không gian lưu trữ của riêng bạn';

  @override
  String get myDocumentsIntroBody =>
      'My Documents giúp bạn lưu ảnh, video, tệp, hoặc cất lại tin nhắn từ mọi cuộc trò chuyện. Ghim để mở nhanh ở lần sau.';

  @override
  String get myDocumentsPinned => 'Đã ghim My Documents';

  @override
  String get pinFailedAction => 'Ghim thất bại';

  @override
  String storageUsed(String used, String quota) {
    return 'Đã dùng $used / $quota';
  }

  @override
  String temporaryItemsWillExpire(int count) {
    return '$count mục lưu tạm sẽ tự xoá khi hết hạn';
  }

  @override
  String get cleanUp => 'Dọn dẹp';

  @override
  String temporaryItemsSummary(int count, String size) {
    return '$count mục đang lưu tạm · $size';
  }

  @override
  String get viewNote => 'Xem ghi chú';

  @override
  String get noteCreateFailedAction => 'Tạo ghi chú thất bại';

  @override
  String get noteEditFailedAction => 'Sửa ghi chú thất bại';

  @override
  String get deleteNoteTitle => 'Xoá ghi chú?';

  @override
  String get deleteNoteBody => 'Ghi chú sẽ bị xoá khỏi bảng tin của mọi người.';

  @override
  String get deleteNoteFailed => 'Xoá ghi chú thất bại';

  @override
  String get pollCreateFailedAction => 'Tạo bình chọn thất bại';

  @override
  String get pollVoteFailedAction => 'Bình chọn thất bại';

  @override
  String get unpinFailedAction => 'Gỡ ghim thất bại';

  @override
  String get endPollFailed => 'Kết thúc bình chọn thất bại';

  @override
  String get featureInDevelopmentPlain => 'Tính năng đang được phát triển';

  @override
  String get nicknameExplanation =>
      'Tên gợi nhớ giúp bạn nhận biết đồng nghiệp dễ dàng hơn, chỉ hiển thị với riêng bạn.';

  @override
  String get nicknameHint => 'Nhập tên gợi nhớ';

  @override
  String get nicknameUpdated => 'Đã cập nhật tên gợi nhớ';

  @override
  String get updateFailedAction => 'Cập nhật thất bại';

  @override
  String get contentLabel => 'Nội dung';

  @override
  String get noteContentHint => 'Nhập nội dung hoặc dán liên kết';

  @override
  String get pinConversationNote => 'Ghim ghi chú hội thoại';

  @override
  String get copyContent => 'Sao chép nội dung';

  @override
  String get noteCopied => 'Đã sao chép ghi chú';

  @override
  String get remindersLoadFailed => 'Không tải được danh sách nhắc hẹn';

  @override
  String get appointmentCreateFailedShort => 'Tạo nhắc hẹn thất bại';

  @override
  String get appointmentUpdateFailedShort => 'Cập nhật nhắc hẹn thất bại';

  @override
  String cancelNamedAppointment(String title) {
    return 'Huỷ nhắc hẹn \"$title\"?';
  }

  @override
  String get appointmentCancelFailedShort => 'Huỷ nhắc hẹn thất bại';

  @override
  String get pastSection => 'Đã qua';

  @override
  String get changeChatBackground => 'Thay đổi hình nền chat';

  @override
  String get backgroundFromPhotoApplied => 'Đã áp dụng hình nền từ ảnh';

  @override
  String backgroundApplied(String name) {
    return 'Đã áp dụng hình nền \"$name\"';
  }

  @override
  String get photoFromDevice => 'Ảnh từ thiết bị';

  @override
  String get filterByFileType => 'Lọc theo loại tệp';

  @override
  String get noResultsFound => 'Không tìm thấy kết quả nào';

  @override
  String get deleteFileFailed => 'Lỗi xóa tệp';

  @override
  String get actionsTooltip => 'Tác vụ';

  @override
  String gridColumnsChanged(int count) {
    return 'Đã đổi bố cục thành $count cột';
  }

  @override
  String get shareSuccess => 'Chia sẻ thành công!';

  @override
  String get shareFailedAction => 'Chia sẻ thất bại';

  @override
  String get allConversationsLoaded => 'Đã tải toàn bộ cuộc trò chuyện';

  @override
  String get createGroupInDevelopment => 'Tạo nhóm mới đang được phát triển';

  @override
  String get callRinging => 'Đang đổ chuông...';

  @override
  String get callConnecting => 'Đang kết nối...';

  @override
  String get callReconnecting => 'Đang kết nối lại...';

  @override
  String get youAreSharingScreen => 'Bạn đang chia sẻ màn hình';

  @override
  String someoneSharingScreen(String name) {
    return '$name đang chia sẻ màn hình';
  }

  @override
  String get mutedLabel => 'Đang tắt tiếng';

  @override
  String namesMuted(String names) {
    return '$names đang tắt tiếng';
  }

  @override
  String get incomingVideoCall => 'Cuộc gọi video đến...';

  @override
  String get incomingVoiceCall => 'Cuộc gọi thoại đến...';

  @override
  String get incomingGroupVideoCall => 'Cuộc gọi video đến (nhóm)...';

  @override
  String get incomingGroupVoiceCall => 'Cuộc gọi thoại đến (nhóm)...';

  @override
  String get unmuteMic => 'Bật tiếng';

  @override
  String get lowerHand => 'Hạ tay';

  @override
  String get raiseHand => 'Giơ tay';

  @override
  String get speakerView => 'Chế độ người nói';

  @override
  String get gridView => 'Chế độ lưới';

  @override
  String get stopSharing => 'Dừng chia sẻ';

  @override
  String get shareScreen => 'Chia sẻ màn hình';

  @override
  String get turnOffCamera => 'Tắt camera';

  @override
  String get turnOnCamera => 'Bật camera';

  @override
  String get screenShareFailedMac =>
      'Không chia sẻ được màn hình. Hãy mở System Settings › Privacy & Security › Screen Recording và cấp quyền cho ứng dụng, sau đó thử lại.';

  @override
  String get screenShareFailed =>
      'Không chia sẻ được màn hình. Vui lòng thử lại.';

  @override
  String get inviting => 'Đang mời…';

  @override
  String get inviteAction => 'Mời';

  @override
  String inviteCount(int count) {
    return 'Mời $count người';
  }

  @override
  String get speakerShort => 'Người nói';

  @override
  String get gridShort => 'Dạng lưới';

  @override
  String get yourScreen => 'Màn hình của bạn';

  @override
  String screenOf(String name) {
    return 'Màn hình · $name';
  }

  @override
  String get pollAlreadyOpen => 'Đang có một bình chọn mở, hãy đóng nó trước';

  @override
  String get pollCreateFailedShort => 'Không tạo được bình chọn';

  @override
  String get voteLockedOrClosed => 'Phiếu đã được chốt hoặc bình chọn đã đóng';

  @override
  String get voteSendFailed => 'Không gửi được phiếu';

  @override
  String get questionInvalid => 'Câu hỏi không hợp lệ';

  @override
  String get questionSendFailed => 'Không gửi được câu hỏi';

  @override
  String get participant => 'Người tham gia';

  @override
  String get answered => 'Đã trả lời';

  @override
  String entireScreen(String name) {
    return 'Toàn màn hình · $name';
  }

  @override
  String get callTitle => 'Cuộc gọi';

  @override
  String peopleInCall(int count) {
    return '$count người trong cuộc gọi';
  }

  @override
  String get waitingForOthers => 'Đang chờ người khác...';

  @override
  String get fullScreenIntentTitle => 'Bật hiển thị cuộc gọi đến';

  @override
  String get fullScreenIntentBody =>
      'Android chưa cho phép ứng dụng hiện màn hình cuộc gọi đến khi máy đang khoá. Nếu không bật, bạn chỉ thấy một thông báo nhỏ và dễ nhỡ cuộc gọi.\n\nTrong màn hình Cài đặt vừa mở, hãy bật \"Thông báo toàn màn hình\".';

  @override
  String get openSettings => 'Mở Cài đặt';

  @override
  String get micPermissionNeeded => 'Cần quyền micro';

  @override
  String get micPermissionForCall =>
      'Hãy cấp quyền micro cho ứng dụng trong Cài đặt để nghe cuộc gọi.';

  @override
  String get groupCall => 'Cuộc gọi nhóm';

  @override
  String get joinCallFailed => 'Không tham gia được cuộc gọi';

  @override
  String callOngoingWithCount(int count) {
    return 'Cuộc gọi đang diễn ra · $count người';
  }

  @override
  String get speakerphone => 'Loa ngoài';

  @override
  String get sendReaction => 'Thả cảm xúc';

  @override
  String get raisedHandsList => 'Danh sách giơ tay';

  @override
  String get addPeople => 'Thêm người';

  @override
  String get qaTitle => 'Hỏi – Đáp';

  @override
  String get cameraPermissionNeeded => 'Cần cấp quyền camera trong Cài đặt';

  @override
  String get switchCamera => 'Đổi camera';

  @override
  String get replaceSharerTitle => 'Thay thế người đang chia sẻ?';

  @override
  String get replaceSharerBody =>
      'Đang có người chia sẻ màn hình. Bắt đầu chia sẻ sẽ dừng phần trình bày của họ.';

  @override
  String get replace => 'Thay thế';

  @override
  String invitedToCall(int count) {
    return 'Đã mời $count người vào cuộc gọi';
  }

  @override
  String get inviteFailed => 'Mời thất bại';

  @override
  String get addPeopleToCall => 'Thêm người vào cuộc gọi';

  @override
  String get inviteSearchHint => 'Gõ tên hoặc @username để tìm người muốn mời.';

  @override
  String get reactionsLabel => 'Cảm xúc';

  @override
  String get handsRaised => 'Đang giơ tay';

  @override
  String get youAreSharingThisScreen => 'Bạn đang chia sẻ màn hình này';

  @override
  String get question => 'Câu hỏi';

  @override
  String optionNumber(int number) {
    return 'Phương án $number';
  }

  @override
  String get startPoll => 'Bắt đầu bình chọn';

  @override
  String get singleChoice => 'Một lựa chọn';

  @override
  String get multipleChoice => 'Nhiều lựa chọn';

  @override
  String get closePollFailedShort => 'Không đóng được bình chọn';

  @override
  String get closedLabel => 'Đã đóng';

  @override
  String get submitVote => 'Gửi phiếu';

  @override
  String get voteLocked => 'Bạn đã bỏ phiếu — phiếu đã được chốt';

  @override
  String get upvoteFailed => 'Không cập nhật được upvote';

  @override
  String get statusUpdateFailed => 'Không cập nhật được trạng thái';

  @override
  String qaWithCount(int count) {
    return 'Hỏi – Đáp ($count)';
  }

  @override
  String get noQuestions => 'Chưa có câu hỏi nào';

  @override
  String get askQuestionHint => 'Đặt câu hỏi...';

  @override
  String handsRaisedCount(int count) {
    return 'Đang giơ tay ($count)';
  }

  @override
  String get noRaisedHands => 'Chưa có ai giơ tay';

  @override
  String listSourcesFailed(String error) {
    return 'Không liệt kê được nguồn: $error';
  }

  @override
  String get noShareSources => 'Không có nguồn nào để chia sẻ';

  @override
  String get chooseWhatToShare => 'Chọn nội dung để chia sẻ';

  @override
  String get shareSourceHint =>
      'Chọn một Màn hình để chia sẻ toàn bộ (đổi tab/ứng dụng vẫn thấy). Chọn một Cửa sổ chỉ chia sẻ đúng ứng dụng đó.';

  @override
  String get personalStickerTab => 'Của tôi';

  @override
  String get personalStickerEmptyTitle => 'Chưa có sticker nào';

  @override
  String get personalStickerEmptyHint => 'Bấm + để tạo sticker từ ảnh của bạn';

  @override
  String get personalStickerCreate => 'Tạo sticker';

  @override
  String get personalStickerCreateAction => 'Tạo';

  @override
  String get personalStickerCropHint =>
      'Kéo khung hoặc các góc để chọn phần ảnh làm sticker';

  @override
  String get personalStickerProcessing => 'Đang tạo sticker…';

  @override
  String get personalStickerCreated => 'Đã thêm vào Sticker của tôi';

  @override
  String get personalStickerAlreadyExists => 'Sticker đã có trong bộ sưu tập';

  @override
  String get personalStickerSaveAsSticker => 'Lưu thành sticker';

  @override
  String get personalStickerDelete => 'Xoá khỏi Sticker của tôi';

  @override
  String get personalStickerDeleteConfirmTitle => 'Xoá sticker này?';

  @override
  String get personalStickerDeleteConfirmBody =>
      'Sticker sẽ biến mất khỏi bộ sưu tập của bạn. Các tin đã gửi vẫn hiển thị bình thường.';

  @override
  String get personalStickerDeleted => 'Đã xoá sticker';

  @override
  String get personalStickerDeleteFailed => 'Không xoá được sticker';

  @override
  String get personalStickerCreateFailed => 'Không tạo được sticker';

  @override
  String get personalStickerSaveFailed => 'Không lưu được sticker';

  @override
  String get personalStickerLoadFailed => 'Không tải được Sticker của tôi';

  @override
  String personalStickerCollectionFull(int max) {
    return 'Bộ sưu tập đã đủ $max sticker, hãy xoá bớt để thêm mới';
  }

  @override
  String personalStickerDailyLimit(int limit) {
    return 'Bạn đã dùng hết $limit lượt tạo sticker hôm nay, hãy thử lại vào ngày mai';
  }

  @override
  String get personalStickerFileTooLarge => 'Ảnh quá nặng để làm sticker';

  @override
  String get personalStickerUnsupportedFormat =>
      'Định dạng này chưa dùng được để làm sticker. Hãy chọn ảnh JPG, PNG hoặc WebP.';

  @override
  String get personalStickerInvalidImage =>
      'Ảnh bị lỗi nên không đọc được. Hãy thử ảnh khác.';

  @override
  String get personalStickerGifNotSupported =>
      'Sticker chỉ dùng ảnh tĩnh nên chưa nhận ảnh GIF. Hãy chọn ảnh JPG, PNG hoặc WebP.';

  @override
  String get personalStickerAnimatedNotice =>
      'Đây là ảnh động. Sticker chỉ lấy khung hình đầu tiên nên sẽ không chuyển động.';

  @override
  String get personalStickerImageTooLarge =>
      'Ảnh quá lớn, hãy chọn ảnh nhỏ hơn';

  @override
  String get personalStickerBadAspectRatio =>
      'Ảnh quá dài hoặc quá dẹt để làm sticker';

  @override
  String get personalStickerBusy =>
      'Máy chủ đang bận xử lý ảnh, vui lòng thử lại sau ít phút';

  @override
  String get personalStickerNotPersonal => 'Chỉ lưu được sticker cá nhân';

  @override
  String get personalStickerRemovedOnSend =>
      'Sticker này đã bị xoá khỏi bộ sưu tập';

  @override
  String get personalStickerNotOwned =>
      'Không thể gửi sticker cá nhân của người khác';

  @override
  String get privacyPolicy => 'Chính sách quyền riêng tư';

  @override
  String get privacyPolicyOpenFailed =>
      'Không mở được trang chính sách quyền riêng tư';

  @override
  String get formatUnderline => 'Gạch chân';

  @override
  String get formatCode => 'Code';

  @override
  String get formatFontSize => 'Cỡ chữ';

  @override
  String get formatTextColor => 'Màu chữ';

  @override
  String get formatClear => 'Xoá định dạng';

  @override
  String get formatBulletList => 'Danh sách gạch đầu dòng';

  @override
  String get formatNumberedList => 'Danh sách đánh số';

  @override
  String get formatIndent => 'Tăng thụt lề';

  @override
  String get formatOutdent => 'Giảm thụt lề';

  @override
  String get formatUndo => 'Hoàn tác';

  @override
  String get formatRedo => 'Làm lại';

  @override
  String get formatExpandComposer => 'Phóng to ô soạn';

  @override
  String get formatCollapseComposer => 'Thu nhỏ ô soạn';

  @override
  String get formatSizeSmall => 'Nhỏ';

  @override
  String get formatSizeNormal => 'Thường';

  @override
  String get formatSizeLarge => 'Lớn';

  @override
  String get formatSizeExtraLarge => 'Rất lớn';

  @override
  String get formatColorDefault => 'Mặc định';

  @override
  String get formatColorRed => 'Đỏ';

  @override
  String get formatColorOrange => 'Cam';

  @override
  String get formatColorYellow => 'Vàng';

  @override
  String get formatColorGreen => 'Xanh lá';

  @override
  String get formatColorBlue => 'Xanh dương';

  @override
  String get formatColorPurple => 'Tím';

  @override
  String formatHintWithShortcut(String shortcut) {
    return 'Nhấn $shortcut để định dạng tin nhắn';
  }

  @override
  String get formatTooLarge => 'Tin nhắn có quá nhiều định dạng';

  @override
  String get errLdapUnavailable =>
      'Không kết nối được máy chủ xác thực của công ty. Vui lòng thử lại sau.';

  @override
  String get errLdapAccessDenied =>
      'Tài khoản của bạn chưa được cấp quyền dùng ứng dụng. Vui lòng liên hệ quản trị viên.';

  @override
  String get errPasswordManagedByLdap =>
      'Mật khẩu tài khoản này do hệ thống của công ty quản lý. Vui lòng đổi mật khẩu ở đó.';

  @override
  String get authSourceLdapBadge => 'LDAP';

  @override
  String get auditLogTitle => 'Nhật ký hoạt động';

  @override
  String get auditLogDescription =>
      'Đăng nhập, đổi mật khẩu và thao tác quản trị. Giữ tối thiểu 12 tháng.';

  @override
  String get auditFilterAll => 'Tất cả sự kiện';

  @override
  String get auditEmpty => 'Chưa có sự kiện nào';

  @override
  String get auditLoadMore => 'Tải thêm';

  @override
  String get auditFailedBadge => 'Thất bại';

  @override
  String get auditActionLoginSucceeded => 'Đăng nhập';

  @override
  String get auditActionLoginFailed => 'Đăng nhập thất bại';

  @override
  String get auditActionPasswordChanged => 'Tự đổi mật khẩu';

  @override
  String get auditActionUserCreated => 'Tạo tài khoản';

  @override
  String get auditActionUserUpdated => 'Sửa thông tin tài khoản';

  @override
  String get auditActionUserPasswordReset => 'Đặt lại mật khẩu';

  @override
  String get auditActionUserRoleChanged => 'Đổi quyền';

  @override
  String get auditActionUserDeactivated => 'Khoá tài khoản';

  @override
  String get auditActionUserReactivated => 'Mở khoá tài khoản';

  @override
  String get twoFactorTitle => 'Xác thực 2 lớp';

  @override
  String get twoFactorDescription =>
      'Ngoài mật khẩu, mỗi lần đăng nhập cần thêm mã 6 số từ ứng dụng Google Authenticator hoặc Microsoft Authenticator trên điện thoại.';

  @override
  String get twoFactorStatusOn => 'Đang bật';

  @override
  String get twoFactorStatusOff => 'Đang tắt';

  @override
  String twoFactorRecoveryRemaining(int count) {
    return 'Còn $count mã dự phòng';
  }

  @override
  String get twoFactorEnable => 'Bật xác thực 2 lớp';

  @override
  String get twoFactorDisable => 'Tắt xác thực 2 lớp';

  @override
  String get twoFactorScanQr =>
      '1. Mở ứng dụng Authenticator và quét mã QR này';

  @override
  String get twoFactorManualKey =>
      'Không quét được? Nhập khoá này vào ứng dụng:';

  @override
  String get twoFactorEnterCode => '2. Nhập mã 6 số đang hiện trong ứng dụng';

  @override
  String get twoFactorCodeHint => 'Mã 6 số';

  @override
  String get twoFactorConfirm => 'Xác nhận';

  @override
  String get twoFactorRecoveryTitle => 'Lưu mã dự phòng';

  @override
  String get twoFactorRecoveryBody =>
      'Mỗi mã dùng được một lần khi bạn mất điện thoại. Hãy lưu ở nơi an toàn — đây là lần duy nhất các mã này được hiện.';

  @override
  String get twoFactorCopyCodes => 'Sao chép tất cả';

  @override
  String get twoFactorCodesCopied => 'Đã sao chép mã dự phòng';

  @override
  String get twoFactorDone => 'Tôi đã lưu xong';

  @override
  String get twoFactorDisableBody =>
      'Nhập mã 6 số hiện tại hoặc một mã dự phòng để tắt xác thực 2 lớp.';

  @override
  String get twoFactorLoginTitle => 'Nhập mã xác thực';

  @override
  String get twoFactorLoginBody =>
      'Mở ứng dụng Authenticator trên điện thoại và nhập mã 6 số. Mất điện thoại? Nhập một mã dự phòng.';

  @override
  String get twoFactorCodeOrRecoveryHint => 'Mã 6 số hoặc mã dự phòng';

  @override
  String get twoFactorForcedTitle => 'Công ty yêu cầu bật xác thực 2 lớp';

  @override
  String get twoFactorForcedBody =>
      'Bạn cần bật xác thực 2 lớp trước khi tiếp tục sử dụng ứng dụng.';

  @override
  String get twoFactorEnabledToast => 'Đã bật xác thực 2 lớp';

  @override
  String get twoFactorDisabledToast => 'Đã tắt xác thực 2 lớp';

  @override
  String get adminResetTwoFactor => 'Gỡ xác thực 2 lớp';

  @override
  String adminResetTwoFactorConfirm(String name) {
    return 'Gỡ xác thực 2 lớp của $name? Lần đăng nhập tới người này chỉ cần mật khẩu.';
  }

  @override
  String get adminResetTwoFactorDone => 'Đã gỡ xác thực 2 lớp';

  @override
  String get errInvalidTwoFactorCode =>
      'Mã xác thực không đúng hoặc đã được dùng.';

  @override
  String get errTwoFactorChallengeExpired =>
      'Quá thời gian nhập mã. Vui lòng đăng nhập lại.';

  @override
  String get errTwoFactorSetupRequired =>
      'Công ty yêu cầu bật xác thực 2 lớp trước khi tiếp tục.';

  @override
  String get auditActionTwoFactorEnabled => 'Bật xác thực 2 lớp';

  @override
  String get auditActionTwoFactorDisabled => 'Tắt xác thực 2 lớp';

  @override
  String get auditActionTwoFactorReset => 'Admin gỡ xác thực 2 lớp';

  @override
  String get auditActionTwoFactorRecoveryCodeUsed => 'Dùng mã dự phòng';

  @override
  String messageRetentionNotice(int days) {
    return 'Theo chính sách của công ty, tin nhắn và tệp cũ hơn $days ngày được tự động xoá vĩnh viễn.';
  }

  @override
  String get auditActionMessagesExpired => 'Tự xoá tin quá hạn giữ';

  @override
  String get adminExportUserData => 'Xuất dữ liệu';

  @override
  String get adminEraseUserData => 'Xoá dữ liệu cá nhân';

  @override
  String adminEraseUserDataBody(String name) {
    return 'Xoá vĩnh viễn hồ sơ của $name: tên, phòng ban, chức danh, email, ảnh đại diện, ảnh bìa và tên đăng nhập. Không hoàn tác được.';
  }

  @override
  String get adminEraseAlsoMessages =>
      'Xoá cả mọi tin nhắn và tệp người này đã gửi';

  @override
  String get adminEraseAlsoMessagesHint =>
      'Bỏ chọn để giữ lại tin nhắn làm hồ sơ công việc của nhóm (hiện tên \"Người dùng đã xoá\").';

  @override
  String get adminEraseConfirm => 'Xoá vĩnh viễn';

  @override
  String get adminEraseDone => 'Đã xoá dữ liệu cá nhân';

  @override
  String get auditActionUserDataExported => 'Xuất dữ liệu người dùng';

  @override
  String get auditActionUserDataErased => 'Xoá dữ liệu cá nhân';

  @override
  String draftImageCount(int count) {
    return '$count ảnh';
  }

  @override
  String draftFileCount(int count) {
    return '$count tệp';
  }

  @override
  String get draftRemoveAll => 'Xoá tất cả';

  @override
  String get draftAddImages => 'Thêm ảnh';
}
