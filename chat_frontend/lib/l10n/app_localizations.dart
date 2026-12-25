import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('vi'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In vi, this message translates to:
  /// **'ViVi Chat'**
  String get appTitle;

  /// No description provided for @settings.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt'**
  String get settings;

  /// No description provided for @settingsGeneral.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt chung'**
  String get settingsGeneral;

  /// No description provided for @settingsNotifications.
  ///
  /// In vi, this message translates to:
  /// **'Thông báo'**
  String get settingsNotifications;

  /// No description provided for @settingsShortcuts.
  ///
  /// In vi, this message translates to:
  /// **'Phím tắt'**
  String get settingsShortcuts;

  /// No description provided for @settingsAbout.
  ///
  /// In vi, this message translates to:
  /// **'Giới thiệu'**
  String get settingsAbout;

  /// No description provided for @languageDisplay.
  ///
  /// In vi, this message translates to:
  /// **'Ngôn ngữ hiển thị'**
  String get languageDisplay;

  /// No description provided for @close.
  ///
  /// In vi, this message translates to:
  /// **'Đóng'**
  String get close;

  /// No description provided for @startWithSystem.
  ///
  /// In vi, this message translates to:
  /// **'Khởi động cùng hệ thống'**
  String get startWithSystem;

  /// No description provided for @startWithSystemDesc.
  ///
  /// In vi, this message translates to:
  /// **'Tự động mở ứng dụng khi bật máy tính.'**
  String get startWithSystemDesc;

  /// No description provided for @languageVi.
  ///
  /// In vi, this message translates to:
  /// **'Tiếng Việt'**
  String get languageVi;

  /// No description provided for @languageEn.
  ///
  /// In vi, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @settingsMessages.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn'**
  String get settingsMessages;

  /// No description provided for @autoMentionOnReply.
  ///
  /// In vi, this message translates to:
  /// **'Tự động nhắc tên khi trả lời trong nhóm'**
  String get autoMentionOnReply;

  /// No description provided for @autoMentionOnReplyDesc.
  ///
  /// In vi, this message translates to:
  /// **'Tự chèn @tên người được trả lời vào ô soạn tin khi bạn trả lời tin nhắn trong nhóm.'**
  String get autoMentionOnReplyDesc;

  /// No description provided for @notificationConfig.
  ///
  /// In vi, this message translates to:
  /// **'Cấu hình thông báo'**
  String get notificationConfig;

  /// No description provided for @playNotificationSound.
  ///
  /// In vi, this message translates to:
  /// **'Phát âm thanh khi có tin nhắn mới'**
  String get playNotificationSound;

  /// No description provided for @playNotificationSoundDesc.
  ///
  /// In vi, this message translates to:
  /// **'Ứng dụng sẽ phát ra âm thanh chuông báo.'**
  String get playNotificationSoundDesc;

  /// No description provided for @desktopNotifications.
  ///
  /// In vi, this message translates to:
  /// **'Thông báo màn hình (Desktop Notifications)'**
  String get desktopNotifications;

  /// No description provided for @showDesktopNotifications.
  ///
  /// In vi, this message translates to:
  /// **'Hiển thị thông báo khi có tin nhắn'**
  String get showDesktopNotifications;

  /// No description provided for @showDesktopNotificationsDesc.
  ///
  /// In vi, this message translates to:
  /// **'Popup thông báo sẽ hiện góc màn hình.'**
  String get showDesktopNotificationsDesc;

  /// No description provided for @previewMessage.
  ///
  /// In vi, this message translates to:
  /// **'Xem trước nội dung tin nhắn'**
  String get previewMessage;

  /// No description provided for @previewMessageDesc.
  ///
  /// In vi, this message translates to:
  /// **'Hiện nội dung tin nhắn trong thông báo. Khi tắt, thông báo chỉ ghi \"Tin nhắn mới\".'**
  String get previewMessageDesc;

  /// No description provided for @shortcutList.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách phím tắt'**
  String get shortcutList;

  /// No description provided for @shortcutDesc.
  ///
  /// In vi, this message translates to:
  /// **'Sử dụng phím tắt giúp bạn nhắn tin nhanh hơn.'**
  String get shortcutDesc;

  /// No description provided for @shortcutSendMessage.
  ///
  /// In vi, this message translates to:
  /// **'Gửi tin nhắn'**
  String get shortcutSendMessage;

  /// No description provided for @shortcutNewLine.
  ///
  /// In vi, this message translates to:
  /// **'Xuống dòng'**
  String get shortcutNewLine;

  /// No description provided for @shortcutSearch.
  ///
  /// In vi, this message translates to:
  /// **'Tìm tin nhắn trong hội thoại đang mở'**
  String get shortcutSearch;

  /// No description provided for @shortcutClose.
  ///
  /// In vi, this message translates to:
  /// **'Đóng cửa sổ hiện tại'**
  String get shortcutClose;

  /// No description provided for @aboutAppTitle.
  ///
  /// In vi, this message translates to:
  /// **'ViVi Chat - Liên lạc nội bộ'**
  String get aboutAppTitle;

  /// No description provided for @aboutVersion.
  ///
  /// In vi, this message translates to:
  /// **'Phiên bản {version} (build {build})'**
  String aboutVersion(String version, String build);

  /// No description provided for @aboutDesc.
  ///
  /// In vi, this message translates to:
  /// **'Ứng dụng liên lạc và làm việc nội bộ doanh nghiệp. Mọi dữ liệu của bạn được bảo mật tuyệt đối.'**
  String get aboutDesc;

  /// No description provided for @aboutCopyright.
  ///
  /// In vi, this message translates to:
  /// **'© 2026 Nội bộ Công ty. All rights reserved.'**
  String get aboutCopyright;

  /// No description provided for @messages.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn'**
  String get messages;

  /// No description provided for @contacts.
  ///
  /// In vi, this message translates to:
  /// **'Danh bạ'**
  String get contacts;

  /// No description provided for @contactsComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Danh bạ — tính năng đang phát triển'**
  String get contactsComingSoon;

  /// No description provided for @importantMessages.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn quan trọng'**
  String get importantMessages;

  /// No description provided for @fileCabinet.
  ///
  /// In vi, this message translates to:
  /// **'Tủ tài liệu'**
  String get fileCabinet;

  /// No description provided for @fileCabinetComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Tủ tài liệu — tính năng đang phát triển'**
  String get fileCabinetComingSoon;

  /// No description provided for @work.
  ///
  /// In vi, this message translates to:
  /// **'Công việc'**
  String get work;

  /// No description provided for @workComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Công việc — tính năng đang phát triển'**
  String get workComingSoon;

  /// No description provided for @accountInfo.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin tài khoản'**
  String get accountInfo;

  /// No description provided for @myProfile.
  ///
  /// In vi, this message translates to:
  /// **'Hồ sơ của bạn'**
  String get myProfile;

  /// No description provided for @logout.
  ///
  /// In vi, this message translates to:
  /// **'Đăng xuất'**
  String get logout;

  /// No description provided for @unpin.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ ghim'**
  String get unpin;

  /// No description provided for @pin.
  ///
  /// In vi, this message translates to:
  /// **'Ghim hội thoại'**
  String get pin;

  /// No description provided for @moveToPriority.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển sang mục Ưu tiên'**
  String get moveToPriority;

  /// No description provided for @moveToOther.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển sang mục Khác'**
  String get moveToOther;

  /// No description provided for @assignedTagRemoved.
  ///
  /// In vi, this message translates to:
  /// **'Đã bỏ phân loại hội thoại'**
  String get assignedTagRemoved;

  /// No description provided for @assignedTagAdded.
  ///
  /// In vi, this message translates to:
  /// **'Đã phân loại hội thoại vào nhóm: {tag}'**
  String assignedTagAdded(String tag);

  /// No description provided for @manageTags.
  ///
  /// In vi, this message translates to:
  /// **'Quản lý thẻ phân loại'**
  String get manageTags;

  /// No description provided for @classify.
  ///
  /// In vi, this message translates to:
  /// **'Phân loại'**
  String get classify;

  /// No description provided for @markAsRead.
  ///
  /// In vi, this message translates to:
  /// **'Đánh dấu đã đọc'**
  String get markAsRead;

  /// No description provided for @markAsUnread.
  ///
  /// In vi, this message translates to:
  /// **'Đánh dấu chưa đọc'**
  String get markAsUnread;

  /// No description provided for @conversationOptions.
  ///
  /// In vi, this message translates to:
  /// **'Tùy chọn'**
  String get conversationOptions;

  /// No description provided for @swipeActionMore.
  ///
  /// In vi, this message translates to:
  /// **'Thêm'**
  String get swipeActionMore;

  /// No description provided for @swipeActionDelete.
  ///
  /// In vi, this message translates to:
  /// **'Xóa'**
  String get swipeActionDelete;

  /// No description provided for @swipeActionRead.
  ///
  /// In vi, this message translates to:
  /// **'Đã đọc'**
  String get swipeActionRead;

  /// No description provided for @swipeActionUnread.
  ///
  /// In vi, this message translates to:
  /// **'Chưa đọc'**
  String get swipeActionUnread;

  /// No description provided for @inviteToGroup.
  ///
  /// In vi, this message translates to:
  /// **'Thêm vào nhóm'**
  String get inviteToGroup;

  /// No description provided for @muteConversation.
  ///
  /// In vi, this message translates to:
  /// **'Tắt thông báo'**
  String get muteConversation;

  /// No description provided for @unmuteConversation.
  ///
  /// In vi, this message translates to:
  /// **'Bật thông báo'**
  String get unmuteConversation;

  /// No description provided for @deleteHistory.
  ///
  /// In vi, this message translates to:
  /// **'Xóa lịch sử trò chuyện'**
  String get deleteHistory;

  /// No description provided for @deleteHistoryConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Xóa lịch sử trò chuyện?'**
  String get deleteHistoryConfirm;

  /// No description provided for @cannotUndo.
  ///
  /// In vi, this message translates to:
  /// **'Hành động này không thể hoàn tác.'**
  String get cannotUndo;

  /// No description provided for @delete.
  ///
  /// In vi, this message translates to:
  /// **'Xóa'**
  String get delete;

  /// No description provided for @cancel.
  ///
  /// In vi, this message translates to:
  /// **'Hủy'**
  String get cancel;

  /// No description provided for @toastMuteEnabled.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt thông báo hội thoại'**
  String get toastMuteEnabled;

  /// No description provided for @toastMuteDisabled.
  ///
  /// In vi, this message translates to:
  /// **'Đã bật thông báo hội thoại'**
  String get toastMuteDisabled;

  /// No description provided for @loginSubTitle.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập tài khoản ViViChat\nđể kết nối và trao đổi công việc cùng đồng nghiệp'**
  String get loginSubTitle;

  /// No description provided for @loginWithPassword.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập với mật khẩu'**
  String get loginWithPassword;

  /// No description provided for @username.
  ///
  /// In vi, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @password.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu'**
  String get password;

  /// No description provided for @noAccountRegisterNow.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tài khoản? Đăng ký ngay'**
  String get noAccountRegisterNow;

  /// No description provided for @registerSubTitle.
  ///
  /// In vi, this message translates to:
  /// **'Đăng ký tài khoản ViViChat\nđể kết nối và trao đổi công việc cùng đồng nghiệp'**
  String get registerSubTitle;

  /// No description provided for @register.
  ///
  /// In vi, this message translates to:
  /// **'Đăng ký'**
  String get register;

  /// No description provided for @usernameRegisterHint.
  ///
  /// In vi, this message translates to:
  /// **'Username (3-32, chữ/số/_)'**
  String get usernameRegisterHint;

  /// No description provided for @passwordRegisterHint.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu (tối thiểu 8 ký tự)'**
  String get passwordRegisterHint;

  /// No description provided for @displayNameHint.
  ///
  /// In vi, this message translates to:
  /// **'Tên hiển thị'**
  String get displayNameHint;

  /// No description provided for @createAccount.
  ///
  /// In vi, this message translates to:
  /// **'Tạo tài khoản'**
  String get createAccount;

  /// No description provided for @alreadyHaveAccount.
  ///
  /// In vi, this message translates to:
  /// **'Đã có tài khoản? Đăng nhập ngay'**
  String get alreadyHaveAccount;

  /// No description provided for @errInvalidCredentials.
  ///
  /// In vi, this message translates to:
  /// **'Sai username hoặc password'**
  String get errInvalidCredentials;

  /// No description provided for @errUsernameLength.
  ///
  /// In vi, this message translates to:
  /// **'Username phải dài 3-32 ký tự'**
  String get errUsernameLength;

  /// No description provided for @errUsernameFormat.
  ///
  /// In vi, this message translates to:
  /// **'Username chỉ gồm chữ, số, dấu gạch dưới'**
  String get errUsernameFormat;

  /// No description provided for @errPasswordLength.
  ///
  /// In vi, this message translates to:
  /// **'Password phải đủ 8 ký tự trở lên'**
  String get errPasswordLength;

  /// No description provided for @emptyOtherConversations.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có hội thoại trong mục Khác'**
  String get emptyOtherConversations;

  /// No description provided for @emptyConversations.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có cuộc trò chuyện'**
  String get emptyConversations;

  /// No description provided for @addConversation.
  ///
  /// In vi, this message translates to:
  /// **'Thêm cuộc trò chuyện'**
  String get addConversation;

  /// No description provided for @errLoadConversations.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được danh sách: {error}'**
  String errLoadConversations(Object error);

  /// No description provided for @retry.
  ///
  /// In vi, this message translates to:
  /// **'Thử lại'**
  String get retry;

  /// No description provided for @search.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm'**
  String get search;

  /// No description provided for @createGroup.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhóm'**
  String get createGroup;

  /// No description provided for @tabPriority.
  ///
  /// In vi, this message translates to:
  /// **'Ưu tiên'**
  String get tabPriority;

  /// No description provided for @tabOther.
  ///
  /// In vi, this message translates to:
  /// **'Khác'**
  String get tabOther;

  /// No description provided for @unread.
  ///
  /// In vi, this message translates to:
  /// **'Chưa đọc'**
  String get unread;

  /// No description provided for @filtering.
  ///
  /// In vi, this message translates to:
  /// **'Đang lọc'**
  String get filtering;

  /// No description provided for @byStatus.
  ///
  /// In vi, this message translates to:
  /// **'Theo trạng thái'**
  String get byStatus;

  /// No description provided for @all.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả'**
  String get all;

  /// No description provided for @byTags.
  ///
  /// In vi, this message translates to:
  /// **'Theo thẻ phân loại'**
  String get byTags;

  /// No description provided for @options.
  ///
  /// In vi, this message translates to:
  /// **'Tuỳ chọn'**
  String get options;

  /// No description provided for @confirm.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận'**
  String get confirm;

  /// No description provided for @confirmMarkAllAsRead.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc chắn muốn đánh dấu đã đọc cho tất cả cuộc trò chuyện?'**
  String get confirmMarkAllAsRead;

  /// No description provided for @cancelCaps.
  ///
  /// In vi, this message translates to:
  /// **'HỦY'**
  String get cancelCaps;

  /// No description provided for @markAllAsReadCaps.
  ///
  /// In vi, this message translates to:
  /// **'ĐÁNH DẤU ĐÃ ĐỌC'**
  String get markAllAsReadCaps;

  /// No description provided for @featureComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'{label} — tính năng đang phát triển'**
  String featureComingSoon(String label);

  /// No description provided for @hideConversation.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn cuộc trò chuyện'**
  String get hideConversation;

  /// No description provided for @hideConversationDesc.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mã PIN 4 chữ số để ẩn cuộc trò chuyện này:'**
  String get hideConversationDesc;

  /// No description provided for @setupPinTitle.
  ///
  /// In vi, this message translates to:
  /// **'Đặt mã PIN 4 số'**
  String get setupPinTitle;

  /// No description provided for @setupPinDesc.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mã PIN 4 chữ số để bảo vệ các cuộc trò chuyện bị ẩn:'**
  String get setupPinDesc;

  /// No description provided for @confirmPinTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận mã PIN'**
  String get confirmPinTitle;

  /// No description provided for @confirmPinDesc.
  ///
  /// In vi, this message translates to:
  /// **'Nhập lại mã PIN 4 chữ số để xác nhận:'**
  String get confirmPinDesc;

  /// No description provided for @enterPinToUnlock.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mã PIN để mở cuộc trò chuyện bị ẩn:'**
  String get enterPinToUnlock;

  /// No description provided for @pinMismatchError.
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN không trùng khớp. Vui lòng thử lại!'**
  String get pinMismatchError;

  /// No description provided for @incorrectPinError.
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN không đúng. Vui lòng thử lại!'**
  String get incorrectPinError;

  /// No description provided for @unhideConversation.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ ẩn cuộc trò chuyện'**
  String get unhideConversation;

  /// No description provided for @unhideConversationDesc.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc chắn muốn hiển thị lại cuộc trò chuyện này trong danh sách tin nhắn?'**
  String get unhideConversationDesc;

  /// No description provided for @toastUnhideSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã hiện lại cuộc trò chuyện'**
  String get toastUnhideSuccess;

  /// No description provided for @hiddenConversationsSection.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc trò chuyện bị ẩn'**
  String get hiddenConversationsSection;

  /// No description provided for @enterPin.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mã PIN'**
  String get enterPin;

  /// No description provided for @hide.
  ///
  /// In vi, this message translates to:
  /// **'ẨN'**
  String get hide;

  /// No description provided for @deleteConversation.
  ///
  /// In vi, this message translates to:
  /// **'Xóa cuộc trò chuyện'**
  String get deleteConversation;

  /// No description provided for @deleteConversationDesc.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc chắn muốn xóa cuộc trò chuyện này? Toàn bộ lịch sử tin nhắn sẽ bị xóa và không thể khôi phục.'**
  String get deleteConversationDesc;

  /// No description provided for @reportViolation.
  ///
  /// In vi, this message translates to:
  /// **'Báo cáo vi phạm'**
  String get reportViolation;

  /// No description provided for @reportViolationDesc.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc chắn muốn báo cáo tài khoản/nhóm này vì hành vi vi phạm điều khoản dịch vụ của hệ thống?'**
  String get reportViolationDesc;

  /// No description provided for @report.
  ///
  /// In vi, this message translates to:
  /// **'BÁO CÁO'**
  String get report;

  /// No description provided for @reportViolationSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Cảm ơn bạn đã báo cáo. Chúng tôi sẽ xem xét trong thời gian sớm nhất.'**
  String get reportViolationSuccess;

  /// No description provided for @toastMute1h.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt thông báo trong 1 giờ'**
  String get toastMute1h;

  /// No description provided for @toastMute4h.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt thông báo trong 4 giờ'**
  String get toastMute4h;

  /// No description provided for @toastMute8h.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt thông báo trong 8 giờ'**
  String get toastMute8h;

  /// No description provided for @toastMuteForever.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt thông báo vĩnh viễn'**
  String get toastMuteForever;

  /// No description provided for @mute1h.
  ///
  /// In vi, this message translates to:
  /// **'Trong 1 giờ'**
  String get mute1h;

  /// No description provided for @mute4h.
  ///
  /// In vi, this message translates to:
  /// **'Trong 4 giờ'**
  String get mute4h;

  /// No description provided for @mute8h.
  ///
  /// In vi, this message translates to:
  /// **'Trong 8 giờ'**
  String get mute8h;

  /// No description provided for @muteForever.
  ///
  /// In vi, this message translates to:
  /// **'Cho đến khi được mở lại'**
  String get muteForever;

  /// No description provided for @toastMuteOff.
  ///
  /// In vi, this message translates to:
  /// **'Đã bật thông báo hội thoại'**
  String get toastMuteOff;

  /// No description provided for @toastMuteOn.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt thông báo hội thoại'**
  String get toastMuteOn;

  /// No description provided for @toastHideSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã ẩn trò chuyện'**
  String get toastHideSuccess;

  /// No description provided for @toastDeleteSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã xóa cuộc trò chuyện'**
  String get toastDeleteSuccess;

  /// No description provided for @toastAutoDeleteOff.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt tự động xóa tin nhắn'**
  String get toastAutoDeleteOff;

  /// No description provided for @toastAutoDelete1d.
  ///
  /// In vi, this message translates to:
  /// **'Đã thiết lập tin nhắn tự xóa sau 1 ngày'**
  String get toastAutoDelete1d;

  /// No description provided for @toastAutoDelete7d.
  ///
  /// In vi, this message translates to:
  /// **'Đã thiết lập tin nhắn tự xóa sau 7 ngày'**
  String get toastAutoDelete7d;

  /// No description provided for @toastAutoDelete30d.
  ///
  /// In vi, this message translates to:
  /// **'Đã thiết lập tin nhắn tự xóa sau 30 ngày'**
  String get toastAutoDelete30d;

  /// No description provided for @noAutoDelete.
  ///
  /// In vi, this message translates to:
  /// **'Không tự xóa'**
  String get noAutoDelete;

  /// No description provided for @autoDelete1d.
  ///
  /// In vi, this message translates to:
  /// **'Tự xóa sau 1 ngày'**
  String get autoDelete1d;

  /// No description provided for @autoDelete7d.
  ///
  /// In vi, this message translates to:
  /// **'Tự xóa sau 7 ngày'**
  String get autoDelete7d;

  /// No description provided for @autoDelete30d.
  ///
  /// In vi, this message translates to:
  /// **'Tự xóa sau 30 ngày'**
  String get autoDelete30d;

  /// No description provided for @autoDeleteMessages.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn tự xóa'**
  String get autoDeleteMessages;

  /// No description provided for @deleteConversationMenu.
  ///
  /// In vi, this message translates to:
  /// **'Xóa hội thoại'**
  String get deleteConversationMenu;

  /// No description provided for @clearChatHistoryMenu.
  ///
  /// In vi, this message translates to:
  /// **'Xóa lịch sử trò chuyện'**
  String get clearChatHistoryMenu;

  /// No description provided for @clearChatHistoryTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xóa lịch sử trò chuyện'**
  String get clearChatHistoryTitle;

  /// No description provided for @clearChatHistoryDesc.
  ///
  /// In vi, this message translates to:
  /// **'Toàn bộ tin nhắn trong cuộc trò chuyện này sẽ bị xóa chỉ ở phía bạn. Đối phương vẫn giữ nguyên tin nhắn. Bạn có chắc chắn?'**
  String get clearChatHistoryDesc;

  /// No description provided for @clearChatHistoryConfirm.
  ///
  /// In vi, this message translates to:
  /// **'XÓA LỊCH SỬ'**
  String get clearChatHistoryConfirm;

  /// No description provided for @toastClearHistorySuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã xóa lịch sử trò chuyện'**
  String get toastClearHistorySuccess;

  /// No description provided for @clearChatHistoryFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không thể xóa lịch sử trò chuyện'**
  String get clearChatHistoryFailed;

  /// No description provided for @reportViolationMenu.
  ///
  /// In vi, this message translates to:
  /// **'Báo xấu'**
  String get reportViolationMenu;

  /// No description provided for @groupChat.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm chat'**
  String get groupChat;

  /// No description provided for @youWithColon.
  ///
  /// In vi, this message translates to:
  /// **'Bạn: {text}'**
  String youWithColon(String text);

  /// No description provided for @you.
  ///
  /// In vi, this message translates to:
  /// **'Bạn'**
  String get you;

  /// No description provided for @muteNotification.
  ///
  /// In vi, this message translates to:
  /// **'Tắt thông báo'**
  String get muteNotification;

  /// No description provided for @unmuteNotification.
  ///
  /// In vi, this message translates to:
  /// **'Bật thông báo'**
  String get unmuteNotification;

  /// No description provided for @strangerLabel.
  ///
  /// In vi, this message translates to:
  /// **'người dùng'**
  String get strangerLabel;

  /// No description provided for @importantMessagesTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn quan trọng'**
  String get importantMessagesTitle;

  /// No description provided for @toastLoadBookmarksError.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi tải bookmark: {error}'**
  String toastLoadBookmarksError(Object error);

  /// No description provided for @messageRecalled.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn đã thu hồi'**
  String get messageRecalled;

  /// No description provided for @emptyLabel.
  ///
  /// In vi, this message translates to:
  /// **'(rỗng)'**
  String get emptyLabel;

  /// No description provided for @today.
  ///
  /// In vi, this message translates to:
  /// **'Hôm nay'**
  String get today;

  /// No description provided for @yesterday.
  ///
  /// In vi, this message translates to:
  /// **'Hôm qua'**
  String get yesterday;

  /// No description provided for @noImportantMessages.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tin nhắn quan trọng nào.\nGiữ một tin và chọn \"Đánh dấu tin nhắn\" để lưu lại.'**
  String get noImportantMessages;

  /// No description provided for @bookmarksSidebarTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tin đánh dấu'**
  String get bookmarksSidebarTitle;

  /// No description provided for @removeBookmark.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ đánh dấu'**
  String get removeBookmark;

  /// No description provided for @toastRemoveBookmarkError.
  ///
  /// In vi, this message translates to:
  /// **'Không bỏ đánh dấu được: {error}'**
  String toastRemoveBookmarkError(Object error);

  /// No description provided for @addConversationTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Thêm cuộc trò chuyện'**
  String get addConversationTooltip;

  /// No description provided for @exitSelectionMode.
  ///
  /// In vi, this message translates to:
  /// **'Thoát chế độ chọn'**
  String get exitSelectionMode;

  /// No description provided for @selectedMessagesCount.
  ///
  /// In vi, this message translates to:
  /// **'Đã chọn {count} tin nhắn'**
  String selectedMessagesCount(int count);

  /// No description provided for @copySelected.
  ///
  /// In vi, this message translates to:
  /// **'Copy các tin đã chọn'**
  String get copySelected;

  /// No description provided for @copiedMessagesCount.
  ///
  /// In vi, this message translates to:
  /// **'Đã copy {count} tin nhắn'**
  String copiedMessagesCount(int count);

  /// No description provided for @shareSelected.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ các tin đã chọn'**
  String get shareSelected;

  /// No description provided for @recallSelected.
  ///
  /// In vi, this message translates to:
  /// **'Thu hồi các tin đã chọn'**
  String get recallSelected;

  /// No description provided for @recalledMessagesCount.
  ///
  /// In vi, this message translates to:
  /// **'Đã thu hồi {count} tin nhắn'**
  String recalledMessagesCount(int count);

  /// No description provided for @recallSelectedConfirmAction.
  ///
  /// In vi, this message translates to:
  /// **'Thu hồi'**
  String get recallSelectedConfirmAction;

  /// No description provided for @recallSelectedConfirmTitle.
  ///
  /// In vi, this message translates to:
  /// **'Thu hồi tin nhắn?'**
  String get recallSelectedConfirmTitle;

  /// No description provided for @recallSelectedConfirmBody.
  ///
  /// In vi, this message translates to:
  /// **'{count} tin nhắn sẽ được thu hồi với mọi người trong cuộc trò chuyện. Không thể hoàn tác.'**
  String recallSelectedConfirmBody(int count);

  /// No description provided for @deleteForYou.
  ///
  /// In vi, this message translates to:
  /// **'Xoá ở phía bạn'**
  String get deleteForYou;

  /// No description provided for @inviteToGroupTitle.
  ///
  /// In vi, this message translates to:
  /// **'Mời tham gia nhóm'**
  String get inviteToGroupTitle;

  /// No description provided for @searchGroupHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm nhóm theo tên'**
  String get searchGroupHint;

  /// No description provided for @noMatchingGroup.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy nhóm phù hợp'**
  String get noMatchingGroup;

  /// No description provided for @inviteSentTo.
  ///
  /// In vi, this message translates to:
  /// **'Đã gửi lời mời tham gia nhóm đến {name}'**
  String inviteSentTo(String name);

  /// No description provided for @adminPermissionRequired.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ quản trị viên mới có quyền thêm thành viên'**
  String get adminPermissionRequired;

  /// No description provided for @inviteToGroupError.
  ///
  /// In vi, this message translates to:
  /// **'Không thể mời vào nhóm: {error}'**
  String inviteToGroupError(String error);

  /// No description provided for @addedToGroupSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã thêm vào {successCount} nhóm, thất bại {failCount} nhóm (yêu cầu quyền Admin)'**
  String addedToGroupSuccess(int successCount, int failCount);

  /// No description provided for @invite.
  ///
  /// In vi, this message translates to:
  /// **'Mới'**
  String get invite;

  /// No description provided for @chatsTab.
  ///
  /// In vi, this message translates to:
  /// **'Trò chuyện'**
  String get chatsTab;

  /// No description provided for @groupsTab.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm'**
  String get groupsTab;

  /// No description provided for @errLoadMoreHistory.
  ///
  /// In vi, this message translates to:
  /// **'Không tải thêm được lịch sử: {error}'**
  String errLoadMoreHistory(Object error);

  /// No description provided for @errMessageNotFound.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy tin nhắn hoặc tin nhắn quá cũ'**
  String get errMessageNotFound;

  /// No description provided for @errMessageDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn không tồn tại hoặc đã bị xóa'**
  String get errMessageDeleted;

  /// No description provided for @jumpingToMessage.
  ///
  /// In vi, this message translates to:
  /// **'Đang mở tin nhắn…'**
  String get jumpingToMessage;

  /// No description provided for @errJumpToMessage.
  ///
  /// In vi, this message translates to:
  /// **'Chưa cuộn tới được tin nhắn — thử lại giúp mình'**
  String get errJumpToMessage;

  /// No description provided for @errRealtimeConnect.
  ///
  /// In vi, this message translates to:
  /// **'Không kết nối được realtime: {error}'**
  String errRealtimeConnect(Object error);

  /// No description provided for @errLoadHistory.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được lịch sử: {error}'**
  String errLoadHistory(Object error);

  /// No description provided for @errRealtimeError.
  ///
  /// In vi, this message translates to:
  /// **'Realtime lỗi: {error}'**
  String errRealtimeError(Object error);

  /// No description provided for @errUnpinFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không bỏ ghim được: {error}'**
  String errUnpinFailed(Object error);

  /// No description provided for @errReactionFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu được biểu cảm: {error}'**
  String errReactionFailed(Object error);

  /// No description provided for @errImageSelectFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được trình chọn ảnh: {error}'**
  String errImageSelectFailed(Object error);

  /// No description provided for @errImageSendFailed.
  ///
  /// In vi, this message translates to:
  /// **'Gửi ảnh \"{name}\" lỗi: {error}'**
  String errImageSendFailed(String name, Object error);

  /// No description provided for @errFileSelectFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được trình chọn tệp: {error}'**
  String errFileSelectFailed(Object error);

  /// No description provided for @errFileReadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không đọc được tệp \"{name}\"'**
  String errFileReadFailed(String name);

  /// No description provided for @filePickerStillBusy.
  ///
  /// In vi, this message translates to:
  /// **'Đang chuẩn bị tệp đã chọn, vui lòng chờ'**
  String get filePickerStillBusy;

  /// No description provided for @filePickerPreparing.
  ///
  /// In vi, this message translates to:
  /// **'Đang tải tệp đã chọn về máy…'**
  String get filePickerPreparing;

  /// No description provided for @errFileTooLarge.
  ///
  /// In vi, this message translates to:
  /// **'Tệp \"{name}\" vượt quá {maxMb}MB, không gửi được'**
  String errFileTooLarge(String name, int maxMb);

  /// No description provided for @errFileSendFailed.
  ///
  /// In vi, this message translates to:
  /// **'Gửi tệp \"{name}\" lỗi: {error}'**
  String errFileSendFailed(String name, Object error);

  /// No description provided for @errCardSendFailed.
  ///
  /// In vi, this message translates to:
  /// **'Gửi danh thiếp lỗi: {error}'**
  String errCardSendFailed(Object error);

  /// No description provided for @errStickerSendFailed.
  ///
  /// In vi, this message translates to:
  /// **'Gửi sticker lỗi: {error}'**
  String errStickerSendFailed(Object error);

  /// No description provided for @errSendFailed.
  ///
  /// In vi, this message translates to:
  /// **'Gửi lỗi: {error}'**
  String errSendFailed(Object error);

  /// No description provided for @membersCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} thành viên'**
  String membersCount(int count);

  /// No description provided for @connectingWithDots.
  ///
  /// In vi, this message translates to:
  /// **'Đang kết nối…'**
  String get connectingWithDots;

  /// No description provided for @disconnected.
  ///
  /// In vi, this message translates to:
  /// **'Mất kết nối'**
  String get disconnected;

  /// No description provided for @inactive.
  ///
  /// In vi, this message translates to:
  /// **'Không hoạt động'**
  String get inactive;

  /// No description provided for @active.
  ///
  /// In vi, this message translates to:
  /// **'Đang hoạt động'**
  String get active;

  /// Feature 036 — mốc truy cập gần nhất, đơn vị phút
  ///
  /// In vi, this message translates to:
  /// **'Truy cập {count} phút trước'**
  String lastSeenMinutesAgo(int count);

  /// Feature 036 — mốc truy cập gần nhất, đơn vị giờ
  ///
  /// In vi, this message translates to:
  /// **'Truy cập {count} giờ trước'**
  String lastSeenHoursAgo(int count);

  /// Feature 036 — mốc truy cập gần nhất, đơn vị ngày
  ///
  /// In vi, this message translates to:
  /// **'Truy cập {count} ngày trước'**
  String lastSeenDaysAgo(int count);

  /// No description provided for @repliedToYou.
  ///
  /// In vi, this message translates to:
  /// **'chính bạn'**
  String get repliedToYou;

  /// No description provided for @noMessagesGetStarted.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tin nhắn — gửi lời chào để bắt đầu nhé'**
  String get noMessagesGetStarted;

  /// No description provided for @toastDeleteMessagesSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá {count} tin nhắn ở phía bạn'**
  String toastDeleteMessagesSuccess(int count);

  /// No description provided for @toastDeleteMessagesError.
  ///
  /// In vi, this message translates to:
  /// **'Xoá lỗi: {error}'**
  String toastDeleteMessagesError(Object error);

  /// No description provided for @shareComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ — tính năng đang phát triển'**
  String get shareComingSoon;

  /// No description provided for @repliedOriginalMessageRecalled.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn gốc đã thu hồi — đã huỷ trích dẫn'**
  String get repliedOriginalMessageRecalled;

  /// No description provided for @quickLikeTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Thả 👍 nhanh'**
  String get quickLikeTooltip;

  /// No description provided for @isTyping.
  ///
  /// In vi, this message translates to:
  /// **'đang soạn tin...'**
  String get isTyping;

  /// No description provided for @justNow.
  ///
  /// In vi, this message translates to:
  /// **'vừa xong'**
  String get justNow;

  /// No description provided for @minutesAgo.
  ///
  /// In vi, this message translates to:
  /// **'{count} phút'**
  String minutesAgo(int count);

  /// No description provided for @hoursAgo.
  ///
  /// In vi, this message translates to:
  /// **'{count} giờ'**
  String hoursAgo(int count);

  /// No description provided for @daysAgo.
  ///
  /// In vi, this message translates to:
  /// **'{count} ngày'**
  String daysAgo(int count);

  /// No description provided for @send.
  ///
  /// In vi, this message translates to:
  /// **'Gửi'**
  String get send;

  /// No description provided for @sticker.
  ///
  /// In vi, this message translates to:
  /// **'Sticker'**
  String get sticker;

  /// No description provided for @stickerComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Sticker (sắp ra mắt)'**
  String get stickerComingSoon;

  /// No description provided for @images.
  ///
  /// In vi, this message translates to:
  /// **'Gửi ảnh'**
  String get images;

  /// No description provided for @imagesComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Gửi ảnh (sắp ra mắt)'**
  String get imagesComingSoon;

  /// Nhãn nút chọn ảnh lẫn video từ thư viện máy (lưới tiện ích + tooltip thanh công cụ).
  ///
  /// In vi, this message translates to:
  /// **'Ảnh/Video'**
  String get photosAndVideos;

  /// Nhãn ô gửi tệp bất kỳ trong lưới tiện ích. Khách hiểu "Tài liệu" là chỉ văn bản nên không nghĩ tới việc gửi video ở đây.
  ///
  /// In vi, this message translates to:
  /// **'File'**
  String get composerFileAction;

  /// No description provided for @attachFile.
  ///
  /// In vi, this message translates to:
  /// **'Đính kèm tệp'**
  String get attachFile;

  /// No description provided for @attachFileComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Đính kèm (sắp ra mắt)'**
  String get attachFileComingSoon;

  /// No description provided for @formatText.
  ///
  /// In vi, this message translates to:
  /// **'Định dạng văn bản'**
  String get formatText;

  /// No description provided for @shareContact.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ danh thiếp'**
  String get shareContact;

  /// No description provided for @voiceMessage.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn thoại'**
  String get voiceMessage;

  /// No description provided for @moreOptions.
  ///
  /// In vi, this message translates to:
  /// **'Tuỳ chọn khác'**
  String get moreOptions;

  /// No description provided for @moreOptionsComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Tuỳ chọn khác (sắp ra mắt)'**
  String get moreOptionsComingSoon;

  /// No description provided for @inputMessageHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tin nhắn...'**
  String get inputMessageHint;

  /// No description provided for @group.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm'**
  String get group;

  /// No description provided for @chatWith.
  ///
  /// In vi, this message translates to:
  /// **'Chat với {name}'**
  String chatWith(String name);

  /// No description provided for @messageDetails.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiết tin nhắn'**
  String get messageDetails;

  /// No description provided for @sender.
  ///
  /// In vi, this message translates to:
  /// **'Người gửi'**
  String get sender;

  /// No description provided for @time.
  ///
  /// In vi, this message translates to:
  /// **'Thời gian'**
  String get time;

  /// No description provided for @length.
  ///
  /// In vi, this message translates to:
  /// **'Độ dài'**
  String get length;

  /// No description provided for @charactersCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} ký tự'**
  String charactersCount(int count);

  /// No description provided for @back.
  ///
  /// In vi, this message translates to:
  /// **'Quay lại'**
  String get back;

  /// No description provided for @members.
  ///
  /// In vi, this message translates to:
  /// **'Thành viên'**
  String get members;

  /// No description provided for @addMember.
  ///
  /// In vi, this message translates to:
  /// **'Thêm thành viên'**
  String get addMember;

  /// No description provided for @membersListWithCount.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách thành viên ({count})'**
  String membersListWithCount(int count);

  /// No description provided for @groupOwner.
  ///
  /// In vi, this message translates to:
  /// **'Trưởng nhóm'**
  String get groupOwner;

  /// No description provided for @memberDeactivated.
  ///
  /// In vi, this message translates to:
  /// **'Đã khoá'**
  String get memberDeactivated;

  /// No description provided for @groupAdmin.
  ///
  /// In vi, this message translates to:
  /// **'Phó nhóm'**
  String get groupAdmin;

  /// No description provided for @transferOwnershipAndLeave.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển quyền và rời nhóm'**
  String get transferOwnershipAndLeave;

  /// No description provided for @transferOwnershipAndLeaveConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Quyền trưởng nhóm sẽ được chuyển cho thành viên đã chọn, sau đó bạn rời nhóm. Tiếp tục?'**
  String get transferOwnershipAndLeaveConfirm;

  /// No description provided for @leaveRoom.
  ///
  /// In vi, this message translates to:
  /// **'Rời nhóm'**
  String get leaveRoom;

  /// No description provided for @leaveRoomConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc muốn rời nhóm này? Bạn sẽ không nhận được tin mới từ nhóm sau khi rời.'**
  String get leaveRoomConfirm;

  /// No description provided for @transferOwnershipFailed.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển quyền thất bại: {error}'**
  String transferOwnershipFailed(Object error);

  /// No description provided for @leftRoomToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã rời nhóm'**
  String get leftRoomToast;

  /// No description provided for @leaveRoomFailed.
  ///
  /// In vi, this message translates to:
  /// **'Rời nhóm thất bại: {error}'**
  String leaveRoomFailed(Object error);

  /// No description provided for @promotedToAdminToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã thăng cấp {name} thành phó nhóm'**
  String promotedToAdminToast(String name);

  /// No description provided for @demotedToMemberToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã hạ {name} thành thành viên'**
  String demotedToMemberToast(String name);

  /// No description provided for @changeRoleFailed.
  ///
  /// In vi, this message translates to:
  /// **'Đổi vai trò thất bại: {error}'**
  String changeRoleFailed(Object error);

  /// No description provided for @removeFromGroup.
  ///
  /// In vi, this message translates to:
  /// **'Xoá khỏi nhóm'**
  String get removeFromGroup;

  /// No description provided for @removeFromGroupConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc muốn xoá {name} khỏi nhóm?'**
  String removeFromGroupConfirm(String name);

  /// No description provided for @remove.
  ///
  /// In vi, this message translates to:
  /// **'Xoá'**
  String get remove;

  /// No description provided for @removedFromGroupToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá {name} khỏi nhóm'**
  String removedFromGroupToast(String name);

  /// No description provided for @removeFailed.
  ///
  /// In vi, this message translates to:
  /// **'Xoá thất bại: {error}'**
  String removeFailed(Object error);

  /// No description provided for @demoteAdmin.
  ///
  /// In vi, this message translates to:
  /// **'Hạ phó nhóm'**
  String get demoteAdmin;

  /// No description provided for @promoteToAdmin.
  ///
  /// In vi, this message translates to:
  /// **'Thêm phó nhóm'**
  String get promoteToAdmin;

  /// No description provided for @copyGroup.
  ///
  /// In vi, this message translates to:
  /// **'Copy nhóm'**
  String get copyGroup;

  /// No description provided for @noSearchResults.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy kết quả cho \"{query}\"'**
  String noSearchResults(String query);

  /// No description provided for @filterBy.
  ///
  /// In vi, this message translates to:
  /// **'Lọc theo:'**
  String get filterBy;

  /// No description provided for @messagesTab.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn'**
  String get messagesTab;

  /// No description provided for @filesTab.
  ///
  /// In vi, this message translates to:
  /// **'File'**
  String get filesTab;

  /// No description provided for @searchError.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi tìm kiếm: {error}'**
  String searchError(Object error);

  /// No description provided for @dateSent.
  ///
  /// In vi, this message translates to:
  /// **'Ngày gửi'**
  String get dateSent;

  /// No description provided for @fromWithDate.
  ///
  /// In vi, this message translates to:
  /// **'Từ {date}'**
  String fromWithDate(String date);

  /// No description provided for @toWithDate.
  ///
  /// In vi, this message translates to:
  /// **'Đến {date}'**
  String toWithDate(String date);

  /// No description provided for @last7Days.
  ///
  /// In vi, this message translates to:
  /// **'7 ngày qua'**
  String get last7Days;

  /// No description provided for @last30Days.
  ///
  /// In vi, this message translates to:
  /// **'30 ngày qua'**
  String get last30Days;

  /// No description provided for @last90Days.
  ///
  /// In vi, this message translates to:
  /// **'90 ngày qua'**
  String get last90Days;

  /// No description provided for @selectTimeRange.
  ///
  /// In vi, this message translates to:
  /// **'Chọn khoảng thời gian'**
  String get selectTimeRange;

  /// No description provided for @fromDate.
  ///
  /// In vi, this message translates to:
  /// **'Từ ngày'**
  String get fromDate;

  /// No description provided for @toDate.
  ///
  /// In vi, this message translates to:
  /// **'Đến ngày'**
  String get toDate;

  /// No description provided for @suggestedTime.
  ///
  /// In vi, this message translates to:
  /// **'Gợi ý thời gian'**
  String get suggestedTime;

  /// No description provided for @weekdayCn.
  ///
  /// In vi, this message translates to:
  /// **'CN'**
  String get weekdayCn;

  /// No description provided for @weekdayT2.
  ///
  /// In vi, this message translates to:
  /// **'T2'**
  String get weekdayT2;

  /// No description provided for @weekdayT3.
  ///
  /// In vi, this message translates to:
  /// **'T3'**
  String get weekdayT3;

  /// No description provided for @weekdayT4.
  ///
  /// In vi, this message translates to:
  /// **'T4'**
  String get weekdayT4;

  /// No description provided for @weekdayT5.
  ///
  /// In vi, this message translates to:
  /// **'T5'**
  String get weekdayT5;

  /// No description provided for @weekdayT6.
  ///
  /// In vi, this message translates to:
  /// **'T6'**
  String get weekdayT6;

  /// No description provided for @weekdayT7.
  ///
  /// In vi, this message translates to:
  /// **'T7'**
  String get weekdayT7;

  /// No description provided for @searchEmptyHint.
  ///
  /// In vi, this message translates to:
  /// **'Hãy nhập từ khóa để bắt đầu tìm kiếm\ntin nhắn và file trong trò chuyện'**
  String get searchEmptyHint;

  /// No description provided for @searchInConversation.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm trong trò chuyện'**
  String get searchInConversation;

  /// No description provided for @enterKeywordsToSearch.
  ///
  /// In vi, this message translates to:
  /// **'Nhập từ khóa để tìm kiếm'**
  String get enterKeywordsToSearch;

  /// No description provided for @clearTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Xóa'**
  String get clearTooltip;

  /// No description provided for @unnamedFile.
  ///
  /// In vi, this message translates to:
  /// **'(tệp không tên)'**
  String get unnamedFile;

  /// No description provided for @clearFilter.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ lọc'**
  String get clearFilter;

  /// No description provided for @failedToLoad.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được: {error}'**
  String failedToLoad(Object error);

  /// No description provided for @globalSearchTabContacts.
  ///
  /// In vi, this message translates to:
  /// **'Liên hệ'**
  String get globalSearchTabContacts;

  /// No description provided for @globalSearchError.
  ///
  /// In vi, this message translates to:
  /// **'Đã xảy ra lỗi'**
  String get globalSearchError;

  /// No description provided for @globalSearchSeeAllMessages.
  ///
  /// In vi, this message translates to:
  /// **'Xem tất cả tin nhắn'**
  String get globalSearchSeeAllMessages;

  /// No description provided for @globalSearchGroupNotSupported.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng nhóm chưa được hỗ trợ'**
  String get globalSearchGroupNotSupported;

  /// No description provided for @globalSearchFileSearchComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng tìm kiếm file đang được phát triển'**
  String get globalSearchFileSearchComingSoon;

  /// No description provided for @globalSearchEmptyResult.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy kết quả'**
  String get globalSearchEmptyResult;

  /// No description provided for @globalSearchEmptyHint.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng thử lại từ khóa khác'**
  String get globalSearchEmptyHint;

  /// No description provided for @globalSearchInitialHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập từ khóa để tìm kiếm liên hệ, tin nhắn'**
  String get globalSearchInitialHint;

  /// No description provided for @globalSearchRecentTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tìm gần đây'**
  String get globalSearchRecentTitle;

  /// No description provided for @globalSearchRecentRemove.
  ///
  /// In vi, this message translates to:
  /// **'Xoá khỏi danh sách tìm gần đây'**
  String get globalSearchRecentRemove;

  /// No description provided for @globalSearchFilterFileType.
  ///
  /// In vi, this message translates to:
  /// **'Loại'**
  String get globalSearchFilterFileType;

  /// No description provided for @globalSearchFilterFileTypeFilterLabel.
  ///
  /// In vi, this message translates to:
  /// **'Lọc loại file'**
  String get globalSearchFilterFileTypeFilterLabel;

  /// No description provided for @globalSearchFilterDateFilterLabel.
  ///
  /// In vi, this message translates to:
  /// **'Lọc ngày gửi'**
  String get globalSearchFilterDateFilterLabel;

  /// No description provided for @senderFilterTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chọn người gửi'**
  String get senderFilterTitle;

  /// No description provided for @senderFilterMe.
  ///
  /// In vi, this message translates to:
  /// **'Tôi'**
  String get senderFilterMe;

  /// No description provided for @senderFilterMeWithDisplay.
  ///
  /// In vi, this message translates to:
  /// **'Tôi ({displayName})'**
  String senderFilterMeWithDisplay(String displayName);

  /// No description provided for @dateFilterClear.
  ///
  /// In vi, this message translates to:
  /// **'Xoá lọc'**
  String get dateFilterClear;

  /// No description provided for @dateFilterApply.
  ///
  /// In vi, this message translates to:
  /// **'Áp dụng'**
  String get dateFilterApply;

  /// No description provided for @last365Days.
  ///
  /// In vi, this message translates to:
  /// **'365 ngày qua'**
  String get last365Days;

  /// No description provided for @personal.
  ///
  /// In vi, this message translates to:
  /// **'Cá nhân'**
  String get personal;

  /// No description provided for @tagCustomer.
  ///
  /// In vi, this message translates to:
  /// **'Khách hàng'**
  String get tagCustomer;

  /// No description provided for @tagFamily.
  ///
  /// In vi, this message translates to:
  /// **'Gia đình'**
  String get tagFamily;

  /// No description provided for @tagWork.
  ///
  /// In vi, this message translates to:
  /// **'Công việc'**
  String get tagWork;

  /// No description provided for @tagFriends.
  ///
  /// In vi, this message translates to:
  /// **'Bạn bè'**
  String get tagFriends;

  /// No description provided for @tagReplyLater.
  ///
  /// In vi, this message translates to:
  /// **'Trả lời sau'**
  String get tagReplyLater;

  /// No description provided for @tagColleagues.
  ///
  /// In vi, this message translates to:
  /// **'Đồng nghiệp'**
  String get tagColleagues;

  /// No description provided for @searchFieldPlaceholder.
  ///
  /// In vi, this message translates to:
  /// **'Số điện thoại / Username'**
  String get searchFieldPlaceholder;

  /// No description provided for @searchInitialPrompt.
  ///
  /// In vi, this message translates to:
  /// **'Nhập số điện thoại hoặc Username để tìm kiếm đồng nghiệp.'**
  String get searchInitialPrompt;

  /// No description provided for @searchResultsTitle.
  ///
  /// In vi, this message translates to:
  /// **'Kết quả tìm kiếm'**
  String get searchResultsTitle;

  /// No description provided for @sendMessageButton.
  ///
  /// In vi, this message translates to:
  /// **'Nhắn tin'**
  String get sendMessageButton;

  /// No description provided for @profileCallButton.
  ///
  /// In vi, this message translates to:
  /// **'Gọi điện'**
  String get profileCallButton;

  /// No description provided for @profilePersonalInfo.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin cá nhân'**
  String get profilePersonalInfo;

  /// No description provided for @profilePhotos.
  ///
  /// In vi, this message translates to:
  /// **'Hình ảnh'**
  String get profilePhotos;

  /// No description provided for @profileNoPersonalInfo.
  ///
  /// In vi, this message translates to:
  /// **'Chưa cập nhật thông tin'**
  String get profileNoPersonalInfo;

  /// No description provided for @coverChange.
  ///
  /// In vi, this message translates to:
  /// **'Đổi ảnh bìa'**
  String get coverChange;

  /// No description provided for @coverRemove.
  ///
  /// In vi, this message translates to:
  /// **'Gỡ ảnh bìa'**
  String get coverRemove;

  /// No description provided for @coverUpdateTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật ảnh bìa'**
  String get coverUpdateTitle;

  /// No description provided for @coverUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Đã cập nhật ảnh bìa'**
  String get coverUpdated;

  /// No description provided for @coverRemoved.
  ///
  /// In vi, this message translates to:
  /// **'Đã gỡ ảnh bìa'**
  String get coverRemoved;

  /// No description provided for @coverRemoveConfirmTitle.
  ///
  /// In vi, this message translates to:
  /// **'Gỡ ảnh bìa?'**
  String get coverRemoveConfirmTitle;

  /// No description provided for @coverRemoveConfirmMessage.
  ///
  /// In vi, this message translates to:
  /// **'Hồ sơ của bạn sẽ quay về nền màu mặc định.'**
  String get coverRemoveConfirmMessage;

  /// No description provided for @createGroupFailed.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhóm thất bại: {error}'**
  String createGroupFailed(Object error);

  /// No description provided for @groupNameHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tên nhóm...'**
  String get groupNameHint;

  /// No description provided for @searchMemberHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm theo tên hoặc @username'**
  String get searchMemberHint;

  /// No description provided for @noRecentChatsToGroup.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có trò chuyện nào — gõ tên/@username để tìm đồng nghiệp thêm vào nhóm.'**
  String get noRecentChatsToGroup;

  /// No description provided for @recentChats.
  ///
  /// In vi, this message translates to:
  /// **'Trò chuyện gần đây'**
  String get recentChats;

  /// No description provided for @noMembersFound.
  ///
  /// In vi, this message translates to:
  /// **'Không có ai khớp với \"{query}\"'**
  String noMembersFound(String query);

  /// No description provided for @deselectTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ chọn'**
  String get deselectTooltip;

  /// No description provided for @creating.
  ///
  /// In vi, this message translates to:
  /// **'Đang tạo…'**
  String get creating;

  /// No description provided for @selected.
  ///
  /// In vi, this message translates to:
  /// **'Đã chọn'**
  String get selected;

  /// No description provided for @statusMuted.
  ///
  /// In vi, this message translates to:
  /// **'Đang tắt'**
  String get statusMuted;

  /// No description provided for @statusPinned.
  ///
  /// In vi, this message translates to:
  /// **'Đã ghim'**
  String get statusPinned;

  /// No description provided for @toastPinEnabled.
  ///
  /// In vi, this message translates to:
  /// **'Đã ghim hội thoại'**
  String get toastPinEnabled;

  /// No description provided for @toastPinDisabled.
  ///
  /// In vi, this message translates to:
  /// **'Đã bỏ ghim'**
  String get toastPinDisabled;

  /// No description provided for @cannotUpdate.
  ///
  /// In vi, this message translates to:
  /// **'Không cập nhật được: {error}'**
  String cannotUpdate(Object error);

  /// No description provided for @searchNoResultsFound.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy tài khoản phù hợp với từ khóa này.'**
  String get searchNoResultsFound;

  /// No description provided for @copy.
  ///
  /// In vi, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @pinnedListWithCount.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách ghim ({count})'**
  String pinnedListWithCount(int count);

  /// No description provided for @collapse.
  ///
  /// In vi, this message translates to:
  /// **'Thu gọn'**
  String get collapse;

  /// No description provided for @message.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn'**
  String get message;

  /// No description provided for @note.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú'**
  String get note;

  /// No description provided for @poll.
  ///
  /// In vi, this message translates to:
  /// **'Bình chọn'**
  String get poll;

  /// No description provided for @appointment.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc hẹn'**
  String get appointment;

  /// No description provided for @morePins.
  ///
  /// In vi, this message translates to:
  /// **'+{count} ghim'**
  String morePins(int count);

  /// No description provided for @unpinMessage.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ ghim tin nhắn'**
  String get unpinMessage;

  /// No description provided for @pinMessage.
  ///
  /// In vi, this message translates to:
  /// **'Ghim tin nhắn'**
  String get pinMessage;

  /// No description provided for @toastPinGroupEnabled.
  ///
  /// In vi, this message translates to:
  /// **'Đã ghim nhóm'**
  String get toastPinGroupEnabled;

  /// No description provided for @errPinFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu được ghim: {error}'**
  String errPinFailed(Object error);

  /// No description provided for @verbPinned.
  ///
  /// In vi, this message translates to:
  /// **'đã ghim'**
  String get verbPinned;

  /// No description provided for @verbUnpinned.
  ///
  /// In vi, this message translates to:
  /// **'đã bỏ ghim'**
  String get verbUnpinned;

  /// No description provided for @fallbackMessagePreview.
  ///
  /// In vi, this message translates to:
  /// **'tin nhắn'**
  String get fallbackMessagePreview;

  /// No description provided for @view.
  ///
  /// In vi, this message translates to:
  /// **'Xem'**
  String get view;

  /// No description provided for @permissionPinDesc.
  ///
  /// In vi, this message translates to:
  /// **'Ghim tin nhắn, ghi chú, bình chọn lên đầu hội thoại'**
  String get permissionPinDesc;

  /// No description provided for @conversationInfo.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin hội thoại'**
  String get conversationInfo;

  /// No description provided for @errLoadConversation.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được hội thoại: {error}'**
  String errLoadConversation(Object error);

  /// No description provided for @errNoPeerData.
  ///
  /// In vi, this message translates to:
  /// **'Panel không có dữ liệu peer.'**
  String get errNoPeerData;

  /// No description provided for @mediaPhotosVideos.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh/Video'**
  String get mediaPhotosVideos;

  /// No description provided for @errLoadMedia.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi tải Ảnh/Video: {error}'**
  String errLoadMedia(Object error);

  /// No description provided for @viewAll.
  ///
  /// In vi, this message translates to:
  /// **'Xem tất cả'**
  String get viewAll;

  /// No description provided for @mediaFiles.
  ///
  /// In vi, this message translates to:
  /// **'File'**
  String get mediaFiles;

  /// No description provided for @errLoadFiles.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi tải File: {error}'**
  String errLoadFiles(Object error);

  /// No description provided for @mediaLinks.
  ///
  /// In vi, this message translates to:
  /// **'Link'**
  String get mediaLinks;

  /// No description provided for @errLoadLinks.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi tải Link: {error}'**
  String errLoadLinks(Object error);

  /// No description provided for @errLoadInfo.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được thông tin: {error}'**
  String errLoadInfo(Object error);

  /// No description provided for @muteUntil8AM.
  ///
  /// In vi, this message translates to:
  /// **'Cho đến 8:00 AM'**
  String get muteUntil8AM;

  /// No description provided for @unmuteLabel.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ tắt thông báo'**
  String get unmuteLabel;

  /// No description provided for @muteConfirmDesc.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc muốn tắt thông báo hội thoại này:'**
  String get muteConfirmDesc;

  /// No description provided for @agree.
  ///
  /// In vi, this message translates to:
  /// **'Đồng ý'**
  String get agree;

  /// No description provided for @select.
  ///
  /// In vi, this message translates to:
  /// **'Chọn'**
  String get select;

  /// No description provided for @noLinksShared.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có Link được chia sẻ trong hội thoại này'**
  String get noLinksShared;

  /// No description provided for @noFilesShared.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có File được chia sẻ trong hội thoại này'**
  String get noFilesShared;

  /// No description provided for @noMediaShared.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có Ảnh/Video được chia sẻ trong hội thoại này'**
  String get noMediaShared;

  /// No description provided for @viewOriginalMessage.
  ///
  /// In vi, this message translates to:
  /// **'Xem tin nhắn gốc'**
  String get viewOriginalMessage;

  /// No description provided for @downloadToDevice.
  ///
  /// In vi, this message translates to:
  /// **'Tải về máy'**
  String get downloadToDevice;

  /// No description provided for @deleteForMeOnly.
  ///
  /// In vi, this message translates to:
  /// **'Xoá chỉ ở phía tôi'**
  String get deleteForMeOnly;

  /// No description provided for @recallForEveryone.
  ///
  /// In vi, this message translates to:
  /// **'Xoá ở cả người nhận (Thu hồi)'**
  String get recallForEveryone;

  /// No description provided for @toastLinkCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã chép liên kết'**
  String get toastLinkCopied;

  /// No description provided for @toastMessageHidden.
  ///
  /// In vi, this message translates to:
  /// **'Đã ẩn tin nhắn'**
  String get toastMessageHidden;

  /// No description provided for @errHideFailed.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn thất bại: {error}'**
  String errHideFailed(Object error);

  /// No description provided for @toastRecallSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã thu hồi tin nhắn'**
  String get toastRecallSuccess;

  /// No description provided for @errRecallFailed.
  ///
  /// In vi, this message translates to:
  /// **'Thu hồi thất bại: {error}'**
  String errRecallFailed(Object error);

  /// No description provided for @featureUnderDevelopment.
  ///
  /// In vi, this message translates to:
  /// **'{feature} — tính năng đang phát triển'**
  String featureUnderDevelopment(String feature);

  /// No description provided for @filterBySender.
  ///
  /// In vi, this message translates to:
  /// **'Lọc theo người gửi'**
  String get filterBySender;

  /// No description provided for @filterByDate.
  ///
  /// In vi, this message translates to:
  /// **'Lọc theo ngày gửi'**
  String get filterByDate;

  /// No description provided for @errorWithMessage.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi: {message}'**
  String errorWithMessage(String message);

  /// No description provided for @noPhotosOrVideos.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có ảnh hoặc video'**
  String get noPhotosOrVideos;

  /// No description provided for @noFiles.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có File'**
  String get noFiles;

  /// No description provided for @noLinks.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có Link'**
  String get noLinks;

  /// No description provided for @dateGroupHeader.
  ///
  /// In vi, this message translates to:
  /// **'Ngày {day} Tháng {month}'**
  String dateGroupHeader(int day, int month);

  /// No description provided for @storageArchive.
  ///
  /// In vi, this message translates to:
  /// **'Kho lưu trữ'**
  String get storageArchive;

  /// No description provided for @editNicknameTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Đổi tên gợi nhớ'**
  String get editNicknameTooltip;

  /// Toast khi bấm ghim / tắt thông báo / đổi tên gợi nhớ ở DM chưa có tin nhắn nào — hội thoại chưa tồn tại phía server nên chưa lưu được
  ///
  /// In vi, this message translates to:
  /// **'Hãy gửi tin nhắn đầu tiên để dùng tính năng này'**
  String get needFirstMessage;

  /// No description provided for @toastEditNicknameComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Đổi tên gợi nhớ — tính năng đang phát triển'**
  String get toastEditNicknameComingSoon;

  /// No description provided for @share.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ'**
  String get share;

  /// No description provided for @viewProfile.
  ///
  /// In vi, this message translates to:
  /// **'Trang\ncá nhân'**
  String get viewProfile;

  /// No description provided for @hrInfo.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin nhân sự'**
  String get hrInfo;

  /// No description provided for @hrInfoDesc.
  ///
  /// In vi, this message translates to:
  /// **'Xem phòng ban, mã nhân viên, chức danh'**
  String get hrInfoDesc;

  /// No description provided for @personalDrive.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu của tôi'**
  String get personalDrive;

  /// No description provided for @personalDriveDesc.
  ///
  /// In vi, this message translates to:
  /// **'Lưu trữ tệp tin, tài liệu công việc'**
  String get personalDriveDesc;

  /// No description provided for @workCalendar.
  ///
  /// In vi, this message translates to:
  /// **'Lịch làm việc & Nhiệm vụ'**
  String get workCalendar;

  /// No description provided for @workCalendarDesc.
  ///
  /// In vi, this message translates to:
  /// **'Quản lý lịch họp, tiến độ dự án'**
  String get workCalendarDesc;

  /// No description provided for @accountSecurity.
  ///
  /// In vi, this message translates to:
  /// **'Bảo mật tài khoản'**
  String get accountSecurity;

  /// No description provided for @accountSecurityDesc.
  ///
  /// In vi, this message translates to:
  /// **'Thiết lập mật khẩu, thiết bị truy cập'**
  String get accountSecurityDesc;

  /// No description provided for @systemSettingsDesc.
  ///
  /// In vi, this message translates to:
  /// **'Ngôn ngữ, giao diện sáng/tối, phím tắt'**
  String get systemSettingsDesc;

  /// No description provided for @personalDriveComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng lưu trữ tài liệu đang được phát triển'**
  String get personalDriveComingSoon;

  /// No description provided for @workCalendarComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng lịch làm việc đang được phát triển'**
  String get workCalendarComingSoon;

  /// No description provided for @accountSecurityComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng bảo mật tài khoản đang được phát triển'**
  String get accountSecurityComingSoon;

  /// No description provided for @updateHrInfoComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật thông tin nhân sự — sắp ra mắt'**
  String get updateHrInfoComingSoon;

  /// No description provided for @staffId.
  ///
  /// In vi, this message translates to:
  /// **'Mã nhân viên'**
  String get staffId;

  /// No description provided for @department.
  ///
  /// In vi, this message translates to:
  /// **'Phòng ban'**
  String get department;

  /// No description provided for @jobTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chức danh'**
  String get jobTitle;

  /// No description provided for @workEmail.
  ///
  /// In vi, this message translates to:
  /// **'Email công sở'**
  String get workEmail;

  /// No description provided for @deptBoardOfDirectors.
  ///
  /// In vi, this message translates to:
  /// **'Ban Giám đốc'**
  String get deptBoardOfDirectors;

  /// No description provided for @deptSoftwareDev.
  ///
  /// In vi, this message translates to:
  /// **'Phòng Phát triển Phần mềm'**
  String get deptSoftwareDev;

  /// No description provided for @titleCto.
  ///
  /// In vi, this message translates to:
  /// **'Giám đốc Công nghệ'**
  String get titleCto;

  /// No description provided for @titleSoftwareEngineer.
  ///
  /// In vi, this message translates to:
  /// **'Kỹ sư phần mềm'**
  String get titleSoftwareEngineer;

  /// No description provided for @update.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật'**
  String get update;

  /// No description provided for @logoutConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc chắn muốn đăng xuất không?'**
  String get logoutConfirm;

  /// No description provided for @discover.
  ///
  /// In vi, this message translates to:
  /// **'Khám phá'**
  String get discover;

  /// No description provided for @diary.
  ///
  /// In vi, this message translates to:
  /// **'Nhật ký'**
  String get diary;

  /// No description provided for @errorLoadingProfile.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được hồ sơ: {error}'**
  String errorLoadingProfile(String error);

  /// No description provided for @loadingPersonalInfo.
  ///
  /// In vi, this message translates to:
  /// **'Đang tải thông tin cá nhân...'**
  String get loadingPersonalInfo;

  /// No description provided for @mockContactsSearchHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm đồng nghiệp, tin nhắn...'**
  String get mockContactsSearchHint;

  /// No description provided for @mockContactsFriendRequests.
  ///
  /// In vi, this message translates to:
  /// **'Lời mời kết bạn'**
  String get mockContactsFriendRequests;

  /// No description provided for @mockContactsDeviceContacts.
  ///
  /// In vi, this message translates to:
  /// **'Danh bạ máy'**
  String get mockContactsDeviceContacts;

  /// No description provided for @mockContactsGroups.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm'**
  String get mockContactsGroups;

  /// No description provided for @mockContactsOfficialAccount.
  ///
  /// In vi, this message translates to:
  /// **'Official Account'**
  String get mockContactsOfficialAccount;

  /// No description provided for @mockContactsFriendList.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách đồng nghiệp'**
  String get mockContactsFriendList;

  /// No description provided for @mockContactsOnlineAgo.
  ///
  /// In vi, this message translates to:
  /// **'Hoạt động {minutes} phút trước'**
  String mockContactsOnlineAgo(int minutes);

  /// No description provided for @mockContactsActiveNow.
  ///
  /// In vi, this message translates to:
  /// **'Đang hoạt động'**
  String get mockContactsActiveNow;

  /// No description provided for @mockDiscoverySearchHint.
  ///
  /// In vi, this message translates to:
  /// **'Khám phá tiện ích...'**
  String get mockDiscoverySearchHint;

  /// No description provided for @mockDiscoveryMiniApps.
  ///
  /// In vi, this message translates to:
  /// **'Mini Apps'**
  String get mockDiscoveryMiniApps;

  /// No description provided for @mockDiscoveryMiniAppsDesc.
  ///
  /// In vi, this message translates to:
  /// **'Trải nghiệm hàng trăm dịch vụ tiện ích ngay trên ứng dụng mà không cần cài đặt thêm.'**
  String get mockDiscoveryMiniAppsDesc;

  /// No description provided for @mockDiscoveryPopularServices.
  ///
  /// In vi, this message translates to:
  /// **'Dịch vụ phổ biến'**
  String get mockDiscoveryPopularServices;

  /// No description provided for @mockDiscoveryWallet.
  ///
  /// In vi, this message translates to:
  /// **'Ví liên kết'**
  String get mockDiscoveryWallet;

  /// No description provided for @mockDiscoveryEntertainment.
  ///
  /// In vi, this message translates to:
  /// **'Giải trí'**
  String get mockDiscoveryEntertainment;

  /// No description provided for @mockDiscoveryGifts.
  ///
  /// In vi, this message translates to:
  /// **'Quà tặng'**
  String get mockDiscoveryGifts;

  /// No description provided for @mockDiscoveryEducation.
  ///
  /// In vi, this message translates to:
  /// **'Học tập'**
  String get mockDiscoveryEducation;

  /// No description provided for @mockDiscoveryFlightTickets.
  ///
  /// In vi, this message translates to:
  /// **'Vé máy bay'**
  String get mockDiscoveryFlightTickets;

  /// No description provided for @mockDiscoveryShopping.
  ///
  /// In vi, this message translates to:
  /// **'Mua sắm'**
  String get mockDiscoveryShopping;

  /// No description provided for @mockDiscoveryPublicServices.
  ///
  /// In vi, this message translates to:
  /// **'Dịch vụ công'**
  String get mockDiscoveryPublicServices;

  /// No description provided for @mockDiscoveryHealth.
  ///
  /// In vi, this message translates to:
  /// **'Sức khỏe'**
  String get mockDiscoveryHealth;

  /// No description provided for @mockNewsfeedStatusHint.
  ///
  /// In vi, this message translates to:
  /// **'Hôm nay bạn thế nào?'**
  String get mockNewsfeedStatusHint;

  /// No description provided for @mockNewsfeedOneHourAgo.
  ///
  /// In vi, this message translates to:
  /// **'1 giờ trước'**
  String get mockNewsfeedOneHourAgo;

  /// No description provided for @mockNewsfeedFiveHoursAgo.
  ///
  /// In vi, this message translates to:
  /// **'5 giờ trước'**
  String get mockNewsfeedFiveHoursAgo;

  /// No description provided for @mockNewsfeedPost1.
  ///
  /// In vi, this message translates to:
  /// **'Chuyến du lịch hè thật tuyệt vời cùng mọi người! 🌊🏖️'**
  String get mockNewsfeedPost1;

  /// No description provided for @mockNewsfeedPost2.
  ///
  /// In vi, this message translates to:
  /// **'Hoàn thành xong dự án chat cực kỳ mượt mà. Cảm ơn mọi người đã đồng hành!'**
  String get mockNewsfeedPost2;

  /// No description provided for @mockNewsfeedLike.
  ///
  /// In vi, this message translates to:
  /// **'Thích'**
  String get mockNewsfeedLike;

  /// No description provided for @mockNewsfeedComment.
  ///
  /// In vi, this message translates to:
  /// **'Bình luận'**
  String get mockNewsfeedComment;

  /// No description provided for @comingSoonFeatureTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng \"{name}\"'**
  String comingSoonFeatureTitle(String name);

  /// No description provided for @comingSoonFeatureDesc.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng này đang được phát triển và chưa sẵn sàng sử dụng. Vui lòng quay lại sau!'**
  String get comingSoonFeatureDesc;

  /// No description provided for @comingSoonBackToMessages.
  ///
  /// In vi, this message translates to:
  /// **'Quay lại Tin nhắn'**
  String get comingSoonBackToMessages;

  /// No description provided for @errorPickImage.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được trình chọn ảnh: {error}'**
  String errorPickImage(String error);

  /// No description provided for @errorReadImage.
  ///
  /// In vi, this message translates to:
  /// **'Không đọc được ảnh'**
  String get errorReadImage;

  /// No description provided for @errorImageTooLarge.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh tối đa 5 MB'**
  String get errorImageTooLarge;

  /// No description provided for @toastAvatarUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Đã cập nhật ảnh đại diện'**
  String get toastAvatarUpdated;

  /// No description provided for @errorUploadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Tải lên thất bại: {error}'**
  String errorUploadFailed(String error);

  /// No description provided for @toastAvatarDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá ảnh đại diện'**
  String get toastAvatarDeleted;

  /// No description provided for @errorDeleteFailed.
  ///
  /// In vi, this message translates to:
  /// **'Xoá thất bại: {error}'**
  String errorDeleteFailed(String error);

  /// No description provided for @errorLoadPresetFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được ảnh mẫu: HTTP {statusCode}'**
  String errorLoadPresetFailed(int statusCode);

  /// No description provided for @errorLoadPresetGeneric.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi khi tải ảnh mẫu: {error}'**
  String errorLoadPresetGeneric(String error);

  /// No description provided for @avatarPresetLibrary.
  ///
  /// In vi, this message translates to:
  /// **'Thư viện'**
  String get avatarPresetLibrary;

  /// No description provided for @currentAvatarTitle.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh đại diện hiện tại'**
  String get currentAvatarTitle;

  /// No description provided for @deleteAvatarBtn.
  ///
  /// In vi, this message translates to:
  /// **'Xoá ảnh'**
  String get deleteAvatarBtn;

  /// No description provided for @updateAvatarTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật ảnh đại diện'**
  String get updateAvatarTitle;

  /// No description provided for @avatarEmptyStateText.
  ///
  /// In vi, this message translates to:
  /// **'Bạn chưa cập nhật ảnh đại diện nào'**
  String get avatarEmptyStateText;

  /// No description provided for @deleteAvatarConfirmTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xoá ảnh đại diện?'**
  String get deleteAvatarConfirmTitle;

  /// No description provided for @deleteAvatarConfirmMessage.
  ///
  /// In vi, this message translates to:
  /// **'Sau khi xoá, ảnh đại diện sẽ trở về chữ cái đầu của tên.'**
  String get deleteAvatarConfirmMessage;

  /// No description provided for @uploadFromComputer.
  ///
  /// In vi, this message translates to:
  /// **'Tải lên từ máy tính'**
  String get uploadFromComputer;

  /// No description provided for @changePassword.
  ///
  /// In vi, this message translates to:
  /// **'Đổi mật khẩu'**
  String get changePassword;

  /// No description provided for @oldPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu hiện tại'**
  String get oldPassword;

  /// No description provided for @newPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mới'**
  String get newPassword;

  /// No description provided for @confirmNewPassword.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận mật khẩu mới'**
  String get confirmNewPassword;

  /// No description provided for @changePasswordOtherDevicesNotice.
  ///
  /// In vi, this message translates to:
  /// **'Sau khi đổi, các thiết bị khác đang đăng nhập sẽ bị đăng xuất.'**
  String get changePasswordOtherDevicesNotice;

  /// No description provided for @changePasswordSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đổi mật khẩu thành công!'**
  String get changePasswordSuccess;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu xác nhận không khớp'**
  String get passwordsDoNotMatch;

  /// No description provided for @errOldPasswordIncorrect.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu hiện tại không chính xác'**
  String get errOldPasswordIncorrect;

  /// No description provided for @changePasswordBtn.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật mật khẩu'**
  String get changePasswordBtn;

  /// No description provided for @errPasswordLengthShort.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mới phải dài từ 8 ký tự trở lên'**
  String get errPasswordLengthShort;

  /// No description provided for @meetingsTab.
  ///
  /// In vi, this message translates to:
  /// **'Lịch họp'**
  String get meetingsTab;

  /// No description provided for @tasksTab.
  ///
  /// In vi, this message translates to:
  /// **'Nhiệm vụ'**
  String get tasksTab;

  /// No description provided for @noMeetings.
  ///
  /// In vi, this message translates to:
  /// **'Không có cuộc họp nào sắp diễn ra'**
  String get noMeetings;

  /// No description provided for @noTasks.
  ///
  /// In vi, this message translates to:
  /// **'Không có nhiệm vụ nào cần làm'**
  String get noTasks;

  /// No description provided for @createMeeting.
  ///
  /// In vi, this message translates to:
  /// **'Tạo cuộc họp'**
  String get createMeeting;

  /// No description provided for @createTask.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhiệm vụ'**
  String get createTask;

  /// No description provided for @taskTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tiêu đề công việc'**
  String get taskTitle;

  /// No description provided for @meetingTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tiêu đề cuộc họp'**
  String get meetingTitle;

  /// No description provided for @meetingTime.
  ///
  /// In vi, this message translates to:
  /// **'Thời gian họp'**
  String get meetingTime;

  /// No description provided for @meetingLocation.
  ///
  /// In vi, this message translates to:
  /// **'Địa điểm / Liên kết'**
  String get meetingLocation;

  /// No description provided for @assignee.
  ///
  /// In vi, this message translates to:
  /// **'Người thực hiện'**
  String get assignee;

  /// No description provided for @dueDate.
  ///
  /// In vi, this message translates to:
  /// **'Hạn hoàn thành'**
  String get dueDate;

  /// No description provided for @description.
  ///
  /// In vi, this message translates to:
  /// **'Mô tả'**
  String get description;

  /// No description provided for @accept.
  ///
  /// In vi, this message translates to:
  /// **'Tham gia'**
  String get accept;

  /// No description provided for @decline.
  ///
  /// In vi, this message translates to:
  /// **'Từ chối'**
  String get decline;

  /// No description provided for @statusAccepted.
  ///
  /// In vi, this message translates to:
  /// **'Đã tham gia'**
  String get statusAccepted;

  /// No description provided for @statusDeclined.
  ///
  /// In vi, this message translates to:
  /// **'Đã từ chối'**
  String get statusDeclined;

  /// No description provided for @statusPending.
  ///
  /// In vi, this message translates to:
  /// **'Chưa phản hồi'**
  String get statusPending;

  /// No description provided for @statusTodo.
  ///
  /// In vi, this message translates to:
  /// **'Cần làm'**
  String get statusTodo;

  /// No description provided for @statusInProgress.
  ///
  /// In vi, this message translates to:
  /// **'Đang làm'**
  String get statusInProgress;

  /// No description provided for @statusDone.
  ///
  /// In vi, this message translates to:
  /// **'Đã xong'**
  String get statusDone;

  /// No description provided for @toastCreateSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Tạo thành công!'**
  String get toastCreateSuccess;

  /// No description provided for @toastUpdateSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật thành công!'**
  String get toastUpdateSuccess;

  /// No description provided for @overdue.
  ///
  /// In vi, this message translates to:
  /// **'Quá hạn'**
  String get overdue;

  /// No description provided for @startTimeLabel.
  ///
  /// In vi, this message translates to:
  /// **'Bắt đầu'**
  String get startTimeLabel;

  /// No description provided for @endTimeLabel.
  ///
  /// In vi, this message translates to:
  /// **'Kết thúc'**
  String get endTimeLabel;

  /// No description provided for @yourTags.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ của bạn'**
  String get yourTags;

  /// No description provided for @addTag.
  ///
  /// In vi, this message translates to:
  /// **'Thêm thẻ'**
  String get addTag;

  /// No description provided for @addTagTitle.
  ///
  /// In vi, this message translates to:
  /// **'Thêm thẻ mới'**
  String get addTagTitle;

  /// No description provided for @editTagTitle.
  ///
  /// In vi, this message translates to:
  /// **'Sửa thẻ'**
  String get editTagTitle;

  /// No description provided for @tagNameLabel.
  ///
  /// In vi, this message translates to:
  /// **'Tên thẻ'**
  String get tagNameLabel;

  /// No description provided for @tagNameHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tên thẻ'**
  String get tagNameHint;

  /// No description provided for @tagColorLabel.
  ///
  /// In vi, this message translates to:
  /// **'Màu thẻ'**
  String get tagColorLabel;

  /// No description provided for @tagConversations.
  ///
  /// In vi, this message translates to:
  /// **'Hội thoại đã gán'**
  String get tagConversations;

  /// No description provided for @addConversationToTag.
  ///
  /// In vi, this message translates to:
  /// **'Thêm hội thoại'**
  String get addConversationToTag;

  /// No description provided for @noConversationInTag.
  ///
  /// In vi, this message translates to:
  /// **'Chưa gán hội thoại nào'**
  String get noConversationInTag;

  /// No description provided for @selectConversations.
  ///
  /// In vi, this message translates to:
  /// **'Chọn hội thoại'**
  String get selectConversations;

  /// No description provided for @saveTag.
  ///
  /// In vi, this message translates to:
  /// **'Lưu thẻ'**
  String get saveTag;

  /// No description provided for @deleteTagTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xoá thẻ phân loại?'**
  String get deleteTagTitle;

  /// No description provided for @tagDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá thẻ'**
  String get tagDeleted;

  /// No description provided for @tagSaveFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu được thẻ, thử lại sau'**
  String get tagSaveFailed;

  /// No description provided for @emptyTagList.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có thẻ nào'**
  String get emptyTagList;

  /// No description provided for @doneLabel.
  ///
  /// In vi, this message translates to:
  /// **'Xong'**
  String get doneLabel;

  /// No description provided for @deleteTagBody.
  ///
  /// In vi, this message translates to:
  /// **'{count} hội thoại sẽ bị bỏ phân loại. Thao tác này không hoàn tác được.'**
  String deleteTagBody(int count);

  /// No description provided for @pollEnterQuestion.
  ///
  /// In vi, this message translates to:
  /// **'Nhập câu hỏi bình chọn'**
  String get pollEnterQuestion;

  /// No description provided for @pollNeedMinOptions.
  ///
  /// In vi, this message translates to:
  /// **'Cần ít nhất 2 phương án'**
  String get pollNeedMinOptions;

  /// No description provided for @pollCreateTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tạo bình chọn'**
  String get pollCreateTitle;

  /// No description provided for @pollQuestionLabel.
  ///
  /// In vi, this message translates to:
  /// **'Câu hỏi bình chọn'**
  String get pollQuestionLabel;

  /// No description provided for @pollOptionLabel.
  ///
  /// In vi, this message translates to:
  /// **'Phương án'**
  String get pollOptionLabel;

  /// No description provided for @pollOptionPlaceholder.
  ///
  /// In vi, this message translates to:
  /// **'Phương án {number}'**
  String pollOptionPlaceholder(int number);

  /// No description provided for @pollDeleteOption.
  ///
  /// In vi, this message translates to:
  /// **'Xoá phương án'**
  String get pollDeleteOption;

  /// No description provided for @pollAddOption.
  ///
  /// In vi, this message translates to:
  /// **'Thêm phương án'**
  String get pollAddOption;

  /// No description provided for @pollAllowMultiple.
  ///
  /// In vi, this message translates to:
  /// **'Chọn nhiều phương án'**
  String get pollAllowMultiple;

  /// No description provided for @pollAllowSingle.
  ///
  /// In vi, this message translates to:
  /// **'Chọn một phương án'**
  String get pollAllowSingle;

  /// No description provided for @pollDetailTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiết bình chọn'**
  String get pollDetailTitle;

  /// No description provided for @pollNoVotersYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có ai bình chọn'**
  String get pollNoVotersYet;

  /// No description provided for @pollVoterCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} người đã bình chọn'**
  String pollVoterCount(int count);

  /// No description provided for @pollVoterSelectionSummary.
  ///
  /// In vi, this message translates to:
  /// **'{voters} người đã bình chọn · {selections} lượt chọn'**
  String pollVoterSelectionSummary(int voters, int selections);

  /// No description provided for @pollOptionsHeader.
  ///
  /// In vi, this message translates to:
  /// **'Tuỳ chọn bình chọn'**
  String get pollOptionsHeader;

  /// No description provided for @pollViewVotes.
  ///
  /// In vi, this message translates to:
  /// **'Xem bình chọn'**
  String get pollViewVotes;

  /// No description provided for @pollViewDetails.
  ///
  /// In vi, this message translates to:
  /// **'Xem chi tiết'**
  String get pollViewDetails;

  /// No description provided for @pollUnpin.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ ghim bình chọn'**
  String get pollUnpin;

  /// No description provided for @pollPin.
  ///
  /// In vi, this message translates to:
  /// **'Ghim bình chọn'**
  String get pollPin;

  /// No description provided for @pollShareToGroup.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ vào nhóm'**
  String get pollShareToGroup;

  /// No description provided for @pollEnd.
  ///
  /// In vi, this message translates to:
  /// **'Kết thúc bình chọn'**
  String get pollEnd;

  /// No description provided for @pollUserLeftGroup.
  ///
  /// In vi, this message translates to:
  /// **'Người dùng đã rời nhóm'**
  String get pollUserLeftGroup;

  /// No description provided for @pollQuickLike.
  ///
  /// In vi, this message translates to:
  /// **'Thả 👍 nhanh'**
  String get pollQuickLike;

  /// No description provided for @stickerLoadError.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được bộ sticker: {error}'**
  String stickerLoadError(String error);

  /// No description provided for @stickerStoreComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng Kho sticker sẽ sớm ra mắt'**
  String get stickerStoreComingSoon;

  /// No description provided for @stickerRecent.
  ///
  /// In vi, this message translates to:
  /// **'Sticker gần đây'**
  String get stickerRecent;

  /// No description provided for @stickerMinimize.
  ///
  /// In vi, this message translates to:
  /// **'Thu nhỏ'**
  String get stickerMinimize;

  /// No description provided for @stickerExpand.
  ///
  /// In vi, this message translates to:
  /// **'Mở rộng'**
  String get stickerExpand;

  /// No description provided for @stickerSearchHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm sticker'**
  String get stickerSearchHint;

  /// No description provided for @stickerNoRecent.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có sticker gần đây'**
  String get stickerNoRecent;

  /// No description provided for @stickerNoPacks.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có bộ sticker nào'**
  String get stickerNoPacks;

  /// No description provided for @stickerPackEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Bộ này chưa có sticker'**
  String get stickerPackEmpty;

  /// No description provided for @stickerManage.
  ///
  /// In vi, this message translates to:
  /// **'Quản lý sticker'**
  String get stickerManage;

  /// No description provided for @stickerManageComingSoon.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng Quản lý sticker sẽ sớm ra mắt'**
  String get stickerManageComingSoon;

  /// No description provided for @stickerAdd.
  ///
  /// In vi, this message translates to:
  /// **'Thêm sticker'**
  String get stickerAdd;

  /// No description provided for @viewerNoPermission.
  ///
  /// In vi, this message translates to:
  /// **'Bạn không có quyền xem tài liệu này'**
  String get viewerNoPermission;

  /// No description provided for @viewerCannotPreview.
  ///
  /// In vi, this message translates to:
  /// **'Không xem nhanh được tài liệu này'**
  String get viewerCannotPreview;

  /// No description provided for @viewerEmptyFile.
  ///
  /// In vi, this message translates to:
  /// **'(tệp rỗng)'**
  String get viewerEmptyFile;

  /// No description provided for @viewerCsvRowsInfo.
  ///
  /// In vi, this message translates to:
  /// **'Hiển thị {current}/{total} dòng — tải về để xem đầy đủ'**
  String viewerCsvRowsInfo(int current, int total);

  /// No description provided for @videoCannotPlay.
  ///
  /// In vi, this message translates to:
  /// **'Không phát được video này'**
  String get videoCannotPlay;

  /// No description provided for @unreadMessagesCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} tin nhắn chưa đọc'**
  String unreadMessagesCount(int count);

  /// No description provided for @unreadMessagesLabel.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn chưa đọc'**
  String get unreadMessagesLabel;

  /// No description provided for @userIsTyping.
  ///
  /// In vi, this message translates to:
  /// **'{who} đang soạn tin...'**
  String userIsTyping(String who);

  /// No description provided for @usersAreTyping.
  ///
  /// In vi, this message translates to:
  /// **'{count} người đang soạn tin...'**
  String usersAreTyping(int count);

  /// No description provided for @reactionsTitle.
  ///
  /// In vi, this message translates to:
  /// **'Biểu cảm ({count})'**
  String reactionsTitle(int count);

  /// No description provided for @andMoreUsers.
  ///
  /// In vi, this message translates to:
  /// **'và {count} người khác'**
  String andMoreUsers(int count);

  /// No description provided for @replyingTo.
  ///
  /// In vi, this message translates to:
  /// **'Đang trả lời {name}'**
  String replyingTo(String name);

  /// No description provided for @cancelReply.
  ///
  /// In vi, this message translates to:
  /// **'Huỷ trả lời'**
  String get cancelReply;

  /// No description provided for @forwardTag.
  ///
  /// In vi, this message translates to:
  /// **'[Đã chuyển tiếp]'**
  String get forwardTag;

  /// No description provided for @forwardSuccessCount.
  ///
  /// In vi, this message translates to:
  /// **'Đã chuyển tiếp tới {count} cuộc trò chuyện'**
  String forwardSuccessCount(int count);

  /// No description provided for @forwardError.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển tiếp lỗi: {error}'**
  String forwardError(String error);

  /// No description provided for @forwardTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển tiếp tin nhắn'**
  String get forwardTitle;

  /// No description provided for @forwardCountTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển tiếp {count} tin nhắn'**
  String forwardCountTitle(int count);

  /// No description provided for @addNoteHint.
  ///
  /// In vi, this message translates to:
  /// **'Thêm lời nhắn...'**
  String get addNoteHint;

  /// No description provided for @forwardIncludeCaption.
  ///
  /// In vi, this message translates to:
  /// **'Đính kèm mô tả'**
  String get forwardIncludeCaption;

  /// No description provided for @forwardImagesTitle.
  ///
  /// In vi, this message translates to:
  /// **'{count, plural, =1{Chia sẻ hình ảnh} other{Chia sẻ {count} hình ảnh}}'**
  String forwardImagesTitle(int count);

  /// No description provided for @shareSystemTitle.
  ///
  /// In vi, this message translates to:
  /// **'Nhận chia sẻ từ hệ thống'**
  String get shareSystemTitle;

  /// No description provided for @shareUploadingProgress.
  ///
  /// In vi, this message translates to:
  /// **'Đang tải lên tệp {current}/{total}...'**
  String shareUploadingProgress(int current, int total);

  /// No description provided for @sharePreparing.
  ///
  /// In vi, this message translates to:
  /// **'Đang chuẩn bị...'**
  String get sharePreparing;

  /// No description provided for @shareFailedAll.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ thất bại tới mọi người nhận'**
  String get shareFailedAll;

  /// No description provided for @shareSuccessCount.
  ///
  /// In vi, this message translates to:
  /// **'Đã chia sẻ tới {count} người nhận'**
  String shareSuccessCount(int count);

  /// No description provided for @shareSearchRecipient.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm người nhận...'**
  String get shareSearchRecipient;

  /// No description provided for @searchNoResultsFor.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy ai khớp với \"{query}\"'**
  String searchNoResultsFor(String query);

  /// No description provided for @searchAllFileTypes.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả loại file'**
  String get searchAllFileTypes;

  /// No description provided for @timeDaysAgo.
  ///
  /// In vi, this message translates to:
  /// **'{count} ngày'**
  String timeDaysAgo(int count);

  /// No description provided for @licenseExpiredAlert.
  ///
  /// In vi, this message translates to:
  /// **'Bản quyền hệ thống đã hết hạn. Hệ thống sẽ ngừng hoạt động sau {deadline} nữa. Vui lòng liên hệ quản trị viên để gia hạn.'**
  String licenseExpiredAlert(String deadline);

  /// No description provided for @licenseWillExpireAlert.
  ///
  /// In vi, this message translates to:
  /// **'Bản quyền hệ thống sẽ hết hạn {remaining}. Vui lòng liên hệ quản trị viên để gia hạn.'**
  String licenseWillExpireAlert(String remaining);

  /// No description provided for @licenseSystemStopped.
  ///
  /// In vi, this message translates to:
  /// **'Hệ thống đã ngừng hoạt động'**
  String get licenseSystemStopped;

  /// No description provided for @hideNotification.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn thông báo'**
  String get hideNotification;

  /// No description provided for @updateProfileSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật thông tin cá nhân thành công'**
  String get updateProfileSuccess;

  /// No description provided for @updateProfileFailed.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật thất bại: {error}'**
  String updateProfileFailed(String error);

  /// No description provided for @updateProfileTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật thông tin'**
  String get updateProfileTitle;

  /// No description provided for @displayNameRequired.
  ///
  /// In vi, this message translates to:
  /// **'Tên hiển thị *'**
  String get displayNameRequired;

  /// No description provided for @displayNameEmptyError.
  ///
  /// In vi, this message translates to:
  /// **'Tên hiển thị không được để trống'**
  String get displayNameEmptyError;

  /// No description provided for @sysNotifications.
  ///
  /// In vi, this message translates to:
  /// **'Thông báo hệ thống'**
  String get sysNotifications;

  /// No description provided for @sysNotificationsDesc.
  ///
  /// In vi, this message translates to:
  /// **'Nhận thông báo khi có tin nhắn gửi đến.'**
  String get sysNotificationsDesc;

  /// No description provided for @assigneeRequired.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng chọn người thực hiện'**
  String get assigneeRequired;

  /// No description provided for @searchAssigneeHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm theo tên hoặc username...'**
  String get searchAssigneeHint;

  /// No description provided for @selectedAssignee.
  ///
  /// In vi, this message translates to:
  /// **'Đã chọn: {name}'**
  String selectedAssignee(String name);

  /// No description provided for @selectDueDate.
  ///
  /// In vi, this message translates to:
  /// **'Chọn hạn hoàn thành...'**
  String get selectDueDate;

  /// No description provided for @dueDateLabel.
  ///
  /// In vi, this message translates to:
  /// **'Hạn: {date}'**
  String dueDateLabel(String date);

  /// No description provided for @meetingEndTimeAfterStart.
  ///
  /// In vi, this message translates to:
  /// **'Thời gian kết thúc phải sau thời gian bắt đầu'**
  String get meetingEndTimeAfterStart;

  /// No description provided for @inviteParticipants.
  ///
  /// In vi, this message translates to:
  /// **'Mời thành viên tham gia'**
  String get inviteParticipants;

  /// No description provided for @searchParticipantsHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm và thêm người tham gia...'**
  String get searchParticipantsHint;

  /// No description provided for @meetingCreator.
  ///
  /// In vi, this message translates to:
  /// **'Người tạo cuộc họp'**
  String get meetingCreator;

  /// No description provided for @invalidFilePath.
  ///
  /// In vi, this message translates to:
  /// **'Đường dẫn tệp không hợp lệ'**
  String get invalidFilePath;

  /// No description provided for @downloadingFile.
  ///
  /// In vi, this message translates to:
  /// **'Đang tải tệp xuống...'**
  String get downloadingFile;

  /// No description provided for @downloadingFileNamed.
  ///
  /// In vi, this message translates to:
  /// **'Đang tải {fileName}'**
  String downloadingFileNamed(String fileName);

  /// No description provided for @downloadCancelled.
  ///
  /// In vi, this message translates to:
  /// **'Đã huỷ tải tệp'**
  String get downloadCancelled;

  /// No description provided for @downloadFileFailed.
  ///
  /// In vi, this message translates to:
  /// **'Tải tệp xuống thất bại: {error}'**
  String downloadFileFailed(String error);

  /// No description provided for @fileSavedSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã lưu tệp thành công'**
  String get fileSavedSuccess;

  /// No description provided for @selectSaveDirectory.
  ///
  /// In vi, this message translates to:
  /// **'Chọn thư mục lưu tệp tin'**
  String get selectSaveDirectory;

  /// No description provided for @saveFileDialogTitle.
  ///
  /// In vi, this message translates to:
  /// **'Lưu tệp về máy'**
  String get saveFileDialogTitle;

  /// No description provided for @fileSavedTo.
  ///
  /// In vi, this message translates to:
  /// **'Đã lưu {fileName}'**
  String fileSavedTo(String fileName);

  /// No description provided for @fileDownloadedToDownloads.
  ///
  /// In vi, this message translates to:
  /// **'Đã tải xong {fileName} — xem trong thư mục Tải xuống'**
  String fileDownloadedToDownloads(String fileName);

  /// No description provided for @fileDownloadedToFilesApp.
  ///
  /// In vi, this message translates to:
  /// **'Đã tải xong {fileName} — xem trong ứng dụng Tệp'**
  String fileDownloadedToFilesApp(String fileName);

  /// No description provided for @openContainingFolder.
  ///
  /// In vi, this message translates to:
  /// **'Mở thư mục'**
  String get openContainingFolder;

  /// No description provided for @openFolderFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được thư mục chứa tệp'**
  String get openFolderFailed;

  /// No description provided for @openAppTitle.
  ///
  /// In vi, this message translates to:
  /// **'Mở ViVi Chat'**
  String get openAppTitle;

  /// No description provided for @exit.
  ///
  /// In vi, this message translates to:
  /// **'Thoát'**
  String get exit;

  /// No description provided for @recalledMessage.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn đã được thu hồi'**
  String get recalledMessage;

  /// No description provided for @groupBoard.
  ///
  /// In vi, this message translates to:
  /// **'Bảng tin nhóm'**
  String get groupBoard;

  /// No description provided for @conversationBoard.
  ///
  /// In vi, this message translates to:
  /// **'Bảng tin hội thoại'**
  String get conversationBoard;

  /// No description provided for @reminderBoard.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc hẹn'**
  String get reminderBoard;

  /// No description provided for @pinnedNotesPolls.
  ///
  /// In vi, this message translates to:
  /// **'Ghim, ghi chú, bình chọn'**
  String get pinnedNotesPolls;

  /// No description provided for @groupMembers.
  ///
  /// In vi, this message translates to:
  /// **'Thành viên nhóm'**
  String get groupMembers;

  /// No description provided for @unmuteSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã bỏ tắt thông báo'**
  String get unmuteSuccess;

  /// No description provided for @muteGroupSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt thông báo nhóm'**
  String get muteGroupSuccess;

  /// No description provided for @adminOnlyAddMember.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ quản trị viên mới có quyền thêm thành viên'**
  String get adminOnlyAddMember;

  /// No description provided for @leaveGroupConfirmTitle.
  ///
  /// In vi, this message translates to:
  /// **'Rời nhóm'**
  String get leaveGroupConfirmTitle;

  /// No description provided for @leaveGroupConfirmMessage.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc muốn rời nhóm này? Bạn sẽ không nhận được tin mới từ nhóm sau khi rời.'**
  String get leaveGroupConfirmMessage;

  /// No description provided for @leaveGroupSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã rời nhóm'**
  String get leaveGroupSuccess;

  /// No description provided for @leaveGroupFailed.
  ///
  /// In vi, this message translates to:
  /// **'Rời nhóm thất bại: {error}'**
  String leaveGroupFailed(String error);

  /// No description provided for @mutedStatus.
  ///
  /// In vi, this message translates to:
  /// **'Đang tắt'**
  String get mutedStatus;

  /// No description provided for @muteNotifications.
  ///
  /// In vi, this message translates to:
  /// **'Tắt thông báo'**
  String get muteNotifications;

  /// No description provided for @addMemberButton.
  ///
  /// In vi, this message translates to:
  /// **'Thêm\nthành viên'**
  String get addMemberButton;

  /// No description provided for @manageGroupButton.
  ///
  /// In vi, this message translates to:
  /// **'Quản lý\nnhóm'**
  String get manageGroupButton;

  /// No description provided for @leaveGroupButton.
  ///
  /// In vi, this message translates to:
  /// **'Rời nhóm'**
  String get leaveGroupButton;

  /// No description provided for @renameGroupSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đã đổi tên nhóm'**
  String get renameGroupSuccess;

  /// No description provided for @renameGroupFailed.
  ///
  /// In vi, this message translates to:
  /// **'Đổi tên thất bại: {error}'**
  String renameGroupFailed(String error);

  /// No description provided for @changeAlias.
  ///
  /// In vi, this message translates to:
  /// **'Đổi biệt danh'**
  String get changeAlias;

  /// No description provided for @createGroupWith.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhóm với {name}'**
  String createGroupWith(String name);

  /// No description provided for @searchMessages.
  ///
  /// In vi, this message translates to:
  /// **'Tìm\ntin nhắn'**
  String get searchMessages;

  /// No description provided for @changeBackground.
  ///
  /// In vi, this message translates to:
  /// **'Đổi\nhình nền'**
  String get changeBackground;

  /// No description provided for @unmute.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ tắt tiếng'**
  String get unmute;

  /// No description provided for @mute.
  ///
  /// In vi, this message translates to:
  /// **'Tắt tiếng'**
  String get mute;

  /// No description provided for @createPollButton.
  ///
  /// In vi, this message translates to:
  /// **'Tạo bình chọn'**
  String get createPollButton;

  /// No description provided for @createNoteButton.
  ///
  /// In vi, this message translates to:
  /// **'Tạo ghi chú'**
  String get createNoteButton;

  /// No description provided for @boardTabAll.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả'**
  String get boardTabAll;

  /// No description provided for @boardTabPinned.
  ///
  /// In vi, this message translates to:
  /// **'Tin đã ghim'**
  String get boardTabPinned;

  /// No description provided for @boardTabNote.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú'**
  String get boardTabNote;

  /// No description provided for @boardTabPoll.
  ///
  /// In vi, this message translates to:
  /// **'Bình chọn'**
  String get boardTabPoll;

  /// No description provided for @boardEmptyAll.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có nội dung nào trong bảng tin'**
  String get boardEmptyAll;

  /// No description provided for @boardEmptyPinned.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tin nhắn nào được ghim'**
  String get boardEmptyPinned;

  /// No description provided for @boardEmptyNote.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có ghi chú nào'**
  String get boardEmptyNote;

  /// No description provided for @boardEmptyPoll.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có bình chọn nào'**
  String get boardEmptyPoll;

  /// No description provided for @boardLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được bảng tin'**
  String get boardLoadFailed;

  /// No description provided for @userHasLeft.
  ///
  /// In vi, this message translates to:
  /// **'Người dùng đã rời nhóm'**
  String get userHasLeft;

  /// No description provided for @pinnedMessageTag.
  ///
  /// In vi, this message translates to:
  /// **'Tin đã ghim'**
  String get pinnedMessageTag;

  /// No description provided for @noteTag.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú'**
  String get noteTag;

  /// No description provided for @viewMessage.
  ///
  /// In vi, this message translates to:
  /// **'Xem tin nhắn'**
  String get viewMessage;

  /// No description provided for @noteOptions.
  ///
  /// In vi, this message translates to:
  /// **'Tuỳ chọn ghi chú'**
  String get noteOptions;

  /// No description provided for @editLabel.
  ///
  /// In vi, this message translates to:
  /// **'Sửa'**
  String get editLabel;

  /// No description provided for @pinNote.
  ///
  /// In vi, this message translates to:
  /// **'Ghim ghi chú'**
  String get pinNote;

  /// No description provided for @unpinNote.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ ghim'**
  String get unpinNote;

  /// No description provided for @deleteLabel.
  ///
  /// In vi, this message translates to:
  /// **'Xoá'**
  String get deleteLabel;

  /// No description provided for @editedLabel.
  ///
  /// In vi, this message translates to:
  /// **'đã chỉnh sửa'**
  String get editedLabel;

  /// No description provided for @timeToday.
  ///
  /// In vi, this message translates to:
  /// **'Hôm nay'**
  String get timeToday;

  /// No description provided for @timeAt.
  ///
  /// In vi, this message translates to:
  /// **'lúc'**
  String get timeAt;

  /// No description provided for @photoTag.
  ///
  /// In vi, this message translates to:
  /// **'[Hình ảnh]'**
  String get photoTag;

  /// No description provided for @videoTag.
  ///
  /// In vi, this message translates to:
  /// **'[Video]'**
  String get videoTag;

  /// No description provided for @fileTag.
  ///
  /// In vi, this message translates to:
  /// **'[Tệp đính kèm]'**
  String get fileTag;

  /// No description provided for @stickerTag.
  ///
  /// In vi, this message translates to:
  /// **'[Nhãn dán]'**
  String get stickerTag;

  /// No description provided for @locationTag.
  ///
  /// In vi, this message translates to:
  /// **'[Vị trí]'**
  String get locationTag;

  /// No description provided for @messageTag.
  ///
  /// In vi, this message translates to:
  /// **'[Tin nhắn]'**
  String get messageTag;

  /// No description provided for @createNew.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mới'**
  String get createNew;

  /// No description provided for @noTextsShared.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tin nhắn văn bản nào'**
  String get noTextsShared;

  /// No description provided for @noVoicesShared.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tin nhắn thoại nào'**
  String get noVoicesShared;

  /// No description provided for @noRemindersShared.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có nhắc hẹn nào trong hội thoại này'**
  String get noRemindersShared;

  /// No description provided for @noFilesCategoryMatch.
  ///
  /// In vi, this message translates to:
  /// **'Không có tệp nào thuộc nhóm \"{category}\"'**
  String noFilesCategoryMatch(String category);

  /// No description provided for @sessionNotSavedTitle.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu được đăng nhập trên máy này'**
  String get sessionNotSavedTitle;

  /// No description provided for @sessionNotSavedBody.
  ///
  /// In vi, this message translates to:
  /// **'Bạn vẫn dùng bình thường lúc này, nhưng khi đóng ứng dụng sẽ phải đăng nhập lại từ đầu. Nguyên nhân thường gặp: phần mềm diệt virus hoặc chính sách bảo mật của công ty không cho ứng dụng ghi tệp đăng nhập trên máy này.'**
  String get sessionNotSavedBody;

  /// No description provided for @sessionNotSavedErrorCode.
  ///
  /// In vi, this message translates to:
  /// **'Mã lỗi: {code}'**
  String sessionNotSavedErrorCode(String code);

  /// No description provided for @sessionNotSavedLogHint.
  ///
  /// In vi, this message translates to:
  /// **'Gửi tệp nhật ký này cho bộ phận kỹ thuật:'**
  String get sessionNotSavedLogHint;

  /// No description provided for @sessionNotSavedCopyLog.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép đường dẫn'**
  String get sessionNotSavedCopyLog;

  /// No description provided for @sessionNotSavedCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép đường dẫn tệp nhật ký'**
  String get sessionNotSavedCopied;

  /// No description provided for @sessionNotSavedDismiss.
  ///
  /// In vi, this message translates to:
  /// **'Đã hiểu'**
  String get sessionNotSavedDismiss;

  /// No description provided for @connectionBlameClient.
  ///
  /// In vi, this message translates to:
  /// **'Do mạng của bạn'**
  String get connectionBlameClient;

  /// No description provided for @connectionBlameServer.
  ///
  /// In vi, this message translates to:
  /// **'Do máy chủ'**
  String get connectionBlameServer;

  /// No description provided for @connectionBlameUndetermined.
  ///
  /// In vi, this message translates to:
  /// **'Chưa xác định được nguyên nhân'**
  String get connectionBlameUndetermined;

  /// No description provided for @connectionDeviceOfflineTitle.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị của bạn đang không có mạng'**
  String get connectionDeviceOfflineTitle;

  /// No description provided for @connectionDeviceOfflineHint.
  ///
  /// In vi, this message translates to:
  /// **'Hãy bật Wi-Fi hoặc dữ liệu di động, rồi thử lại.'**
  String get connectionDeviceOfflineHint;

  /// No description provided for @connectionNetworkBrokenTitle.
  ///
  /// In vi, this message translates to:
  /// **'Mạng của bạn không tới được máy chủ'**
  String get connectionNetworkBrokenTitle;

  /// No description provided for @connectionNetworkBrokenHint.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị có mạng nhưng không tìm được đường tới máy chủ. Hãy kiểm tra Wi-Fi, VPN hoặc DNS.'**
  String get connectionNetworkBrokenHint;

  /// No description provided for @connectionServerUnavailableTitle.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ đang không phản hồi'**
  String get connectionServerUnavailableTitle;

  /// No description provided for @connectionServerUnavailableHint.
  ///
  /// In vi, this message translates to:
  /// **'Mạng của bạn vẫn tốt — máy chủ mới là bên đang ngừng phục vụ. Vui lòng báo quản trị viên hệ thống.'**
  String get connectionServerUnavailableHint;

  /// No description provided for @connectionServerDegradedTitle.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ đang gặp sự cố'**
  String get connectionServerDegradedTitle;

  /// No description provided for @connectionServerDegradedHint.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ có trả lời nhưng một thành phần bên trong đang hỏng. Vui lòng báo quản trị viên hệ thống.'**
  String get connectionServerDegradedHint;

  /// No description provided for @connectionRealtimeUnavailableTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn tức thời đang gián đoạn'**
  String get connectionRealtimeUnavailableTitle;

  /// No description provided for @connectionRealtimeUnavailableHint.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ vẫn tốt nhưng máy này không mở được kênh tin nhắn tức thời — thường do tường lửa hoặc proxy chặn. Tin nhắn mới có thể đến chậm.'**
  String get connectionRealtimeUnavailableHint;

  /// No description provided for @connectionSlowLinkTitle.
  ///
  /// In vi, this message translates to:
  /// **'Mạng chậm hoặc chập chờn'**
  String get connectionSlowLinkTitle;

  /// No description provided for @connectionSlowLinkHint.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ vẫn trả lời được nhưng đường truyền tới máy này rất chậm hoặc hay đứt quãng. Tin nhắn có thể đến trễ. Thử đổi sang Wi-Fi khác hoặc di chuyển tới chỗ sóng tốt hơn.'**
  String get connectionSlowLinkHint;

  /// No description provided for @connectionBlameLikelyNetwork.
  ///
  /// In vi, this message translates to:
  /// **'Nhiều khả năng do đường truyền'**
  String get connectionBlameLikelyNetwork;

  /// No description provided for @connectionUndeterminedTitle.
  ///
  /// In vi, this message translates to:
  /// **'Không kết nối được tới máy chủ'**
  String get connectionUndeterminedTitle;

  /// No description provided for @connectionUndeterminedHint.
  ///
  /// In vi, this message translates to:
  /// **'Yêu cầu gửi đi không có hồi đáp nên chưa thể khẳng định lỗi ở phía bạn hay phía máy chủ.'**
  String get connectionUndeterminedHint;

  /// No description provided for @connectionDetailsTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiết kết nối'**
  String get connectionDetailsTitle;

  /// No description provided for @connectionCheckDevice.
  ///
  /// In vi, this message translates to:
  /// **'Mạng của thiết bị'**
  String get connectionCheckDevice;

  /// No description provided for @connectionCheckServer.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ trả lời'**
  String get connectionCheckServer;

  /// No description provided for @connectionCheckDatabase.
  ///
  /// In vi, this message translates to:
  /// **'Cơ sở dữ liệu máy chủ'**
  String get connectionCheckDatabase;

  /// No description provided for @connectionCheckRealtime.
  ///
  /// In vi, this message translates to:
  /// **'Kênh tin nhắn tức thời'**
  String get connectionCheckRealtime;

  /// No description provided for @connectionCheckOk.
  ///
  /// In vi, this message translates to:
  /// **'Bình thường'**
  String get connectionCheckOk;

  /// No description provided for @connectionCheckFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không đạt'**
  String get connectionCheckFailed;

  /// No description provided for @connectionCheckUnknown.
  ///
  /// In vi, this message translates to:
  /// **'Chưa rõ'**
  String get connectionCheckUnknown;

  /// No description provided for @connectionRecheck.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra lại'**
  String get connectionRecheck;

  /// No description provided for @connectionChecking.
  ///
  /// In vi, this message translates to:
  /// **'Đang kiểm tra…'**
  String get connectionChecking;

  /// No description provided for @connectionTechnicalDetail.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiết kỹ thuật'**
  String get connectionTechnicalDetail;

  /// No description provided for @connectionLastChecked.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra lúc {time}'**
  String connectionLastChecked(String time);

  /// No description provided for @connectionHttpStatus.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ trả mã HTTP {status}'**
  String connectionHttpStatus(int status);

  /// No description provided for @connectionLatency.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ trả lời sau {ms} ms'**
  String connectionLatency(int ms);

  /// No description provided for @deviceFilePickerTitle.
  ///
  /// In vi, this message translates to:
  /// **'Gần đây'**
  String get deviceFilePickerTitle;

  /// No description provided for @deviceFilePickerSearchHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm'**
  String get deviceFilePickerSearchHint;

  /// No description provided for @deviceFilePickerSend.
  ///
  /// In vi, this message translates to:
  /// **'Gửi ({count})'**
  String deviceFilePickerSend(int count);

  /// No description provided for @deviceFilePickerSelectAll.
  ///
  /// In vi, this message translates to:
  /// **'Chọn tất cả'**
  String get deviceFilePickerSelectAll;

  /// No description provided for @deviceFilePickerDeselectAll.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ chọn'**
  String get deviceFilePickerDeselectAll;

  /// No description provided for @deviceFilePickerBrowseMore.
  ///
  /// In vi, this message translates to:
  /// **'Duyệt thêm…'**
  String get deviceFilePickerBrowseMore;

  /// No description provided for @deviceFilePickerEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tệp nào'**
  String get deviceFilePickerEmpty;

  /// No description provided for @deviceFilePickerNoResults.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy tệp'**
  String get deviceFilePickerNoResults;

  /// No description provided for @deviceFilePickerLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được danh sách tệp'**
  String get deviceFilePickerLoadFailed;

  /// No description provided for @deviceFilePickerLimitReached.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ gửi tối đa {max} tệp mỗi lần'**
  String deviceFilePickerLimitReached(int max);

  /// No description provided for @deviceFilePickerGridView.
  ///
  /// In vi, this message translates to:
  /// **'Dạng lưới'**
  String get deviceFilePickerGridView;

  /// No description provided for @deviceFilePickerListView.
  ///
  /// In vi, this message translates to:
  /// **'Dạng danh sách'**
  String get deviceFilePickerListView;

  /// No description provided for @fileAccessExplainerTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cho phép truy cập tệp'**
  String get fileAccessExplainerTitle;

  /// No description provided for @fileAccessExplainerBody.
  ///
  /// In vi, this message translates to:
  /// **'Để hiện các tệp gần đây trên máy và gửi nhanh, ứng dụng cần quyền \"Truy cập tất cả tệp\". Ứng dụng chỉ đọc nội dung những tệp bạn chọn gửi.'**
  String get fileAccessExplainerBody;

  /// No description provided for @fileAccessExplainerAllow.
  ///
  /// In vi, this message translates to:
  /// **'Bật quyền'**
  String get fileAccessExplainerAllow;

  /// No description provided for @fileAccessExplainerUseSystemPicker.
  ///
  /// In vi, this message translates to:
  /// **'Dùng trình chọn của máy'**
  String get fileAccessExplainerUseSystemPicker;

  /// No description provided for @fileAccessExplainerDontAskAgain.
  ///
  /// In vi, this message translates to:
  /// **'Không hỏi lại'**
  String get fileAccessExplainerDontAskAgain;

  /// No description provided for @errGeneric.
  ///
  /// In vi, this message translates to:
  /// **'Đã có lỗi xảy ra, vui lòng thử lại'**
  String get errGeneric;

  /// No description provided for @errNetwork.
  ///
  /// In vi, this message translates to:
  /// **'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại'**
  String get errNetwork;

  /// No description provided for @errTimeout.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ phản hồi quá lâu, vui lòng thử lại'**
  String get errTimeout;

  /// No description provided for @errServer.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ đang bận hoặc gặp sự cố, vui lòng thử lại sau'**
  String get errServer;

  /// No description provided for @errSessionExpired.
  ///
  /// In vi, this message translates to:
  /// **'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại'**
  String get errSessionExpired;

  /// No description provided for @errForbidden.
  ///
  /// In vi, this message translates to:
  /// **'Bạn không có quyền thực hiện thao tác này'**
  String get errForbidden;

  /// No description provided for @errNotFound.
  ///
  /// In vi, this message translates to:
  /// **'Nội dung không còn tồn tại'**
  String get errNotFound;

  /// No description provided for @errPayloadTooLarge.
  ///
  /// In vi, this message translates to:
  /// **'Tệp vượt quá dung lượng cho phép'**
  String get errPayloadTooLarge;

  /// No description provided for @errTooManyRequests.
  ///
  /// In vi, this message translates to:
  /// **'Bạn thao tác quá nhanh, vui lòng thử lại sau ít phút'**
  String get errTooManyRequests;

  /// No description provided for @errWidgetFailed.
  ///
  /// In vi, this message translates to:
  /// **'Phần này chưa hiển thị được.\nHãy thử mở lại hoặc khởi động lại ứng dụng.'**
  String get errWidgetFailed;

  /// No description provided for @previewFile.
  ///
  /// In vi, this message translates to:
  /// **'[Tài liệu]'**
  String get previewFile;

  /// No description provided for @previewAudio.
  ///
  /// In vi, this message translates to:
  /// **'[Tin nhắn thoại]'**
  String get previewAudio;

  /// No description provided for @previewSticker.
  ///
  /// In vi, this message translates to:
  /// **'[Sticker]'**
  String get previewSticker;

  /// No description provided for @previewContact.
  ///
  /// In vi, this message translates to:
  /// **'[Danh thiếp]'**
  String get previewContact;

  /// No description provided for @previewPoll.
  ///
  /// In vi, this message translates to:
  /// **'[Bình chọn]'**
  String get previewPoll;

  /// No description provided for @previewAppointment.
  ///
  /// In vi, this message translates to:
  /// **'[Lịch hẹn]'**
  String get previewAppointment;

  /// No description provided for @previewCall.
  ///
  /// In vi, this message translates to:
  /// **'[Cuộc gọi]'**
  String get previewCall;

  /// No description provided for @previewMedia.
  ///
  /// In vi, this message translates to:
  /// **'[Phương tiện]'**
  String get previewMedia;

  /// No description provided for @storageKindImage.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh'**
  String get storageKindImage;

  /// No description provided for @storageKindVideo.
  ///
  /// In vi, this message translates to:
  /// **'Video'**
  String get storageKindVideo;

  /// No description provided for @storageKindFile.
  ///
  /// In vi, this message translates to:
  /// **'Tệp'**
  String get storageKindFile;

  /// No description provided for @adminFilterLocked.
  ///
  /// In vi, this message translates to:
  /// **'Đã khoá'**
  String get adminFilterLocked;

  /// No description provided for @callOngoingTitle.
  ///
  /// In vi, this message translates to:
  /// **'Đang trong cuộc gọi'**
  String get callOngoingTitle;

  /// No description provided for @callOngoingVideo.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi video đang diễn ra'**
  String get callOngoingVideo;

  /// No description provided for @callOngoingVoice.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi thoại đang diễn ra'**
  String get callOngoingVoice;

  /// No description provided for @callOngoingChannelName.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi đang diễn ra'**
  String get callOngoingChannelName;

  /// No description provided for @callOngoingChannelDesc.
  ///
  /// In vi, this message translates to:
  /// **'Giữ cuộc gọi hoạt động khi màn hình tắt'**
  String get callOngoingChannelDesc;

  /// No description provided for @callKindVideo.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi video'**
  String get callKindVideo;

  /// No description provided for @callKindVoice.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi thoại'**
  String get callKindVoice;

  /// No description provided for @incomingCall.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi đến'**
  String get incomingCall;

  /// No description provided for @missedCall.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi nhỡ'**
  String get missedCall;

  /// No description provided for @answer.
  ///
  /// In vi, this message translates to:
  /// **'Nghe'**
  String get answer;

  /// No description provided for @notifChannelMessagesSilent.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn (không âm thanh)'**
  String get notifChannelMessagesSilent;

  /// No description provided for @notifChannelMessagesDesc.
  ///
  /// In vi, this message translates to:
  /// **'Thông báo tin nhắn trò chuyện mới'**
  String get notifChannelMessagesDesc;

  /// No description provided for @notifChannelMessagesSilentDesc.
  ///
  /// In vi, this message translates to:
  /// **'Thông báo tin nhắn khi bạn đã tắt âm thanh trong Cài đặt'**
  String get notifChannelMessagesSilentDesc;

  /// No description provided for @notifSenderAvatarAlt.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh đại diện người gửi'**
  String get notifSenderAvatarAlt;

  /// No description provided for @newMessage.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn mới'**
  String get newMessage;

  /// No description provided for @unnamedSource.
  ///
  /// In vi, this message translates to:
  /// **'Không tên'**
  String get unnamedSource;

  /// No description provided for @downloadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Tải tệp xuống thất bại: {error}'**
  String downloadFailed(String error);

  /// No description provided for @savedFileName.
  ///
  /// In vi, this message translates to:
  /// **'Đã lưu {name}'**
  String savedFileName(String name);

  /// No description provided for @cannotDownloadFile.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được tệp'**
  String get cannotDownloadFile;

  /// No description provided for @cannotLoadTextFile.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được nội dung tệp văn bản'**
  String get cannotLoadTextFile;

  /// No description provided for @appointmentNotificationTitle.
  ///
  /// In vi, this message translates to:
  /// **'⏰ Nhắc hẹn'**
  String get appointmentNotificationTitle;

  /// No description provided for @unknownMember.
  ///
  /// In vi, this message translates to:
  /// **'Thành viên'**
  String get unknownMember;

  /// No description provided for @mentionedPrefix.
  ///
  /// In vi, this message translates to:
  /// **'[@Nhắc đến] '**
  String get mentionedPrefix;

  /// No description provided for @newGroup.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm mới'**
  String get newGroup;

  /// No description provided for @youWereAddedToGroup.
  ///
  /// In vi, this message translates to:
  /// **'Đã thêm bạn vào nhóm'**
  String get youWereAddedToGroup;

  /// No description provided for @callEnded.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi đã kết thúc'**
  String get callEnded;

  /// No description provided for @callNoAnswer.
  ///
  /// In vi, this message translates to:
  /// **'Không trả lời'**
  String get callNoAnswer;

  /// No description provided for @groupCreated.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm đã được tạo'**
  String get groupCreated;

  /// No description provided for @outboxLegacyFailure.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn chưa gửi được'**
  String get outboxLegacyFailure;

  /// No description provided for @outboxExpired.
  ///
  /// In vi, this message translates to:
  /// **'Không gửi được trong 24 giờ'**
  String get outboxExpired;

  /// No description provided for @sendFailedGeneric.
  ///
  /// In vi, this message translates to:
  /// **'Không gửi được tin nhắn'**
  String get sendFailedGeneric;

  /// No description provided for @sendFailedLocalFileMissing.
  ///
  /// In vi, this message translates to:
  /// **'Không còn tệp trên máy — hãy chọn lại tệp'**
  String get sendFailedLocalFileMissing;

  /// No description provided for @roomSettingsSaveFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu được cài đặt nhóm, vui lòng thử lại'**
  String get roomSettingsSaveFailed;

  /// No description provided for @searchFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm được: {error}'**
  String searchFailed(String error);

  /// No description provided for @adminScreenTitle.
  ///
  /// In vi, this message translates to:
  /// **'Quản lý nhân viên'**
  String get adminScreenTitle;

  /// No description provided for @adminGrantAdmin.
  ///
  /// In vi, this message translates to:
  /// **'Cấp quyền quản trị'**
  String get adminGrantAdmin;

  /// No description provided for @adminUnlockAccount.
  ///
  /// In vi, this message translates to:
  /// **'Mở khoá tài khoản'**
  String get adminUnlockAccount;

  /// No description provided for @adminRevokeAdminTitle.
  ///
  /// In vi, this message translates to:
  /// **'Thu quyền quản trị?'**
  String get adminRevokeAdminTitle;

  /// No description provided for @adminRevoke.
  ///
  /// In vi, this message translates to:
  /// **'Thu quyền'**
  String get adminRevoke;

  /// No description provided for @adminAccountCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} tài khoản'**
  String adminAccountCount(int count);

  /// No description provided for @adminSearchShortHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm nhân viên...'**
  String get adminSearchShortHint;

  /// No description provided for @adminPaneDescription.
  ///
  /// In vi, this message translates to:
  /// **'Xem danh sách, chỉnh sửa thông tin, phân quyền hoặc khoá tài khoản nhân sự trong hệ thống chat.'**
  String get adminPaneDescription;

  /// No description provided for @adminSearchHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm nhân viên theo tên, tài khoản, phòng ban...'**
  String get adminSearchHint;

  /// No description provided for @adminLoadListFailed.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi tải danh sách: {error}'**
  String adminLoadListFailed(String error);

  /// No description provided for @adminNoMatchingEmployees.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy nhân viên nào phù hợp'**
  String get adminNoMatchingEmployees;

  /// No description provided for @adminNoLockedAccounts.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tài khoản nào bị khoá'**
  String get adminNoLockedAccounts;

  /// No description provided for @adminNoEmployees.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có nhân viên nào'**
  String get adminNoEmployees;

  /// No description provided for @adminColAccount.
  ///
  /// In vi, this message translates to:
  /// **'TÀI KHOẢN / NHÂN VIÊN'**
  String get adminColAccount;

  /// No description provided for @adminColDepartment.
  ///
  /// In vi, this message translates to:
  /// **'PHÒNG BAN'**
  String get adminColDepartment;

  /// No description provided for @adminColJobTitle.
  ///
  /// In vi, this message translates to:
  /// **'CHỨC DANH / VỊ TRÍ'**
  String get adminColJobTitle;

  /// No description provided for @adminColWorkEmail.
  ///
  /// In vi, this message translates to:
  /// **'EMAIL CÔNG VIỆC'**
  String get adminColWorkEmail;

  /// No description provided for @adminColStatus.
  ///
  /// In vi, this message translates to:
  /// **'TRẠNG THÁI'**
  String get adminColStatus;

  /// No description provided for @adminColActions.
  ///
  /// In vi, this message translates to:
  /// **'THAO TÁC'**
  String get adminColActions;

  /// No description provided for @adminEditInfo.
  ///
  /// In vi, this message translates to:
  /// **'Sửa thông tin'**
  String get adminEditInfo;

  /// No description provided for @adminMoreActions.
  ///
  /// In vi, this message translates to:
  /// **'Thao tác khác'**
  String get adminMoreActions;

  /// No description provided for @adminResetPassword.
  ///
  /// In vi, this message translates to:
  /// **'Đặt lại mật khẩu'**
  String get adminResetPassword;

  /// No description provided for @adminRevokeAdmin.
  ///
  /// In vi, this message translates to:
  /// **'Thu quyền quản trị'**
  String get adminRevokeAdmin;

  /// No description provided for @adminLockAccount.
  ///
  /// In vi, this message translates to:
  /// **'Khoá tài khoản'**
  String get adminLockAccount;

  /// No description provided for @adminResetPasswordTitle.
  ///
  /// In vi, this message translates to:
  /// **'Đặt lại mật khẩu?'**
  String get adminResetPasswordTitle;

  /// No description provided for @adminResetPasswordBody.
  ///
  /// In vi, this message translates to:
  /// **'Hệ thống sẽ sinh mật khẩu tạm cho \"{name}\" (@{username}) và hiện ra để bạn đọc lại cho họ.\n\nMật khẩu hiện tại của họ mất hiệu lực ngay, mọi thiết bị bị đăng xuất, và họ buộc phải đổi mật khẩu ở lần đăng nhập kế tiếp.'**
  String adminResetPasswordBody(String name, String username);

  /// No description provided for @adminResetPasswordFailed.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi khi đặt lại mật khẩu'**
  String get adminResetPasswordFailed;

  /// No description provided for @adminGrantAdminTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cấp quyền quản trị?'**
  String get adminGrantAdminTitle;

  /// No description provided for @adminGrantAdminBody.
  ///
  /// In vi, this message translates to:
  /// **'\"{name}\" (@{username}) sẽ quản lý được toàn bộ tài khoản nhân sự, gồm cả việc cấp quyền cho người khác.'**
  String adminGrantAdminBody(String name, String username);

  /// No description provided for @adminRevokeAdminBody.
  ///
  /// In vi, this message translates to:
  /// **'\"{name}\" (@{username}) sẽ mất quyền vào màn quản lý nhân viên ngay lập tức.'**
  String adminRevokeAdminBody(String name, String username);

  /// No description provided for @adminGrant.
  ///
  /// In vi, this message translates to:
  /// **'Cấp quyền'**
  String get adminGrant;

  /// No description provided for @adminGrantedToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã cấp quyền quản trị cho \"{name}\"'**
  String adminGrantedToast(String name);

  /// No description provided for @adminRevokedToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã thu quyền quản trị của \"{name}\"'**
  String adminRevokedToast(String name);

  /// No description provided for @adminChangeRoleFailed.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi khi đổi quyền'**
  String get adminChangeRoleFailed;

  /// No description provided for @adminLockedToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã khoá tài khoản \"{name}\"'**
  String adminLockedToast(String name);

  /// No description provided for @adminLockFailed.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi khi khoá tài khoản'**
  String get adminLockFailed;

  /// No description provided for @adminLockAccountTitle.
  ///
  /// In vi, this message translates to:
  /// **'Khoá tài khoản?'**
  String get adminLockAccountTitle;

  /// No description provided for @adminLockAccountBody.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản \"{name}\" (@{username}) sẽ bị đăng xuất khỏi mọi thiết bị và không đăng nhập được nữa. Lịch sử tin nhắn giữ nguyên, và bạn mở khoá lại được bất cứ lúc nào.'**
  String adminLockAccountBody(String name, String username);

  /// No description provided for @adminCheckingOwnedGroups.
  ///
  /// In vi, this message translates to:
  /// **'Đang kiểm tra nhóm họ đang làm trưởng…'**
  String get adminCheckingOwnedGroups;

  /// No description provided for @adminCheckOwnedGroupsFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không kiểm tra được họ đang làm trưởng nhóm nào. Vẫn khoá được, nhưng hệ thống sẽ tự chọn trưởng nhóm thay cho bạn.'**
  String get adminCheckOwnedGroupsFailed;

  /// No description provided for @adminTransferOwnershipCount.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển quyền trưởng nhóm ({count} nhóm)'**
  String adminTransferOwnershipCount(int count);

  /// No description provided for @adminTransferOwnershipHint.
  ///
  /// In vi, this message translates to:
  /// **'Mở khoá sẽ KHÔNG trả lại quyền này. Chạm vào một nhóm để đổi người.'**
  String get adminTransferOwnershipHint;

  /// No description provided for @adminStrandedRooms.
  ///
  /// In vi, this message translates to:
  /// **'{count} nhóm chỉ còn mình họ nên giữ nguyên trưởng nhóm: {names}.'**
  String adminStrandedRooms(int count, String names);

  /// No description provided for @adminRoomSubtitle.
  ///
  /// In vi, this message translates to:
  /// **'{count} thành viên · {names}'**
  String adminRoomSubtitle(int count, String names);

  /// No description provided for @adminNotChosen.
  ///
  /// In vi, this message translates to:
  /// **'Chưa chọn'**
  String get adminNotChosen;

  /// No description provided for @adminSuccessorLocked.
  ///
  /// In vi, this message translates to:
  /// **'{name} · đang bị khoá'**
  String adminSuccessorLocked(String name);

  /// No description provided for @adminChange.
  ///
  /// In vi, this message translates to:
  /// **'Đổi'**
  String get adminChange;

  /// No description provided for @adminNewOwnerFor.
  ///
  /// In vi, this message translates to:
  /// **'Trưởng nhóm mới cho \"{room}\"'**
  String adminNewOwnerFor(String room);

  /// No description provided for @adminSearchMember.
  ///
  /// In vi, this message translates to:
  /// **'Tìm thành viên'**
  String get adminSearchMember;

  /// No description provided for @adminNoMatch.
  ///
  /// In vi, this message translates to:
  /// **'Không có ai khớp'**
  String get adminNoMatch;

  /// No description provided for @adminCandidateLocked.
  ///
  /// In vi, this message translates to:
  /// **'Đang bị khoá — không thể làm trưởng nhóm'**
  String get adminCandidateLocked;

  /// No description provided for @adminCreateUserSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Tạo tài khoản nhân viên thành công'**
  String get adminCreateUserSuccess;

  /// No description provided for @adminCreateUser.
  ///
  /// In vi, this message translates to:
  /// **'Thêm nhân viên mới'**
  String get adminCreateUser;

  /// No description provided for @adminUsernameLabel.
  ///
  /// In vi, this message translates to:
  /// **'Tên đăng nhập (Username)'**
  String get adminUsernameLabel;

  /// No description provided for @adminUsernameHelper.
  ///
  /// In vi, this message translates to:
  /// **'Nhập chữ thường không dấu, số, dấu gạch dưới'**
  String get adminUsernameHelper;

  /// No description provided for @adminUsernameRequired.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập tên đăng nhập'**
  String get adminUsernameRequired;

  /// No description provided for @adminMin3Chars.
  ///
  /// In vi, this message translates to:
  /// **'Tối thiểu 3 ký tự'**
  String get adminMin3Chars;

  /// No description provided for @adminPasswordHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tối thiểu 8 ký tự'**
  String get adminPasswordHint;

  /// No description provided for @adminPasswordRequired.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập mật khẩu'**
  String get adminPasswordRequired;

  /// No description provided for @adminMin8Chars.
  ///
  /// In vi, this message translates to:
  /// **'Tối thiểu 8 ký tự'**
  String get adminMin8Chars;

  /// No description provided for @adminDisplayNameLabel.
  ///
  /// In vi, this message translates to:
  /// **'Tên hiển thị (Display Name)'**
  String get adminDisplayNameLabel;

  /// No description provided for @adminDisplayNameHint.
  ///
  /// In vi, this message translates to:
  /// **'Ví dụ: Nguyễn Văn A'**
  String get adminDisplayNameHint;

  /// No description provided for @adminDisplayNameRequired.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập tên hiển thị'**
  String get adminDisplayNameRequired;

  /// No description provided for @adminUpdateSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật thông tin thành công'**
  String get adminUpdateSuccess;

  /// No description provided for @adminEditUserTitle.
  ///
  /// In vi, this message translates to:
  /// **'Sửa thông tin: @{username}'**
  String adminEditUserTitle(String username);

  /// No description provided for @adminDepartmentHint.
  ///
  /// In vi, this message translates to:
  /// **'Ví dụ: Kế toán, Nhân sự, Phát triển phần mềm'**
  String get adminDepartmentHint;

  /// No description provided for @adminJobTitleLabel.
  ///
  /// In vi, this message translates to:
  /// **'Chức danh / Vị trí công việc'**
  String get adminJobTitleLabel;

  /// No description provided for @adminJobTitleHint.
  ///
  /// In vi, this message translates to:
  /// **'Ví dụ: Trưởng phòng, Lập trình viên Flutter'**
  String get adminJobTitleHint;

  /// No description provided for @adminWorkEmailLabel.
  ///
  /// In vi, this message translates to:
  /// **'Email công việc'**
  String get adminWorkEmailLabel;

  /// No description provided for @adminWorkEmailHint.
  ///
  /// In vi, this message translates to:
  /// **'Ví dụ: employee@company.com'**
  String get adminWorkEmailHint;

  /// No description provided for @adminInvalidEmail.
  ///
  /// In vi, this message translates to:
  /// **'Định dạng email không hợp lệ'**
  String get adminInvalidEmail;

  /// No description provided for @adminResetPasswordOptional.
  ///
  /// In vi, this message translates to:
  /// **'Đặt lại mật khẩu (Để trống nếu giữ nguyên)'**
  String get adminResetPasswordOptional;

  /// No description provided for @adminResetPasswordMin8.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu đặt lại phải tối thiểu 8 ký tự'**
  String get adminResetPasswordMin8;

  /// No description provided for @saveChanges.
  ///
  /// In vi, this message translates to:
  /// **'Lưu thay đổi'**
  String get saveChanges;

  /// No description provided for @adminUnlockedToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã mở khoá tài khoản \"{name}\"'**
  String adminUnlockedToast(String name);

  /// No description provided for @adminUnlockTitle.
  ///
  /// In vi, this message translates to:
  /// **'Mở khoá tài khoản?'**
  String get adminUnlockTitle;

  /// No description provided for @adminUnlockBody.
  ///
  /// In vi, this message translates to:
  /// **'\"{name}\" (@{username}) sẽ đăng nhập lại được bằng mật khẩu cũ.'**
  String adminUnlockBody(String name, String username);

  /// No description provided for @adminNewPasswordOptional.
  ///
  /// In vi, this message translates to:
  /// **'Đặt mật khẩu mới (không bắt buộc)'**
  String get adminNewPasswordOptional;

  /// No description provided for @adminNewPasswordMin8.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mới phải tối thiểu 8 ký tự'**
  String get adminNewPasswordMin8;

  /// No description provided for @adminUnlock.
  ///
  /// In vi, this message translates to:
  /// **'Mở khoá'**
  String get adminUnlock;

  /// No description provided for @adminPasswordResetDone.
  ///
  /// In vi, this message translates to:
  /// **'Đã đặt lại mật khẩu'**
  String get adminPasswordResetDone;

  /// No description provided for @adminTempPasswordOf.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu tạm của \"{name}\" (@{username}):'**
  String adminTempPasswordOf(String name, String username);

  /// No description provided for @copyAction.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép'**
  String get copyAction;

  /// No description provided for @adminTempPasswordCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép mật khẩu tạm'**
  String get adminTempPasswordCopied;

  /// No description provided for @adminTempPasswordNote.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu này chỉ hiện một lần — đóng hộp thoại là không xem lại được, phải đặt lại lần nữa. Nhân viên sẽ buộc phải đổi mật khẩu ngay khi đăng nhập.'**
  String get adminTempPasswordNote;

  /// No description provided for @currentPasswordRequired.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập mật khẩu hiện tại'**
  String get currentPasswordRequired;

  /// No description provided for @sessionEndedPasswordChanged.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu đã được thay đổi'**
  String get sessionEndedPasswordChanged;

  /// No description provided for @sessionEndedPasswordReset.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu đã được đặt lại'**
  String get sessionEndedPasswordReset;

  /// No description provided for @sessionEndedDeviceLimit.
  ///
  /// In vi, this message translates to:
  /// **'Đã đăng nhập trên thiết bị khác'**
  String get sessionEndedDeviceLimit;

  /// No description provided for @sessionEndedGeneric.
  ///
  /// In vi, this message translates to:
  /// **'Phiên đăng nhập đã kết thúc'**
  String get sessionEndedGeneric;

  /// No description provided for @sessionEndedBackToLogin.
  ///
  /// In vi, this message translates to:
  /// **'Về màn đăng nhập'**
  String get sessionEndedBackToLogin;

  /// No description provided for @sessionEndedSignInAgain.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập lại'**
  String get sessionEndedSignInAgain;

  /// No description provided for @appUpdateAvailable.
  ///
  /// In vi, this message translates to:
  /// **'Đã có bản mới {version}'**
  String appUpdateAvailable(String version);

  /// No description provided for @appUpdateRequiredNote.
  ///
  /// In vi, this message translates to:
  /// **'Bản đang dùng đã hết hỗ trợ, vui lòng cập nhật để tiếp tục sử dụng.'**
  String get appUpdateRequiredNote;

  /// No description provided for @shareUploadingCount.
  ///
  /// In vi, this message translates to:
  /// **'Đang tải lên {count} tệp...'**
  String shareUploadingCount(int count);

  /// No description provided for @shareDeliveredPrefix.
  ///
  /// In vi, this message translates to:
  /// **'Đã gửi tới {count} người nhận. '**
  String shareDeliveredPrefix(int count);

  /// No description provided for @forwardCountMessages.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển tiếp {count} tin nhắn'**
  String forwardCountMessages(int count);

  /// No description provided for @appUpdateOptionalNote.
  ///
  /// In vi, this message translates to:
  /// **'Tải và cài đè bản mới, dữ liệu và phiên đăng nhập được giữ nguyên.'**
  String get appUpdateOptionalNote;

  /// No description provided for @licenseWithinToday.
  ///
  /// In vi, this message translates to:
  /// **'trong hôm nay'**
  String get licenseWithinToday;

  /// No description provided for @passwordChangedSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Đổi mật khẩu thành công'**
  String get passwordChangedSuccess;

  /// No description provided for @forcedChangeWrongCurrent.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu hiện tại không đúng. Kiểm tra lại với quản trị viên.'**
  String get forcedChangeWrongCurrent;

  /// No description provided for @forcedChangeTitle.
  ///
  /// In vi, this message translates to:
  /// **'Đổi mật khẩu để tiếp tục'**
  String get forcedChangeTitle;

  /// No description provided for @forcedChangeBody.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu hiện tại do quản trị viên cấp nên chỉ dùng được một lần. Hãy đặt mật khẩu riêng của bạn.'**
  String get forcedChangeBody;

  /// No description provided for @newPasswordRequired.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập mật khẩu mới'**
  String get newPasswordRequired;

  /// No description provided for @retypeNewPassword.
  ///
  /// In vi, this message translates to:
  /// **'Nhập lại mật khẩu mới'**
  String get retypeNewPassword;

  /// No description provided for @retypePasswordMismatch.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu nhập lại không khớp'**
  String get retypePasswordMismatch;

  /// No description provided for @forgotPasswordNotAvailable.
  ///
  /// In vi, this message translates to:
  /// **'Chức năng đặt lại mật khẩu đang được phát triển. Vui lòng liên hệ quản trị viên để được hỗ trợ.'**
  String get forgotPasswordNotAvailable;

  /// No description provided for @forgotPasswordSubtitle.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tên đăng nhập của bạn\nđể nhận hướng dẫn đặt lại mật khẩu'**
  String get forgotPasswordSubtitle;

  /// No description provided for @forgotPasswordTitle.
  ///
  /// In vi, this message translates to:
  /// **'Quên mật khẩu'**
  String get forgotPasswordTitle;

  /// No description provided for @usernameHint.
  ///
  /// In vi, this message translates to:
  /// **'Tên đăng nhập'**
  String get usernameHint;

  /// No description provided for @sendRequest.
  ///
  /// In vi, this message translates to:
  /// **'Gửi yêu cầu'**
  String get sendRequest;

  /// No description provided for @backToSignIn.
  ///
  /// In vi, this message translates to:
  /// **'Quay lại đăng nhập'**
  String get backToSignIn;

  /// No description provided for @accountLockedTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản đã bị khoá'**
  String get accountLockedTitle;

  /// No description provided for @sessionEndedAt.
  ///
  /// In vi, this message translates to:
  /// **'Thời điểm: {time}'**
  String sessionEndedAt(String time);

  /// No description provided for @appUpdateRequired.
  ///
  /// In vi, this message translates to:
  /// **'Bắt buộc cập nhật — phiên bản {version}'**
  String appUpdateRequired(String version);

  /// No description provided for @appUpdateDownload.
  ///
  /// In vi, this message translates to:
  /// **'Tải bản mới'**
  String get appUpdateDownload;

  /// No description provided for @appUpdateLater.
  ///
  /// In vi, this message translates to:
  /// **'Để sau'**
  String get appUpdateLater;

  /// No description provided for @appUpdateOpenFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được trang tải bản mới'**
  String get appUpdateOpenFailed;

  /// No description provided for @noMatchingGroups.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy nhóm phù hợp'**
  String get noMatchingGroups;

  /// No description provided for @memberCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} thành viên'**
  String memberCount(int count);

  /// No description provided for @daysShort.
  ///
  /// In vi, this message translates to:
  /// **'{count} ngày'**
  String daysShort(int count);

  /// No description provided for @errorOccurredWith.
  ///
  /// In vi, this message translates to:
  /// **'Đã có lỗi xảy ra: {error}'**
  String errorOccurredWith(String error);

  /// No description provided for @errorLabel.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi'**
  String get errorLabel;

  /// No description provided for @titleRequired.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập tiêu đề'**
  String get titleRequired;

  /// No description provided for @uploading.
  ///
  /// In vi, this message translates to:
  /// **'Đang tải lên...'**
  String get uploading;

  /// No description provided for @compressingVideo.
  ///
  /// In vi, this message translates to:
  /// **'Đang nén video...'**
  String get compressingVideo;

  /// No description provided for @shareFileMissing.
  ///
  /// In vi, this message translates to:
  /// **'{name} (không còn trên máy)'**
  String shareFileMissing(String name);

  /// No description provided for @shareFileTooLarge.
  ///
  /// In vi, this message translates to:
  /// **'{name} (vượt {maxMb}MB)'**
  String shareFileTooLarge(String name, int maxMb);

  /// No description provided for @shareUploadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Chưa gửi — không tải lên được {files}. Bấm Chia sẻ để thử lại.'**
  String shareUploadFailed(String files);

  /// No description provided for @shareDelivered.
  ///
  /// In vi, this message translates to:
  /// **'Đã chia sẻ tới {count} người nhận'**
  String shareDelivered(int count);

  /// No description provided for @sending.
  ///
  /// In vi, this message translates to:
  /// **'Đang gửi...'**
  String get sending;

  /// No description provided for @sharePartialFailure.
  ///
  /// In vi, this message translates to:
  /// **'{delivered}Chưa gửi được tới {names}. Bấm Chia sẻ để thử lại.'**
  String sharePartialFailure(String delivered, String names);

  /// No description provided for @recentTab.
  ///
  /// In vi, this message translates to:
  /// **'Gần đây'**
  String get recentTab;

  /// No description provided for @noGroups.
  ///
  /// In vi, this message translates to:
  /// **'Không có nhóm nào.'**
  String get noGroups;

  /// No description provided for @noOneMatches.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy ai khớp với \"{query}\"'**
  String noOneMatches(String query);

  /// No description provided for @noConversations.
  ///
  /// In vi, this message translates to:
  /// **'Không có cuộc trò chuyện nào.'**
  String get noConversations;

  /// No description provided for @forwardedToCount.
  ///
  /// In vi, this message translates to:
  /// **'Đã chuyển tiếp tới {count} cuộc trò chuyện'**
  String forwardedToCount(int count);

  /// No description provided for @forwardFailed.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển tiếp lỗi'**
  String get forwardFailed;

  /// No description provided for @searchHintDots.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm...'**
  String get searchHintDots;

  /// No description provided for @closeSearch.
  ///
  /// In vi, this message translates to:
  /// **'Đóng tìm kiếm'**
  String get closeSearch;

  /// No description provided for @closeConversationInfo.
  ///
  /// In vi, this message translates to:
  /// **'Đóng thông tin hội thoại'**
  String get closeConversationInfo;

  /// No description provided for @groupInfo.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin nhóm'**
  String get groupInfo;

  /// No description provided for @callPermissionCameraMic.
  ///
  /// In vi, this message translates to:
  /// **'Cần cấp quyền camera/micro trong Cài đặt để gọi'**
  String get callPermissionCameraMic;

  /// No description provided for @callPermissionMic.
  ///
  /// In vi, this message translates to:
  /// **'Cần cấp quyền micro trong Cài đặt để gọi'**
  String get callPermissionMic;

  /// No description provided for @callFailedWith.
  ///
  /// In vi, this message translates to:
  /// **'Không gọi được: {error}'**
  String callFailedWith(String error);

  /// No description provided for @showImageList.
  ///
  /// In vi, this message translates to:
  /// **'Hiện danh sách ảnh'**
  String get showImageList;

  /// No description provided for @hideImageList.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn danh sách ảnh'**
  String get hideImageList;

  /// No description provided for @bookmarkRemovedToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã bỏ đánh dấu'**
  String get bookmarkRemovedToast;

  /// No description provided for @bookmarkAddedToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã đánh dấu tin nhắn'**
  String get bookmarkAddedToast;

  /// No description provided for @bookmarkMessage.
  ///
  /// In vi, this message translates to:
  /// **'Đánh dấu tin nhắn'**
  String get bookmarkMessage;

  /// No description provided for @bookmarkShort.
  ///
  /// In vi, this message translates to:
  /// **'Đánh dấu'**
  String get bookmarkShort;

  /// No description provided for @featureInDevelopment.
  ///
  /// In vi, this message translates to:
  /// **'{feature} — tính năng đang phát triển'**
  String featureInDevelopment(String feature);

  /// No description provided for @featureRestrictedByOwner.
  ///
  /// In vi, this message translates to:
  /// **'{feature} — trưởng nhóm đã tắt quyền này với thành viên'**
  String featureRestrictedByOwner(String feature);

  /// No description provided for @comingSoonShort.
  ///
  /// In vi, this message translates to:
  /// **'Sắp ra mắt'**
  String get comingSoonShort;

  /// No description provided for @voiceCallTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Gọi thoại'**
  String get voiceCallTooltip;

  /// No description provided for @videoCallTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Gọi video'**
  String get videoCallTooltip;

  /// No description provided for @callCalleeBusy.
  ///
  /// In vi, this message translates to:
  /// **'Máy bận — người nhận đang trong cuộc gọi khác'**
  String get callCalleeBusy;

  /// No description provided for @callCallerBusy.
  ///
  /// In vi, this message translates to:
  /// **'Bạn đang trong một cuộc gọi khác'**
  String get callCallerBusy;

  /// No description provided for @callFull.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi đã đủ người'**
  String get callFull;

  /// No description provided for @callFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không gọi được'**
  String get callFailed;

  /// No description provided for @deletedForYouToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá ở phía bạn'**
  String get deletedForYouToast;

  /// No description provided for @deleteFailed.
  ///
  /// In vi, this message translates to:
  /// **'Xoá lỗi'**
  String get deleteFailed;

  /// No description provided for @recallImageConfirmBody.
  ///
  /// In vi, this message translates to:
  /// **'Cả hai phía sẽ không xem được ảnh này nữa. Reactions và pin gắn với tin sẽ tự bị gỡ.'**
  String get recallImageConfirmBody;

  /// No description provided for @recallFailed.
  ///
  /// In vi, this message translates to:
  /// **'Thu hồi lỗi'**
  String get recallFailed;

  /// No description provided for @copyImage.
  ///
  /// In vi, this message translates to:
  /// **'Copy hình ảnh'**
  String get copyImage;

  /// No description provided for @cannotLoadVideo.
  ///
  /// In vi, this message translates to:
  /// **'Không thể tải video'**
  String get cannotLoadVideo;

  /// No description provided for @copyLink.
  ///
  /// In vi, this message translates to:
  /// **'Chép liên kết'**
  String get copyLink;

  /// No description provided for @download.
  ///
  /// In vi, this message translates to:
  /// **'Tải xuống'**
  String get download;

  /// No description provided for @zoomIn.
  ///
  /// In vi, this message translates to:
  /// **'Phóng to'**
  String get zoomIn;

  /// No description provided for @zoomOut.
  ///
  /// In vi, this message translates to:
  /// **'Thu nhỏ'**
  String get zoomOut;

  /// No description provided for @reactFailed.
  ///
  /// In vi, this message translates to:
  /// **'Thả cảm xúc lỗi'**
  String get reactFailed;

  /// No description provided for @saveToDevice.
  ///
  /// In vi, this message translates to:
  /// **'Lưu về máy'**
  String get saveToDevice;

  /// No description provided for @maxAttachmentsReached.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ được chọn tối đa 10 ảnh/file'**
  String get maxAttachmentsReached;

  /// No description provided for @micPermissionForVoice.
  ///
  /// In vi, this message translates to:
  /// **'Ứng dụng cần quyền micro để ghi âm tin nhắn thoại.'**
  String get micPermissionForVoice;

  /// No description provided for @messageTooLong.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn tối đa {max} ký tự'**
  String messageTooLong(int max);

  /// No description provided for @mentionAllName.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc cả nhóm'**
  String get mentionAllName;

  /// No description provided for @mentionAllDesc.
  ///
  /// In vi, this message translates to:
  /// **'Gửi thông báo tới mọi người trong nhóm'**
  String get mentionAllDesc;

  /// No description provided for @mentionGifName.
  ///
  /// In vi, this message translates to:
  /// **'Tìm GIF'**
  String get mentionGifName;

  /// No description provided for @mentionGifDesc.
  ///
  /// In vi, this message translates to:
  /// **'Gửi ảnh động nhanh'**
  String get mentionGifDesc;

  /// No description provided for @mentionStickerName.
  ///
  /// In vi, this message translates to:
  /// **'Tìm sticker'**
  String get mentionStickerName;

  /// No description provided for @mentionStickerDesc.
  ///
  /// In vi, this message translates to:
  /// **'Gửi sticker nhanh'**
  String get mentionStickerDesc;

  /// No description provided for @location.
  ///
  /// In vi, this message translates to:
  /// **'Vị trí'**
  String get location;

  /// No description provided for @document.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu'**
  String get document;

  /// No description provided for @cancelRecording.
  ///
  /// In vi, this message translates to:
  /// **'Hủy ghi âm'**
  String get cancelRecording;

  /// No description provided for @recording.
  ///
  /// In vi, this message translates to:
  /// **'Đang ghi âm...'**
  String get recording;

  /// No description provided for @sendVoiceMessage.
  ///
  /// In vi, this message translates to:
  /// **'Gửi tin nhắn thoại'**
  String get sendVoiceMessage;

  /// No description provided for @exitGifSearch.
  ///
  /// In vi, this message translates to:
  /// **'Thoát tìm GIF'**
  String get exitGifSearch;

  /// No description provided for @messageCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã copy tin nhắn'**
  String get messageCopied;

  /// No description provided for @bookmarkFailed.
  ///
  /// In vi, this message translates to:
  /// **'Đánh dấu lỗi'**
  String get bookmarkFailed;

  /// No description provided for @recallTooOld.
  ///
  /// In vi, this message translates to:
  /// **'Không thể thu hồi tin nhắn đã gửi quá 24 giờ'**
  String get recallTooOld;

  /// No description provided for @undoFailed.
  ///
  /// In vi, this message translates to:
  /// **'Hoàn tác lỗi'**
  String get undoFailed;

  /// No description provided for @reply.
  ///
  /// In vi, this message translates to:
  /// **'Trả lời'**
  String get reply;

  /// No description provided for @saveToMyDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Lưu vào My Documents'**
  String get saveToMyDocuments;

  /// No description provided for @copyMessage.
  ///
  /// In vi, this message translates to:
  /// **'Copy tin nhắn'**
  String get copyMessage;

  /// No description provided for @showInFolder.
  ///
  /// In vi, this message translates to:
  /// **'Hiển thị trong thư mục'**
  String get showInFolder;

  /// No description provided for @selectMultipleMessages.
  ///
  /// In vi, this message translates to:
  /// **'Chọn nhiều tin nhắn'**
  String get selectMultipleMessages;

  /// No description provided for @forwardShort.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển tiếp'**
  String get forwardShort;

  /// No description provided for @saveToStoreShort.
  ///
  /// In vi, this message translates to:
  /// **'Lưu kho'**
  String get saveToStoreShort;

  /// No description provided for @copyImageShort.
  ///
  /// In vi, this message translates to:
  /// **'Copy ảnh'**
  String get copyImageShort;

  /// No description provided for @selectMultipleShort.
  ///
  /// In vi, this message translates to:
  /// **'Chọn nhiều'**
  String get selectMultipleShort;

  /// No description provided for @detailsShort.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiết'**
  String get detailsShort;

  /// No description provided for @savedToMyDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Đã lưu vào My Documents'**
  String get savedToMyDocuments;

  /// No description provided for @saveToMyDocumentsFailed.
  ///
  /// In vi, this message translates to:
  /// **'Lưu vào My Documents thất bại'**
  String get saveToMyDocumentsFailed;

  /// No description provided for @savedFileMissing.
  ///
  /// In vi, this message translates to:
  /// **'Tệp không còn ở nơi đã lưu — hãy tải lại'**
  String get savedFileMissing;

  /// No description provided for @undo.
  ///
  /// In vi, this message translates to:
  /// **'Hoàn tác'**
  String get undo;

  /// No description provided for @recallMessageConfirmBody.
  ///
  /// In vi, this message translates to:
  /// **'Cả hai phía sẽ không xem được tin này nữa. Reactions và pin gắn với tin sẽ tự bị gỡ.'**
  String get recallMessageConfirmBody;

  /// No description provided for @createAppointment.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhắc hẹn'**
  String get createAppointment;

  /// No description provided for @turnedOff.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt'**
  String get turnedOff;

  /// No description provided for @stickerPacksLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được bộ sticker: {error}'**
  String stickerPacksLoadFailed(String error);

  /// No description provided for @stickerLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi tải sticker: {error}'**
  String stickerLoadFailed(String error);

  /// No description provided for @appointmentWithOlder.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc hẹn (+{count} nhắc hẹn khác)'**
  String appointmentWithOlder(int count);

  /// No description provided for @editAppointment.
  ///
  /// In vi, this message translates to:
  /// **'Sửa nhắc hẹn'**
  String get editAppointment;

  /// No description provided for @weekdayLong.
  ///
  /// In vi, this message translates to:
  /// **'{day, select, 1{Thứ hai} 2{Thứ ba} 3{Thứ tư} 4{Thứ năm} 5{Thứ sáu} 6{Thứ bảy} other{Chủ nhật}}'**
  String weekdayLong(String day);

  /// No description provided for @weekdayShort.
  ///
  /// In vi, this message translates to:
  /// **'{day, select, 1{T2} 2{T3} 3{T4} 4{T5} 5{T6} 6{T7} other{CN}}'**
  String weekdayShort(String day);

  /// No description provided for @monthLabel.
  ///
  /// In vi, this message translates to:
  /// **'Tháng {month}'**
  String monthLabel(String month);

  /// No description provided for @monthYearLabel.
  ///
  /// In vi, this message translates to:
  /// **'Tháng {month}, {year}'**
  String monthYearLabel(String month, String year);

  /// No description provided for @appointmentWhen.
  ///
  /// In vi, this message translates to:
  /// **'{weekday} {date} lúc {time}'**
  String appointmentWhen(String weekday, String date, String time);

  /// No description provided for @repeatDaily.
  ///
  /// In vi, this message translates to:
  /// **'Hàng ngày'**
  String get repeatDaily;

  /// No description provided for @repeatWeekly.
  ///
  /// In vi, this message translates to:
  /// **'Hàng tuần'**
  String get repeatWeekly;

  /// No description provided for @repeatMonthly.
  ///
  /// In vi, this message translates to:
  /// **'Hàng tháng'**
  String get repeatMonthly;

  /// No description provided for @repeatNone.
  ///
  /// In vi, this message translates to:
  /// **'Không lặp lại'**
  String get repeatNone;

  /// No description provided for @repeatOnce.
  ///
  /// In vi, this message translates to:
  /// **'Một lần'**
  String get repeatOnce;

  /// No description provided for @remindEveryone.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc tất cả mọi người'**
  String get remindEveryone;

  /// No description provided for @remindSomePeople.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc riêng {count} người'**
  String remindSomePeople(int count);

  /// No description provided for @appointmentCancelledStatus.
  ///
  /// In vi, this message translates to:
  /// **'Đã huỷ'**
  String get appointmentCancelledStatus;

  /// No description provided for @appointmentRemindedStatus.
  ///
  /// In vi, this message translates to:
  /// **'Đã nhắc'**
  String get appointmentRemindedStatus;

  /// No description provided for @appointmentUpcomingStatus.
  ///
  /// In vi, this message translates to:
  /// **'Sắp tới'**
  String get appointmentUpcomingStatus;

  /// No description provided for @todayAt.
  ///
  /// In vi, this message translates to:
  /// **'Hôm nay lúc {time}'**
  String todayAt(String time);

  /// No description provided for @tomorrowAt.
  ///
  /// In vi, this message translates to:
  /// **'Ngày mai lúc {time}'**
  String tomorrowAt(String time);

  /// No description provided for @dateAt.
  ///
  /// In vi, this message translates to:
  /// **'{date} lúc {time}'**
  String dateAt(String date, String time);

  /// No description provided for @imageCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã copy hình ảnh'**
  String get imageCopied;

  /// No description provided for @imageCopyFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không copy được hình ảnh vào clipboard'**
  String get imageCopyFailed;

  /// No description provided for @gifDisabled.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng GIF chưa được bật'**
  String get gifDisabled;

  /// No description provided for @gifLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được GIF, thử lại nhé'**
  String get gifLoadFailed;

  /// No description provided for @noGifs.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có GIF nào'**
  String get noGifs;

  /// No description provided for @noMatchingGifs.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy GIF phù hợp'**
  String get noMatchingGifs;

  /// No description provided for @gifImage.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh GIF'**
  String get gifImage;

  /// No description provided for @gifImageTitled.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh GIF {title}'**
  String gifImageTitled(String title);

  /// No description provided for @gifKeywordSuggestions.
  ///
  /// In vi, this message translates to:
  /// **'hihi,buổi sáng,hello,oke,angry,cảm ơn,chúc mừng,khóc'**
  String get gifKeywordSuggestions;

  /// No description provided for @filePreviewTooLarge.
  ///
  /// In vi, this message translates to:
  /// **'File lớn (>{maxMb}MB) — hãy tải về để mở nhanh hơn'**
  String filePreviewTooLarge(int maxMb);

  /// No description provided for @previewAction.
  ///
  /// In vi, this message translates to:
  /// **'Xem trước'**
  String get previewAction;

  /// No description provided for @pollEnded.
  ///
  /// In vi, this message translates to:
  /// **'Đã kết thúc'**
  String get pollEnded;

  /// No description provided for @pollChangeVote.
  ///
  /// In vi, this message translates to:
  /// **'Đổi lựa chọn'**
  String get pollChangeVote;

  /// No description provided for @pollVotersCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} người đã bình chọn'**
  String pollVotersCount(int count);

  /// No description provided for @pollSharedLabel.
  ///
  /// In vi, this message translates to:
  /// **'Bình chọn được chia sẻ'**
  String get pollSharedLabel;

  /// No description provided for @at9Tomorrow.
  ///
  /// In vi, this message translates to:
  /// **'9:00 mai'**
  String get at9Tomorrow;

  /// No description provided for @createShort.
  ///
  /// In vi, this message translates to:
  /// **'Tạo'**
  String get createShort;

  /// No description provided for @seenAction.
  ///
  /// In vi, this message translates to:
  /// **'Đã xem'**
  String get seenAction;

  /// No description provided for @cancelAppointment.
  ///
  /// In vi, this message translates to:
  /// **'Huỷ nhắc hẹn'**
  String get cancelAppointment;

  /// No description provided for @appointmentDetails.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiết nhắc hẹn'**
  String get appointmentDetails;

  /// No description provided for @cancelAppointmentShort.
  ///
  /// In vi, this message translates to:
  /// **'Huỷ hẹn'**
  String get cancelAppointmentShort;

  /// No description provided for @appointmentContentRequired.
  ///
  /// In vi, this message translates to:
  /// **'Nhập nội dung nhắc hẹn'**
  String get appointmentContentRequired;

  /// No description provided for @appointmentTimeRequired.
  ///
  /// In vi, this message translates to:
  /// **'Chọn thời gian nhắc'**
  String get appointmentTimeRequired;

  /// No description provided for @appointmentTimeInPast.
  ///
  /// In vi, this message translates to:
  /// **'Thời gian nhắc hẹn phải ở tương lai'**
  String get appointmentTimeInPast;

  /// No description provided for @appointmentContentLabel.
  ///
  /// In vi, this message translates to:
  /// **'Nhập nội dung'**
  String get appointmentContentLabel;

  /// No description provided for @appointmentContentHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập nội dung hoặc dán link'**
  String get appointmentContentHint;

  /// No description provided for @chooseTime.
  ///
  /// In vi, this message translates to:
  /// **'Chọn thời gian'**
  String get chooseTime;

  /// No description provided for @in15Minutes.
  ///
  /// In vi, this message translates to:
  /// **'15 phút'**
  String get in15Minutes;

  /// No description provided for @in30Minutes.
  ///
  /// In vi, this message translates to:
  /// **'30 phút'**
  String get in30Minutes;

  /// No description provided for @reminderDateTime.
  ///
  /// In vi, this message translates to:
  /// **'Ngày giờ nhắc'**
  String get reminderDateTime;

  /// No description provided for @repeatLabel.
  ///
  /// In vi, this message translates to:
  /// **'Lặp lại'**
  String get repeatLabel;

  /// No description provided for @skip.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ qua'**
  String get skip;

  /// No description provided for @timeNotChosen.
  ///
  /// In vi, this message translates to:
  /// **'Chưa chọn thời gian'**
  String get timeNotChosen;

  /// No description provided for @reminderTime.
  ///
  /// In vi, this message translates to:
  /// **'Giờ nhắc'**
  String get reminderTime;

  /// No description provided for @formatBold.
  ///
  /// In vi, this message translates to:
  /// **'Đậm'**
  String get formatBold;

  /// No description provided for @formatItalic.
  ///
  /// In vi, this message translates to:
  /// **'Nghiêng'**
  String get formatItalic;

  /// No description provided for @formatStrike.
  ///
  /// In vi, this message translates to:
  /// **'Gạch ngang'**
  String get formatStrike;

  /// No description provided for @addFriend.
  ///
  /// In vi, this message translates to:
  /// **'Thêm bạn'**
  String get addFriend;

  /// No description provided for @imageCopyFailedShort.
  ///
  /// In vi, this message translates to:
  /// **'Copy hình ảnh thất bại'**
  String get imageCopyFailedShort;

  /// No description provided for @documentNoPermission.
  ///
  /// In vi, this message translates to:
  /// **'Bạn không có quyền xem tài liệu này'**
  String get documentNoPermission;

  /// No description provided for @documentPreviewFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không xem nhanh được tài liệu này'**
  String get documentPreviewFailed;

  /// No description provided for @gifByKlipy.
  ///
  /// In vi, this message translates to:
  /// **'GIF bởi KLIPY'**
  String get gifByKlipy;

  /// No description provided for @searchGifHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm ảnh GIF'**
  String get searchGifHint;

  /// No description provided for @photoPermissionForSend.
  ///
  /// In vi, this message translates to:
  /// **'Ứng dụng cần quyền truy cập thư viện ảnh để gửi hình ảnh.'**
  String get photoPermissionForSend;

  /// No description provided for @grantPermission.
  ///
  /// In vi, this message translates to:
  /// **'Cấp quyền'**
  String get grantPermission;

  /// No description provided for @takePhoto.
  ///
  /// In vi, this message translates to:
  /// **'Chụp ảnh'**
  String get takePhoto;

  /// No description provided for @photoLimitedAccessNotice.
  ///
  /// In vi, this message translates to:
  /// **'Bạn chỉ cho phép truy cập một số ảnh.'**
  String get photoLimitedAccessNotice;

  /// No description provided for @photoLimitedAccessManage.
  ///
  /// In vi, this message translates to:
  /// **'Quản lý'**
  String get photoLimitedAccessManage;

  /// No description provided for @photoLimitedAccessSelectMore.
  ///
  /// In vi, this message translates to:
  /// **'Chọn thêm ảnh'**
  String get photoLimitedAccessSelectMore;

  /// No description provided for @photoLimitedAccessAllowAll.
  ///
  /// In vi, this message translates to:
  /// **'Cho phép truy cập tất cả ảnh'**
  String get photoLimitedAccessAllowAll;

  /// No description provided for @selectedPhotosCount.
  ///
  /// In vi, this message translates to:
  /// **'Đã chọn {count} ảnh'**
  String selectedPhotosCount(int count);

  /// No description provided for @sendWithCount.
  ///
  /// In vi, this message translates to:
  /// **'Gửi ({count})'**
  String sendWithCount(int count);

  /// No description provided for @fetchingLocation.
  ///
  /// In vi, this message translates to:
  /// **'Đang lấy vị trí hiện tại…'**
  String get fetchingLocation;

  /// No description provided for @mentionKeyboardHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhấn ↑, ↓ để chọn, Enter để dùng'**
  String get mentionKeyboardHint;

  /// No description provided for @forwardedLabel.
  ///
  /// In vi, this message translates to:
  /// **'Đã chuyển tiếp'**
  String get forwardedLabel;

  /// No description provided for @sendFailedShort.
  ///
  /// In vi, this message translates to:
  /// **'Gửi lỗi'**
  String get sendFailedShort;

  /// No description provided for @sentStatus.
  ///
  /// In vi, this message translates to:
  /// **'Đã gửi'**
  String get sentStatus;

  /// No description provided for @sendFailedTapToRetry.
  ///
  /// In vi, this message translates to:
  /// **'Gửi lỗi. Nhấn để gửi lại.'**
  String get sendFailedTapToRetry;

  /// No description provided for @voicePlayFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không thể phát tin nhắn thoại: {error}'**
  String voicePlayFailed(String error);

  /// No description provided for @callBack.
  ///
  /// In vi, this message translates to:
  /// **'Gọi lại'**
  String get callBack;

  /// No description provided for @thisIsYou.
  ///
  /// In vi, this message translates to:
  /// **'Đây là chính bạn'**
  String get thisIsYou;

  /// No description provided for @attachment.
  ///
  /// In vi, this message translates to:
  /// **'Tệp đính kèm'**
  String get attachment;

  /// No description provided for @officePreviewProdOnly.
  ///
  /// In vi, this message translates to:
  /// **'Xem nhanh Office chỉ khả dụng trên bản production (không xem được ở local) — đang tải file về máy'**
  String get officePreviewProdOnly;

  /// No description provided for @sharedLocation.
  ///
  /// In vi, this message translates to:
  /// **'Vị trí đã chia sẻ'**
  String get sharedLocation;

  /// No description provided for @viewOnMap.
  ///
  /// In vi, this message translates to:
  /// **'Xem trên bản đồ'**
  String get viewOnMap;

  /// No description provided for @stickerUnavailable.
  ///
  /// In vi, this message translates to:
  /// **'Sticker không khả dụng'**
  String get stickerUnavailable;

  /// No description provided for @messageStatus.
  ///
  /// In vi, this message translates to:
  /// **'Trạng thái tin nhắn'**
  String get messageStatus;

  /// No description provided for @noOneSeenYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có ai xem tin này'**
  String get noOneSeenYet;

  /// No description provided for @seenByCount.
  ///
  /// In vi, this message translates to:
  /// **'Đã xem ({count})'**
  String seenByCount(int count);

  /// No description provided for @addReaction.
  ///
  /// In vi, this message translates to:
  /// **'Bày tỏ cảm xúc'**
  String get addReaction;

  /// No description provided for @sendFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Gửi thất bại'**
  String get sendFailedAction;

  /// No description provided for @openFailedWith.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được: {error}'**
  String openFailedWith(String error);

  /// No description provided for @documentViewerOpenFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được trình xem tài liệu'**
  String get documentViewerOpenFailed;

  /// No description provided for @emojiSmileys.
  ///
  /// In vi, this message translates to:
  /// **'Cảm xúc'**
  String get emojiSmileys;

  /// No description provided for @emojiAnimals.
  ///
  /// In vi, this message translates to:
  /// **'Động vật & Thiên nhiên'**
  String get emojiAnimals;

  /// No description provided for @emojiFoods.
  ///
  /// In vi, this message translates to:
  /// **'Đồ ăn & Thức uống'**
  String get emojiFoods;

  /// No description provided for @emojiActivities.
  ///
  /// In vi, this message translates to:
  /// **'Hoạt động'**
  String get emojiActivities;

  /// No description provided for @emojiTravel.
  ///
  /// In vi, this message translates to:
  /// **'Du lịch & Địa điểm'**
  String get emojiTravel;

  /// No description provided for @emojiObjects.
  ///
  /// In vi, this message translates to:
  /// **'Đồ vật'**
  String get emojiObjects;

  /// No description provided for @emojiSymbols.
  ///
  /// In vi, this message translates to:
  /// **'Biểu tượng'**
  String get emojiSymbols;

  /// No description provided for @emojiFlags.
  ///
  /// In vi, this message translates to:
  /// **'Cờ'**
  String get emojiFlags;

  /// No description provided for @unsentCancelSend.
  ///
  /// In vi, this message translates to:
  /// **'Huỷ gửi'**
  String get unsentCancelSend;

  /// No description provided for @unsentPending.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn đang chờ gửi'**
  String get unsentPending;

  /// No description provided for @chatSearchLoading.
  ///
  /// In vi, this message translates to:
  /// **'Đang tìm kiếm...'**
  String get chatSearchLoading;

  /// No description provided for @chatSearchResultIndex.
  ///
  /// In vi, this message translates to:
  /// **'Kết quả {index} / {total}'**
  String chatSearchResultIndex(int index, int total);

  /// No description provided for @peerDeactivatedComposerReason.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản này đã bị khoá nên không nhận được tin nhắn mới'**
  String get peerDeactivatedComposerReason;

  /// No description provided for @roomLockedComposerReason.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm đang khoá, chỉ trưởng và phó nhóm gửi được tin nhắn'**
  String get roomLockedComposerReason;

  /// No description provided for @welcomeHintMessaging.
  ///
  /// In vi, this message translates to:
  /// **'Nhắn tin tức thì'**
  String get welcomeHintMessaging;

  /// No description provided for @welcomeHintCalls.
  ///
  /// In vi, this message translates to:
  /// **'Gọi thoại & video'**
  String get welcomeHintCalls;

  /// No description provided for @welcomeHintDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ tài liệu'**
  String get welcomeHintDocuments;

  /// No description provided for @unknownUser.
  ///
  /// In vi, this message translates to:
  /// **'Người dùng'**
  String get unknownUser;

  /// No description provided for @pollCreatedBy.
  ///
  /// In vi, this message translates to:
  /// **'Tạo bởi {name} · {when}'**
  String pollCreatedBy(String name, String when);

  /// No description provided for @pollNotInYourConversation.
  ///
  /// In vi, this message translates to:
  /// **'Bình chọn nằm trong hội thoại bạn không tham gia'**
  String get pollNotInYourConversation;

  /// No description provided for @groupDissolved.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm đã được giải tán'**
  String get groupDissolved;

  /// No description provided for @removedFromGroup.
  ///
  /// In vi, this message translates to:
  /// **'Bạn đã bị xoá khỏi nhóm'**
  String get removedFromGroup;

  /// No description provided for @pollCreateFailed.
  ///
  /// In vi, this message translates to:
  /// **'Tạo bình chọn thất bại: {error}'**
  String pollCreateFailed(String error);

  /// No description provided for @pollVoteFailed.
  ///
  /// In vi, this message translates to:
  /// **'Bình chọn thất bại: {error}'**
  String pollVoteFailed(String error);

  /// No description provided for @closePoll.
  ///
  /// In vi, this message translates to:
  /// **'Đóng bình chọn'**
  String get closePoll;

  /// No description provided for @closePollConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Sau khi đóng, mọi người không thể bình chọn nữa.'**
  String get closePollConfirm;

  /// No description provided for @closePollFailed.
  ///
  /// In vi, this message translates to:
  /// **'Đóng bình chọn thất bại: {error}'**
  String closePollFailed(String error);

  /// No description provided for @locationServiceOff.
  ///
  /// In vi, this message translates to:
  /// **'Hãy bật dịch vụ định vị (GPS) để chia sẻ'**
  String get locationServiceOff;

  /// No description provided for @locationPermissionNeeded.
  ///
  /// In vi, this message translates to:
  /// **'Cần cấp quyền vị trí để chia sẻ'**
  String get locationPermissionNeeded;

  /// No description provided for @currentLocation.
  ///
  /// In vi, this message translates to:
  /// **'Vị trí hiện tại'**
  String get currentLocation;

  /// No description provided for @locationUnavailable.
  ///
  /// In vi, this message translates to:
  /// **'Không xác định được vị trí, hãy thử lại ở nơi thoáng hơn'**
  String get locationUnavailable;

  /// No description provided for @locationFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không lấy được vị trí: {error}'**
  String locationFailed(String error);

  /// No description provided for @voiceSendFailed.
  ///
  /// In vi, this message translates to:
  /// **'Gửi tin nhắn thoại thất bại: {error}'**
  String voiceSendFailed(String error);

  /// No description provided for @appointmentCreateFailed.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhắc hẹn thất bại: {error}'**
  String appointmentCreateFailed(String error);

  /// No description provided for @appointmentUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Đã cập nhật nhắc hẹn'**
  String get appointmentUpdated;

  /// No description provided for @appointmentUpdateFailed.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật nhắc hẹn thất bại: {error}'**
  String appointmentUpdateFailed(String error);

  /// No description provided for @cancelAppointmentConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc chắn muốn huỷ nhắc hẹn này không?'**
  String get cancelAppointmentConfirm;

  /// No description provided for @appointmentCancelled.
  ///
  /// In vi, this message translates to:
  /// **'Đã huỷ nhắc hẹn'**
  String get appointmentCancelled;

  /// No description provided for @appointmentCancelFailed.
  ///
  /// In vi, this message translates to:
  /// **'Huỷ nhắc hẹn thất bại: {error}'**
  String appointmentCancelFailed(String error);

  /// No description provided for @appointmentCannotForward.
  ///
  /// In vi, this message translates to:
  /// **'Không chuyển tiếp được nhắc hẹn'**
  String get appointmentCannotForward;

  /// No description provided for @deletedCountForYou.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá {count} tin nhắn ở phía bạn'**
  String deletedCountForYou(int count);

  /// No description provided for @undoFailedWith.
  ///
  /// In vi, this message translates to:
  /// **'Hoàn tác lỗi: {error}'**
  String undoFailedWith(String error);

  /// No description provided for @deleteFailedWith.
  ///
  /// In vi, this message translates to:
  /// **'Xoá lỗi: {error}'**
  String deleteFailedWith(String error);

  /// No description provided for @gifSendFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không gửi được GIF: {error}'**
  String gifSendFailed(String error);

  /// No description provided for @noteCreateFailed.
  ///
  /// In vi, this message translates to:
  /// **'Tạo ghi chú thất bại: {error}'**
  String noteCreateFailed(String error);

  /// No description provided for @noteUnpinFailed.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ ghim ghi chú thất bại: {error}'**
  String noteUnpinFailed(String error);

  /// No description provided for @noteEditFailed.
  ///
  /// In vi, this message translates to:
  /// **'Sửa ghi chú thất bại: {error}'**
  String noteEditFailed(String error);

  /// No description provided for @dropFilesHere.
  ///
  /// In vi, this message translates to:
  /// **'Thả tệp tin tại đây để gửi'**
  String get dropFilesHere;

  /// No description provided for @dropFilesHint.
  ///
  /// In vi, this message translates to:
  /// **'Hỗ trợ gửi hình ảnh và tài liệu tối đa 50MB'**
  String get dropFilesHint;

  /// No description provided for @messageNoLongerInConversation.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn này không còn trong cuộc trò chuyện của bạn'**
  String get messageNoLongerInConversation;

  /// No description provided for @chatSearchPrompt.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm tin nhắn'**
  String get chatSearchPrompt;

  /// No description provided for @welcomeTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chào mừng đến với ViVi Chat'**
  String get welcomeTitle;

  /// No description provided for @welcomeBody.
  ///
  /// In vi, this message translates to:
  /// **'Chọn một cuộc trò chuyện ở danh sách bên trái để bắt đầu, hoặc tìm kiếm đồng nghiệp bạn muốn nhắn tin.'**
  String get welcomeBody;

  /// No description provided for @resend.
  ///
  /// In vi, this message translates to:
  /// **'Gửi lại'**
  String get resend;

  /// No description provided for @contactSearchFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm được. Thử lại sau.'**
  String get contactSearchFailed;

  /// No description provided for @contactSearchHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm danh thiếp theo tên liên hệ'**
  String get contactSearchHint;

  /// No description provided for @contactEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có liên hệ nào — gõ tên để tìm người khác.'**
  String get contactEmpty;

  /// No description provided for @contactNoMatch.
  ///
  /// In vi, this message translates to:
  /// **'Không có ai khớp với \"{query}\".'**
  String contactNoMatch(String query);

  /// No description provided for @addMembersAddedAndPending.
  ///
  /// In vi, this message translates to:
  /// **'Đã thêm {added} thành viên, {pending} người đang chờ trưởng/phó nhóm duyệt'**
  String addMembersAddedAndPending(int added, int pending);

  /// No description provided for @addMembersAdded.
  ///
  /// In vi, this message translates to:
  /// **'Đã thêm {count} thành viên'**
  String addMembersAdded(int count);

  /// No description provided for @addMembersPendingOne.
  ///
  /// In vi, this message translates to:
  /// **'Đã gửi yêu cầu, chờ trưởng/phó nhóm duyệt'**
  String get addMembersPendingOne;

  /// No description provided for @addMembersPendingMany.
  ///
  /// In vi, this message translates to:
  /// **'Đã gửi yêu cầu cho {count} người, chờ trưởng/phó nhóm duyệt'**
  String addMembersPendingMany(int count);

  /// No description provided for @addMembersSkipped.
  ///
  /// In vi, this message translates to:
  /// **'{count} người không thể thêm vào nhóm'**
  String addMembersSkipped(int count);

  /// No description provided for @adding.
  ///
  /// In vi, this message translates to:
  /// **'Đang thêm…'**
  String get adding;

  /// No description provided for @alreadyJoined.
  ///
  /// In vi, this message translates to:
  /// **'Đã tham gia'**
  String get alreadyJoined;

  /// No description provided for @pendingApproval.
  ///
  /// In vi, this message translates to:
  /// **'Đang chờ duyệt'**
  String get pendingApproval;

  /// No description provided for @membersWithCount.
  ///
  /// In vi, this message translates to:
  /// **'Thành viên ({count})'**
  String membersWithCount(int count);

  /// No description provided for @promotedToAdmin.
  ///
  /// In vi, this message translates to:
  /// **'Đã thăng cấp {name} thành admin'**
  String promotedToAdmin(String name);

  /// No description provided for @demotedToMember.
  ///
  /// In vi, this message translates to:
  /// **'Đã hạ {name} thành thành viên'**
  String demotedToMember(String name);

  /// No description provided for @joinApproved.
  ///
  /// In vi, this message translates to:
  /// **'Đã duyệt {name} vào nhóm'**
  String joinApproved(String name);

  /// No description provided for @joinRejected.
  ///
  /// In vi, this message translates to:
  /// **'Đã từ chối {name}'**
  String joinRejected(String name);

  /// No description provided for @approveFailed.
  ///
  /// In vi, this message translates to:
  /// **'Duyệt thất bại'**
  String get approveFailed;

  /// No description provided for @rejectFailed.
  ///
  /// In vi, this message translates to:
  /// **'Từ chối thất bại'**
  String get rejectFailed;

  /// No description provided for @joinRequestAddedBy.
  ///
  /// In vi, this message translates to:
  /// **'Do {name} thêm · {time}'**
  String joinRequestAddedBy(String name, String time);

  /// No description provided for @joinRequestAccountLocked.
  ///
  /// In vi, this message translates to:
  /// **'{origin} · Tài khoản đã khoá'**
  String joinRequestAccountLocked(String origin);

  /// No description provided for @transferOwnershipConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển quyền trưởng nhóm cho {name}? Bạn sẽ trở thành phó nhóm.'**
  String transferOwnershipConfirm(String name);

  /// No description provided for @thisMember.
  ///
  /// In vi, this message translates to:
  /// **'thành viên này'**
  String get thisMember;

  /// No description provided for @deputiesNoMembers.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm chưa có thành viên nào để bổ nhiệm.'**
  String get deputiesNoMembers;

  /// No description provided for @deputiesNoMatch.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy thành viên nào khớp \"{query}\".'**
  String deputiesNoMatch(String query);

  /// No description provided for @welcomeChoose.
  ///
  /// In vi, this message translates to:
  /// **'Chọn '**
  String get welcomeChoose;

  /// No description provided for @welcomeReplyQuoted.
  ///
  /// In vi, this message translates to:
  /// **'\"Trả lời\"'**
  String get welcomeReplyQuoted;

  /// No description provided for @welcomeToQuote.
  ///
  /// In vi, this message translates to:
  /// **' để trích dẫn nội dung tin nhắn'**
  String get welcomeToQuote;

  /// No description provided for @groupMaxMembers.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm tối đa {count} thành viên'**
  String groupMaxMembers(int count);

  /// No description provided for @groupAvatar.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh đại diện nhóm'**
  String get groupAvatar;

  /// No description provided for @groupNoAvatar.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm chưa có ảnh đại diện'**
  String get groupNoAvatar;

  /// No description provided for @groupAvatarDeleteTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xoá ảnh đại diện nhóm?'**
  String get groupAvatarDeleteTitle;

  /// No description provided for @groupAvatarDeleteBody.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm sẽ trở về biểu tượng mặc định.'**
  String get groupAvatarDeleteBody;

  /// No description provided for @groupCreatedAvatarFailed.
  ///
  /// In vi, this message translates to:
  /// **'Đã tạo nhóm nhưng chưa đặt được ảnh đại diện. Bạn có thể thử lại trong phần Quản lý nhóm.'**
  String get groupCreatedAvatarFailed;

  /// No description provided for @addMembersFailed.
  ///
  /// In vi, this message translates to:
  /// **'Thêm thành viên thất bại'**
  String get addMembersFailed;

  /// No description provided for @noChatsYetSearchHint.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có trò chuyện nào — gõ tên/@username để tìm đồng nghiệp.'**
  String get noChatsYetSearchHint;

  /// No description provided for @changeRoleFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Đổi vai trò thất bại'**
  String get changeRoleFailedAction;

  /// No description provided for @removeMemberConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc muốn xoá {name} khỏi nhóm?'**
  String removeMemberConfirm(String name);

  /// No description provided for @memberRemoved.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá {name} khỏi nhóm'**
  String memberRemoved(String name);

  /// No description provided for @removeFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Xoá thất bại'**
  String get removeFailedAction;

  /// No description provided for @demoteToMember.
  ///
  /// In vi, this message translates to:
  /// **'Hạ thành thành viên'**
  String get demoteToMember;

  /// No description provided for @promoteToAdminLabel.
  ///
  /// In vi, this message translates to:
  /// **'Thăng cấp lên quản trị viên'**
  String get promoteToAdminLabel;

  /// No description provided for @administrator.
  ///
  /// In vi, this message translates to:
  /// **'Quản trị viên'**
  String get administrator;

  /// No description provided for @groupLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được nhóm: {error}'**
  String groupLoadFailed(String error);

  /// No description provided for @groupNamedNoAvatar.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm \"{name}\" chưa có ảnh đại diện'**
  String groupNamedNoAvatar(String name);

  /// No description provided for @groupAvatarDeleteBodyAll.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm sẽ trở về biểu tượng mặc định cho mọi thành viên.'**
  String get groupAvatarDeleteBodyAll;

  /// No description provided for @blockFromGroup.
  ///
  /// In vi, this message translates to:
  /// **'Chặn khỏi nhóm'**
  String get blockFromGroup;

  /// No description provided for @blockedExplanation.
  ///
  /// In vi, this message translates to:
  /// **'Những người đã bị chặn không thể tham gia lại nhóm, trừ khi được trưởng, phó nhóm bỏ chặn hoặc thêm lại vào nhóm.'**
  String get blockedExplanation;

  /// No description provided for @addToBlockList.
  ///
  /// In vi, this message translates to:
  /// **'Thêm vào danh sách chặn'**
  String get addToBlockList;

  /// No description provided for @blockedListCount.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách bị chặn ({count})'**
  String blockedListCount(int count);

  /// No description provided for @noMembersToBlock.
  ///
  /// In vi, this message translates to:
  /// **'Không có thành viên nào hợp lệ để chặn'**
  String get noMembersToBlock;

  /// No description provided for @blockMemberConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc chắn muốn chặn {name} khỏi nhóm? Người này sẽ bị xoá khỏi nhóm và không thể tham gia lại cho đến khi được bỏ chặn.'**
  String blockMemberConfirm(String name);

  /// No description provided for @block.
  ///
  /// In vi, this message translates to:
  /// **'Chặn'**
  String get block;

  /// No description provided for @memberBlocked.
  ///
  /// In vi, this message translates to:
  /// **'Đã chặn {name} khỏi nhóm'**
  String memberBlocked(String name);

  /// No description provided for @blockFailed.
  ///
  /// In vi, this message translates to:
  /// **'Chặn thất bại'**
  String get blockFailed;

  /// No description provided for @unblockMember.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ chặn thành viên'**
  String get unblockMember;

  /// No description provided for @unblockConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ chặn {name}? Người này sẽ có thể được thêm lại vào nhóm.'**
  String unblockConfirm(String name);

  /// No description provided for @unblock.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ chặn'**
  String get unblock;

  /// No description provided for @memberUnblocked.
  ///
  /// In vi, this message translates to:
  /// **'Đã bỏ chặn {name}'**
  String memberUnblocked(String name);

  /// No description provided for @unblockFailed.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ chặn thất bại'**
  String get unblockFailed;

  /// No description provided for @searchMembers.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm thành viên'**
  String get searchMembers;

  /// No description provided for @noMatchingMembers.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy thành viên phù hợp'**
  String get noMatchingMembers;

  /// No description provided for @blockMember.
  ///
  /// In vi, this message translates to:
  /// **'Chặn thành viên'**
  String get blockMember;

  /// No description provided for @loadListFailed.
  ///
  /// In vi, this message translates to:
  /// **'Tải danh sách thất bại: {error}'**
  String loadListFailed(String error);

  /// No description provided for @adjustDeputies.
  ///
  /// In vi, this message translates to:
  /// **'Điều chỉnh phó nhóm'**
  String get adjustDeputies;

  /// No description provided for @renameGroup.
  ///
  /// In vi, this message translates to:
  /// **'Đổi tên nhóm'**
  String get renameGroup;

  /// No description provided for @groupName.
  ///
  /// In vi, this message translates to:
  /// **'Tên nhóm'**
  String get groupName;

  /// No description provided for @joinRequestsPending.
  ///
  /// In vi, this message translates to:
  /// **'{count} yêu cầu tham gia đang chờ duyệt'**
  String joinRequestsPending(int count);

  /// No description provided for @reviewMembers.
  ///
  /// In vi, this message translates to:
  /// **'Duyệt thành viên'**
  String get reviewMembers;

  /// No description provided for @pendingApprovalCount.
  ///
  /// In vi, this message translates to:
  /// **'Đang chờ duyệt ({count})'**
  String pendingApprovalCount(int count);

  /// No description provided for @joinRequestAlreadyHandled.
  ///
  /// In vi, this message translates to:
  /// **'Yêu cầu này đã được xử lý'**
  String get joinRequestAlreadyHandled;

  /// No description provided for @approve.
  ///
  /// In vi, this message translates to:
  /// **'Duyệt'**
  String get approve;

  /// No description provided for @noJoinRequests.
  ///
  /// In vi, this message translates to:
  /// **'Không có yêu cầu nào đang chờ duyệt.\nKhi thành viên thêm người vào nhóm, yêu cầu sẽ hiện ở đây.'**
  String get noJoinRequests;

  /// No description provided for @ownerAndDeputies.
  ///
  /// In vi, this message translates to:
  /// **'Trưởng & phó nhóm'**
  String get ownerAndDeputies;

  /// No description provided for @deputiesCount.
  ///
  /// In vi, this message translates to:
  /// **'Phó nhóm ({count})'**
  String deputiesCount(int count);

  /// No description provided for @noDeputies.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm chưa có phó nhóm nào.'**
  String get noDeputies;

  /// No description provided for @transferOwnership.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển quyền trưởng nhóm'**
  String get transferOwnership;

  /// No description provided for @transferOwnershipHint.
  ///
  /// In vi, this message translates to:
  /// **'Người được chọn sẽ thành trưởng nhóm. Bạn vẫn ở trong nhóm nhưng không lấy lại quyền này được nếu họ không trao lại.'**
  String get transferOwnershipHint;

  /// No description provided for @transferShort.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển quyền'**
  String get transferShort;

  /// No description provided for @ownershipTransferred.
  ///
  /// In vi, this message translates to:
  /// **'Đã chuyển quyền trưởng nhóm'**
  String get ownershipTransferred;

  /// No description provided for @transferFailed.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển quyền thất bại'**
  String get transferFailed;

  /// No description provided for @removeShort.
  ///
  /// In vi, this message translates to:
  /// **'Gỡ'**
  String get removeShort;

  /// No description provided for @cannotLoadList.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được danh sách: {error}'**
  String cannotLoadList(String error);

  /// No description provided for @manageGroup.
  ///
  /// In vi, this message translates to:
  /// **'Quản lý nhóm'**
  String get manageGroup;

  /// No description provided for @deleteGroup.
  ///
  /// In vi, this message translates to:
  /// **'Xoá nhóm'**
  String get deleteGroup;

  /// No description provided for @allowMembersTo.
  ///
  /// In vi, this message translates to:
  /// **'Cho phép các thành viên trong nhóm:'**
  String get allowMembersTo;

  /// No description provided for @permChangeNameAvatar.
  ///
  /// In vi, this message translates to:
  /// **'Thay đổi tên & ảnh đại diện của nhóm'**
  String get permChangeNameAvatar;

  /// No description provided for @permCreateNoteAppointment.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mới ghi chú, nhắc hẹn'**
  String get permCreateNoteAppointment;

  /// No description provided for @permCreatePoll.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mới bình chọn'**
  String get permCreatePoll;

  /// No description provided for @permSendMessages.
  ///
  /// In vi, this message translates to:
  /// **'Gửi tin nhắn'**
  String get permSendMessages;

  /// No description provided for @permRequireApproval.
  ///
  /// In vi, this message translates to:
  /// **'Chế độ phê duyệt thành viên mới'**
  String get permRequireApproval;

  /// No description provided for @permHighlightAdmins.
  ///
  /// In vi, this message translates to:
  /// **'Đánh dấu tin nhắn từ trưởng/phó nhóm'**
  String get permHighlightAdmins;

  /// No description provided for @permNewMembersReadHistory.
  ///
  /// In vi, this message translates to:
  /// **'Cho phép thành viên mới đọc tin nhắn gần nhất'**
  String get permNewMembersReadHistory;

  /// No description provided for @permJoinLink.
  ///
  /// In vi, this message translates to:
  /// **'Cho phép dùng link tham gia nhóm'**
  String get permJoinLink;

  /// No description provided for @comingSoonBadge.
  ///
  /// In vi, this message translates to:
  /// **'Sắp có'**
  String get comingSoonBadge;

  /// No description provided for @changeGroupPhoto.
  ///
  /// In vi, this message translates to:
  /// **'Đổi ảnh nhóm'**
  String get changeGroupPhoto;

  /// No description provided for @dissolveGroup.
  ///
  /// In vi, this message translates to:
  /// **'Giải tán nhóm'**
  String get dissolveGroup;

  /// No description provided for @dissolveGroupConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Mời tất cả mọi người rời nhóm và xóa tin nhắn? Nhóm đã giải tán sẽ KHÔNG THỂ khôi phục.'**
  String get dissolveGroupConfirm;

  /// No description provided for @no.
  ///
  /// In vi, this message translates to:
  /// **'Không'**
  String get no;

  /// No description provided for @groupDissolvedToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã giải tán nhóm'**
  String get groupDissolvedToast;

  /// No description provided for @transferAndLeaveConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Quyền trưởng nhóm sẽ được chuyển cho thành viên đã chọn, sau đó bạn rời nhóm. Tiếp tục?'**
  String get transferAndLeaveConfirm;

  /// No description provided for @leaveGroupConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có chắc muốn rời nhóm này? Bạn sẽ không nhận được tin mới từ nhóm sau khi rời.'**
  String get leaveGroupConfirm;

  /// No description provided for @leaveGroupFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Rời nhóm thất bại'**
  String get leaveGroupFailedAction;

  /// No description provided for @chooseNewOwner.
  ///
  /// In vi, this message translates to:
  /// **'Chọn trưởng nhóm mới'**
  String get chooseNewOwner;

  /// No description provided for @transferBeforeLeaving.
  ///
  /// In vi, this message translates to:
  /// **'Bạn cần chuyển quyền trưởng nhóm cho thành viên khác trước khi rời nhóm.'**
  String get transferBeforeLeaving;

  /// No description provided for @loadFailedWith.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được: {error}'**
  String loadFailedWith(String error);

  /// No description provided for @noOneToTransferTo.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm không còn ai để nhận quyền. Bạn cần dùng \"Giải tán nhóm\" thay vì rời.'**
  String get noOneToTransferTo;

  /// No description provided for @continueAction.
  ///
  /// In vi, this message translates to:
  /// **'Tiếp tục'**
  String get continueAction;

  /// No description provided for @welcomeInvite.
  ///
  /// In vi, this message translates to:
  /// **'Mời thêm bạn'**
  String get welcomeInvite;

  /// No description provided for @welcomeToGroup.
  ///
  /// In vi, this message translates to:
  /// **' vào nhóm '**
  String get welcomeToGroup;

  /// No description provided for @welcomeType.
  ///
  /// In vi, this message translates to:
  /// **'Gõ '**
  String get welcomeType;

  /// No description provided for @welcomeTo.
  ///
  /// In vi, this message translates to:
  /// **' để '**
  String get welcomeTo;

  /// No description provided for @welcomeMention.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc đến và thu hút sự chú ý'**
  String get welcomeMention;

  /// No description provided for @welcomeOfColleagues.
  ///
  /// In vi, this message translates to:
  /// **' của đồng nghiệp trong nhóm'**
  String get welcomeOfColleagues;

  /// No description provided for @storeFullKeepFailed.
  ///
  /// In vi, this message translates to:
  /// **'Kho không còn chỗ — hãy dọn bớt rồi giữ lại mục này'**
  String get storeFullKeepFailed;

  /// No description provided for @keepFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không giữ được mục này, thử lại sau'**
  String get keepFailed;

  /// No description provided for @goToOriginalMessage.
  ///
  /// In vi, this message translates to:
  /// **'Về tin nhắn gốc'**
  String get goToOriginalMessage;

  /// No description provided for @originalMessageGone.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn gốc không còn'**
  String get originalMessageGone;

  /// No description provided for @kindVoiceShort.
  ///
  /// In vi, this message translates to:
  /// **'Thoại'**
  String get kindVoiceShort;

  /// No description provided for @myDocumentsSubtitle.
  ///
  /// In vi, this message translates to:
  /// **'Lưu và đồng bộ dữ liệu giữa các thiết bị'**
  String get myDocumentsSubtitle;

  /// No description provided for @tabLinks.
  ///
  /// In vi, this message translates to:
  /// **'Liên kết'**
  String get tabLinks;

  /// No description provided for @tabTexts.
  ///
  /// In vi, this message translates to:
  /// **'Văn bản'**
  String get tabTexts;

  /// No description provided for @storageFull.
  ///
  /// In vi, this message translates to:
  /// **'Kho đã đầy. Nội dung lưu mới sẽ tự xoá sau một thời gian — dọn bớt để giữ lại.'**
  String get storageFull;

  /// No description provided for @storageNearlyFull.
  ///
  /// In vi, this message translates to:
  /// **'Kho sắp đầy. Dọn bớt để nội dung mới vẫn được giữ dài hạn.'**
  String get storageNearlyFull;

  /// No description provided for @expiresToday.
  ///
  /// In vi, this message translates to:
  /// **'Hết hạn hôm nay'**
  String get expiresToday;

  /// No description provided for @daysLeft.
  ///
  /// In vi, this message translates to:
  /// **'Còn {days} ngày'**
  String daysLeft(int days);

  /// No description provided for @unpinShort.
  ///
  /// In vi, this message translates to:
  /// **'Gỡ ghim'**
  String get unpinShort;

  /// No description provided for @notePinToggleFailed.
  ///
  /// In vi, this message translates to:
  /// **'{action} ghi chú thất bại: {error}'**
  String notePinToggleFailed(String action, String error);

  /// No description provided for @pinVerb.
  ///
  /// In vi, this message translates to:
  /// **'Ghim'**
  String get pinVerb;

  /// No description provided for @unpinVerb.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ ghim'**
  String get unpinVerb;

  /// No description provided for @createdByName.
  ///
  /// In vi, this message translates to:
  /// **'Tạo bởi {name}'**
  String createdByName(String name);

  /// No description provided for @noteCreatedBy.
  ///
  /// In vi, this message translates to:
  /// **'Tạo bởi {name} - {when}'**
  String noteCreatedBy(String name, String when);

  /// No description provided for @editedSuffix.
  ///
  /// In vi, this message translates to:
  /// **' · đã chỉnh sửa'**
  String get editedSuffix;

  /// No description provided for @saveNote.
  ///
  /// In vi, this message translates to:
  /// **'Lưu ghi chú'**
  String get saveNote;

  /// No description provided for @editNote.
  ///
  /// In vi, this message translates to:
  /// **'Sửa ghi chú'**
  String get editNote;

  /// No description provided for @bgDefault.
  ///
  /// In vi, this message translates to:
  /// **'Mặc định'**
  String get bgDefault;

  /// No description provided for @bgSoftBlue.
  ///
  /// In vi, this message translates to:
  /// **'Xanh lam dịu'**
  String get bgSoftBlue;

  /// No description provided for @bgFreshGreen.
  ///
  /// In vi, this message translates to:
  /// **'Lục tươi mát'**
  String get bgFreshGreen;

  /// No description provided for @bgDreamyPink.
  ///
  /// In vi, this message translates to:
  /// **'Hồng thơ mộng'**
  String get bgDreamyPink;

  /// No description provided for @bgWarmYellow.
  ///
  /// In vi, this message translates to:
  /// **'Vàng nắng ấm'**
  String get bgWarmYellow;

  /// No description provided for @bgMinimalGray.
  ///
  /// In vi, this message translates to:
  /// **'Xám tối giản'**
  String get bgMinimalGray;

  /// No description provided for @fileTypeAll.
  ///
  /// In vi, this message translates to:
  /// **'Loại tệp'**
  String get fileTypeAll;

  /// No description provided for @fileTypeDocument.
  ///
  /// In vi, this message translates to:
  /// **'Văn bản'**
  String get fileTypeDocument;

  /// No description provided for @fileTypeSpreadsheet.
  ///
  /// In vi, this message translates to:
  /// **'Bảng tính'**
  String get fileTypeSpreadsheet;

  /// No description provided for @fileTypePresentation.
  ///
  /// In vi, this message translates to:
  /// **'Trình chiếu'**
  String get fileTypePresentation;

  /// No description provided for @fileTypeArchive.
  ///
  /// In vi, this message translates to:
  /// **'Nén'**
  String get fileTypeArchive;

  /// No description provided for @cleanUpStorage.
  ///
  /// In vi, this message translates to:
  /// **'Dọn dẹp kho'**
  String get cleanUpStorage;

  /// No description provided for @listLoadFailedPullToRetry.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được danh sách. Kéo xuống để thử lại.'**
  String get listLoadFailedPullToRetry;

  /// No description provided for @storageEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Kho chưa có nội dung nào chiếm dung lượng.'**
  String get storageEmpty;

  /// No description provided for @selectedItemsSize.
  ///
  /// In vi, this message translates to:
  /// **'Đã chọn {count} mục · {size}'**
  String selectedItemsSize(int count, String size);

  /// No description provided for @deleteFromStorageTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xoá khỏi kho?'**
  String get deleteFromStorageTitle;

  /// No description provided for @deleteFromStorageBody.
  ///
  /// In vi, this message translates to:
  /// **'Xoá {count} mục và giải phóng {size}.\nNội dung đã xoá không khôi phục được.'**
  String deleteFromStorageBody(int count, String size);

  /// No description provided for @freedSpace.
  ///
  /// In vi, this message translates to:
  /// **'Đã giải phóng {size}'**
  String freedSpace(String size);

  /// No description provided for @deleteUnsuccessful.
  ///
  /// In vi, this message translates to:
  /// **'Xoá không thành công, thử lại sau'**
  String get deleteUnsuccessful;

  /// No description provided for @movedToLongTerm.
  ///
  /// In vi, this message translates to:
  /// **'Đã chuyển sang lưu dài hạn'**
  String get movedToLongTerm;

  /// No description provided for @filePreviewUnavailable.
  ///
  /// In vi, this message translates to:
  /// **'Tệp không xem trước được'**
  String get filePreviewUnavailable;

  /// No description provided for @originalMessageUnavailable.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn gốc không còn khả dụng'**
  String get originalMessageUnavailable;

  /// No description provided for @expiringSoon.
  ///
  /// In vi, this message translates to:
  /// **'Sắp hết hạn'**
  String get expiringSoon;

  /// No description provided for @keepLongTerm.
  ///
  /// In vi, this message translates to:
  /// **'Giữ dài hạn'**
  String get keepLongTerm;

  /// No description provided for @openMyDocumentsFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được My Documents'**
  String get openMyDocumentsFailed;

  /// No description provided for @myDocumentsIntroTitle.
  ///
  /// In vi, this message translates to:
  /// **'Không gian lưu trữ của riêng bạn'**
  String get myDocumentsIntroTitle;

  /// No description provided for @myDocumentsIntroBody.
  ///
  /// In vi, this message translates to:
  /// **'My Documents giúp bạn lưu ảnh, video, tệp, hoặc cất lại tin nhắn từ mọi cuộc trò chuyện. Ghim để mở nhanh ở lần sau.'**
  String get myDocumentsIntroBody;

  /// No description provided for @myDocumentsPinned.
  ///
  /// In vi, this message translates to:
  /// **'Đã ghim My Documents'**
  String get myDocumentsPinned;

  /// No description provided for @pinFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Ghim thất bại'**
  String get pinFailedAction;

  /// No description provided for @storageUsed.
  ///
  /// In vi, this message translates to:
  /// **'Đã dùng {used} / {quota}'**
  String storageUsed(String used, String quota);

  /// No description provided for @temporaryItemsWillExpire.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục lưu tạm sẽ tự xoá khi hết hạn'**
  String temporaryItemsWillExpire(int count);

  /// No description provided for @cleanUp.
  ///
  /// In vi, this message translates to:
  /// **'Dọn dẹp'**
  String get cleanUp;

  /// No description provided for @temporaryItemsSummary.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục đang lưu tạm · {size}'**
  String temporaryItemsSummary(int count, String size);

  /// No description provided for @viewNote.
  ///
  /// In vi, this message translates to:
  /// **'Xem ghi chú'**
  String get viewNote;

  /// No description provided for @noteCreateFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Tạo ghi chú thất bại'**
  String get noteCreateFailedAction;

  /// No description provided for @noteEditFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Sửa ghi chú thất bại'**
  String get noteEditFailedAction;

  /// No description provided for @deleteNoteTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xoá ghi chú?'**
  String get deleteNoteTitle;

  /// No description provided for @deleteNoteBody.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú sẽ bị xoá khỏi bảng tin của mọi người.'**
  String get deleteNoteBody;

  /// No description provided for @deleteNoteFailed.
  ///
  /// In vi, this message translates to:
  /// **'Xoá ghi chú thất bại'**
  String get deleteNoteFailed;

  /// No description provided for @pollCreateFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Tạo bình chọn thất bại'**
  String get pollCreateFailedAction;

  /// No description provided for @pollVoteFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Bình chọn thất bại'**
  String get pollVoteFailedAction;

  /// No description provided for @unpinFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Gỡ ghim thất bại'**
  String get unpinFailedAction;

  /// No description provided for @endPollFailed.
  ///
  /// In vi, this message translates to:
  /// **'Kết thúc bình chọn thất bại'**
  String get endPollFailed;

  /// No description provided for @featureInDevelopmentPlain.
  ///
  /// In vi, this message translates to:
  /// **'Tính năng đang được phát triển'**
  String get featureInDevelopmentPlain;

  /// No description provided for @nicknameExplanation.
  ///
  /// In vi, this message translates to:
  /// **'Tên gợi nhớ giúp bạn nhận biết đồng nghiệp dễ dàng hơn, chỉ hiển thị với riêng bạn.'**
  String get nicknameExplanation;

  /// No description provided for @nicknameHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tên gợi nhớ'**
  String get nicknameHint;

  /// No description provided for @nicknameUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Đã cập nhật tên gợi nhớ'**
  String get nicknameUpdated;

  /// No description provided for @updateFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật thất bại'**
  String get updateFailedAction;

  /// No description provided for @contentLabel.
  ///
  /// In vi, this message translates to:
  /// **'Nội dung'**
  String get contentLabel;

  /// No description provided for @noteContentHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập nội dung hoặc dán liên kết'**
  String get noteContentHint;

  /// No description provided for @pinConversationNote.
  ///
  /// In vi, this message translates to:
  /// **'Ghim ghi chú hội thoại'**
  String get pinConversationNote;

  /// No description provided for @copyContent.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép nội dung'**
  String get copyContent;

  /// No description provided for @noteCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép ghi chú'**
  String get noteCopied;

  /// No description provided for @remindersLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được danh sách nhắc hẹn'**
  String get remindersLoadFailed;

  /// No description provided for @appointmentCreateFailedShort.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhắc hẹn thất bại'**
  String get appointmentCreateFailedShort;

  /// No description provided for @appointmentUpdateFailedShort.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật nhắc hẹn thất bại'**
  String get appointmentUpdateFailedShort;

  /// No description provided for @cancelNamedAppointment.
  ///
  /// In vi, this message translates to:
  /// **'Huỷ nhắc hẹn \"{title}\"?'**
  String cancelNamedAppointment(String title);

  /// No description provided for @appointmentCancelFailedShort.
  ///
  /// In vi, this message translates to:
  /// **'Huỷ nhắc hẹn thất bại'**
  String get appointmentCancelFailedShort;

  /// No description provided for @pastSection.
  ///
  /// In vi, this message translates to:
  /// **'Đã qua'**
  String get pastSection;

  /// No description provided for @changeChatBackground.
  ///
  /// In vi, this message translates to:
  /// **'Thay đổi hình nền chat'**
  String get changeChatBackground;

  /// No description provided for @backgroundFromPhotoApplied.
  ///
  /// In vi, this message translates to:
  /// **'Đã áp dụng hình nền từ ảnh'**
  String get backgroundFromPhotoApplied;

  /// No description provided for @backgroundApplied.
  ///
  /// In vi, this message translates to:
  /// **'Đã áp dụng hình nền \"{name}\"'**
  String backgroundApplied(String name);

  /// No description provided for @photoFromDevice.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh từ thiết bị'**
  String get photoFromDevice;

  /// No description provided for @filterByFileType.
  ///
  /// In vi, this message translates to:
  /// **'Lọc theo loại tệp'**
  String get filterByFileType;

  /// No description provided for @noResultsFound.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy kết quả nào'**
  String get noResultsFound;

  /// No description provided for @deleteFileFailed.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi xóa tệp'**
  String get deleteFileFailed;

  /// No description provided for @actionsTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Tác vụ'**
  String get actionsTooltip;

  /// No description provided for @gridColumnsChanged.
  ///
  /// In vi, this message translates to:
  /// **'Đã đổi bố cục thành {count} cột'**
  String gridColumnsChanged(int count);

  /// No description provided for @shareSuccess.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ thành công!'**
  String get shareSuccess;

  /// No description provided for @shareFailedAction.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ thất bại'**
  String get shareFailedAction;

  /// No description provided for @allConversationsLoaded.
  ///
  /// In vi, this message translates to:
  /// **'Đã tải toàn bộ cuộc trò chuyện'**
  String get allConversationsLoaded;

  /// No description provided for @createGroupInDevelopment.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhóm mới đang được phát triển'**
  String get createGroupInDevelopment;

  /// No description provided for @callRinging.
  ///
  /// In vi, this message translates to:
  /// **'Đang đổ chuông...'**
  String get callRinging;

  /// No description provided for @callConnecting.
  ///
  /// In vi, this message translates to:
  /// **'Đang kết nối...'**
  String get callConnecting;

  /// No description provided for @callReconnecting.
  ///
  /// In vi, this message translates to:
  /// **'Đang kết nối lại...'**
  String get callReconnecting;

  /// No description provided for @youAreSharingScreen.
  ///
  /// In vi, this message translates to:
  /// **'Bạn đang chia sẻ màn hình'**
  String get youAreSharingScreen;

  /// No description provided for @someoneSharingScreen.
  ///
  /// In vi, this message translates to:
  /// **'{name} đang chia sẻ màn hình'**
  String someoneSharingScreen(String name);

  /// No description provided for @mutedLabel.
  ///
  /// In vi, this message translates to:
  /// **'Đang tắt tiếng'**
  String get mutedLabel;

  /// No description provided for @namesMuted.
  ///
  /// In vi, this message translates to:
  /// **'{names} đang tắt tiếng'**
  String namesMuted(String names);

  /// No description provided for @incomingVideoCall.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi video đến...'**
  String get incomingVideoCall;

  /// No description provided for @incomingVoiceCall.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi thoại đến...'**
  String get incomingVoiceCall;

  /// No description provided for @incomingGroupVideoCall.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi video đến (nhóm)...'**
  String get incomingGroupVideoCall;

  /// No description provided for @incomingGroupVoiceCall.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi thoại đến (nhóm)...'**
  String get incomingGroupVoiceCall;

  /// No description provided for @unmuteMic.
  ///
  /// In vi, this message translates to:
  /// **'Bật tiếng'**
  String get unmuteMic;

  /// No description provided for @lowerHand.
  ///
  /// In vi, this message translates to:
  /// **'Hạ tay'**
  String get lowerHand;

  /// No description provided for @raiseHand.
  ///
  /// In vi, this message translates to:
  /// **'Giơ tay'**
  String get raiseHand;

  /// No description provided for @speakerView.
  ///
  /// In vi, this message translates to:
  /// **'Chế độ người nói'**
  String get speakerView;

  /// No description provided for @gridView.
  ///
  /// In vi, this message translates to:
  /// **'Chế độ lưới'**
  String get gridView;

  /// No description provided for @stopSharing.
  ///
  /// In vi, this message translates to:
  /// **'Dừng chia sẻ'**
  String get stopSharing;

  /// No description provided for @shareScreen.
  ///
  /// In vi, this message translates to:
  /// **'Chia sẻ màn hình'**
  String get shareScreen;

  /// No description provided for @turnOffCamera.
  ///
  /// In vi, this message translates to:
  /// **'Tắt camera'**
  String get turnOffCamera;

  /// No description provided for @turnOnCamera.
  ///
  /// In vi, this message translates to:
  /// **'Bật camera'**
  String get turnOnCamera;

  /// No description provided for @screenShareFailedMac.
  ///
  /// In vi, this message translates to:
  /// **'Không chia sẻ được màn hình. Hãy mở System Settings › Privacy & Security › Screen Recording và cấp quyền cho ứng dụng, sau đó thử lại.'**
  String get screenShareFailedMac;

  /// No description provided for @screenShareFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không chia sẻ được màn hình. Vui lòng thử lại.'**
  String get screenShareFailed;

  /// No description provided for @inviting.
  ///
  /// In vi, this message translates to:
  /// **'Đang mời…'**
  String get inviting;

  /// No description provided for @inviteAction.
  ///
  /// In vi, this message translates to:
  /// **'Mời'**
  String get inviteAction;

  /// No description provided for @inviteCount.
  ///
  /// In vi, this message translates to:
  /// **'Mời {count} người'**
  String inviteCount(int count);

  /// No description provided for @speakerShort.
  ///
  /// In vi, this message translates to:
  /// **'Người nói'**
  String get speakerShort;

  /// No description provided for @gridShort.
  ///
  /// In vi, this message translates to:
  /// **'Dạng lưới'**
  String get gridShort;

  /// No description provided for @yourScreen.
  ///
  /// In vi, this message translates to:
  /// **'Màn hình của bạn'**
  String get yourScreen;

  /// No description provided for @screenOf.
  ///
  /// In vi, this message translates to:
  /// **'Màn hình · {name}'**
  String screenOf(String name);

  /// No description provided for @pollAlreadyOpen.
  ///
  /// In vi, this message translates to:
  /// **'Đang có một bình chọn mở, hãy đóng nó trước'**
  String get pollAlreadyOpen;

  /// No description provided for @pollCreateFailedShort.
  ///
  /// In vi, this message translates to:
  /// **'Không tạo được bình chọn'**
  String get pollCreateFailedShort;

  /// No description provided for @voteLockedOrClosed.
  ///
  /// In vi, this message translates to:
  /// **'Phiếu đã được chốt hoặc bình chọn đã đóng'**
  String get voteLockedOrClosed;

  /// No description provided for @voteSendFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không gửi được phiếu'**
  String get voteSendFailed;

  /// No description provided for @questionInvalid.
  ///
  /// In vi, this message translates to:
  /// **'Câu hỏi không hợp lệ'**
  String get questionInvalid;

  /// No description provided for @questionSendFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không gửi được câu hỏi'**
  String get questionSendFailed;

  /// No description provided for @participant.
  ///
  /// In vi, this message translates to:
  /// **'Người tham gia'**
  String get participant;

  /// No description provided for @answered.
  ///
  /// In vi, this message translates to:
  /// **'Đã trả lời'**
  String get answered;

  /// No description provided for @entireScreen.
  ///
  /// In vi, this message translates to:
  /// **'Toàn màn hình · {name}'**
  String entireScreen(String name);

  /// No description provided for @callTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi'**
  String get callTitle;

  /// No description provided for @peopleInCall.
  ///
  /// In vi, this message translates to:
  /// **'{count} người trong cuộc gọi'**
  String peopleInCall(int count);

  /// No description provided for @waitingForOthers.
  ///
  /// In vi, this message translates to:
  /// **'Đang chờ người khác...'**
  String get waitingForOthers;

  /// No description provided for @fullScreenIntentTitle.
  ///
  /// In vi, this message translates to:
  /// **'Bật hiển thị cuộc gọi đến'**
  String get fullScreenIntentTitle;

  /// No description provided for @fullScreenIntentBody.
  ///
  /// In vi, this message translates to:
  /// **'Android chưa cho phép ứng dụng hiện màn hình cuộc gọi đến khi máy đang khoá. Nếu không bật, bạn chỉ thấy một thông báo nhỏ và dễ nhỡ cuộc gọi.\n\nTrong màn hình Cài đặt vừa mở, hãy bật \"Thông báo toàn màn hình\".'**
  String get fullScreenIntentBody;

  /// No description provided for @openSettings.
  ///
  /// In vi, this message translates to:
  /// **'Mở Cài đặt'**
  String get openSettings;

  /// No description provided for @micPermissionNeeded.
  ///
  /// In vi, this message translates to:
  /// **'Cần quyền micro'**
  String get micPermissionNeeded;

  /// No description provided for @micPermissionForCall.
  ///
  /// In vi, this message translates to:
  /// **'Hãy cấp quyền micro cho ứng dụng trong Cài đặt để nghe cuộc gọi.'**
  String get micPermissionForCall;

  /// No description provided for @groupCall.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi nhóm'**
  String get groupCall;

  /// No description provided for @joinCallFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tham gia được cuộc gọi'**
  String get joinCallFailed;

  /// No description provided for @callOngoingWithCount.
  ///
  /// In vi, this message translates to:
  /// **'Cuộc gọi đang diễn ra · {count} người'**
  String callOngoingWithCount(int count);

  /// No description provided for @speakerphone.
  ///
  /// In vi, this message translates to:
  /// **'Loa ngoài'**
  String get speakerphone;

  /// No description provided for @sendReaction.
  ///
  /// In vi, this message translates to:
  /// **'Thả cảm xúc'**
  String get sendReaction;

  /// No description provided for @raisedHandsList.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách giơ tay'**
  String get raisedHandsList;

  /// No description provided for @addPeople.
  ///
  /// In vi, this message translates to:
  /// **'Thêm người'**
  String get addPeople;

  /// No description provided for @qaTitle.
  ///
  /// In vi, this message translates to:
  /// **'Hỏi – Đáp'**
  String get qaTitle;

  /// No description provided for @cameraPermissionNeeded.
  ///
  /// In vi, this message translates to:
  /// **'Cần cấp quyền camera trong Cài đặt'**
  String get cameraPermissionNeeded;

  /// No description provided for @switchCamera.
  ///
  /// In vi, this message translates to:
  /// **'Đổi camera'**
  String get switchCamera;

  /// No description provided for @replaceSharerTitle.
  ///
  /// In vi, this message translates to:
  /// **'Thay thế người đang chia sẻ?'**
  String get replaceSharerTitle;

  /// No description provided for @replaceSharerBody.
  ///
  /// In vi, this message translates to:
  /// **'Đang có người chia sẻ màn hình. Bắt đầu chia sẻ sẽ dừng phần trình bày của họ.'**
  String get replaceSharerBody;

  /// No description provided for @replace.
  ///
  /// In vi, this message translates to:
  /// **'Thay thế'**
  String get replace;

  /// No description provided for @invitedToCall.
  ///
  /// In vi, this message translates to:
  /// **'Đã mời {count} người vào cuộc gọi'**
  String invitedToCall(int count);

  /// No description provided for @inviteFailed.
  ///
  /// In vi, this message translates to:
  /// **'Mời thất bại'**
  String get inviteFailed;

  /// No description provided for @addPeopleToCall.
  ///
  /// In vi, this message translates to:
  /// **'Thêm người vào cuộc gọi'**
  String get addPeopleToCall;

  /// No description provided for @inviteSearchHint.
  ///
  /// In vi, this message translates to:
  /// **'Gõ tên hoặc @username để tìm người muốn mời.'**
  String get inviteSearchHint;

  /// No description provided for @reactionsLabel.
  ///
  /// In vi, this message translates to:
  /// **'Cảm xúc'**
  String get reactionsLabel;

  /// No description provided for @handsRaised.
  ///
  /// In vi, this message translates to:
  /// **'Đang giơ tay'**
  String get handsRaised;

  /// No description provided for @youAreSharingThisScreen.
  ///
  /// In vi, this message translates to:
  /// **'Bạn đang chia sẻ màn hình này'**
  String get youAreSharingThisScreen;

  /// No description provided for @question.
  ///
  /// In vi, this message translates to:
  /// **'Câu hỏi'**
  String get question;

  /// No description provided for @optionNumber.
  ///
  /// In vi, this message translates to:
  /// **'Phương án {number}'**
  String optionNumber(int number);

  /// No description provided for @startPoll.
  ///
  /// In vi, this message translates to:
  /// **'Bắt đầu bình chọn'**
  String get startPoll;

  /// No description provided for @singleChoice.
  ///
  /// In vi, this message translates to:
  /// **'Một lựa chọn'**
  String get singleChoice;

  /// No description provided for @multipleChoice.
  ///
  /// In vi, this message translates to:
  /// **'Nhiều lựa chọn'**
  String get multipleChoice;

  /// No description provided for @closePollFailedShort.
  ///
  /// In vi, this message translates to:
  /// **'Không đóng được bình chọn'**
  String get closePollFailedShort;

  /// No description provided for @closedLabel.
  ///
  /// In vi, this message translates to:
  /// **'Đã đóng'**
  String get closedLabel;

  /// No description provided for @submitVote.
  ///
  /// In vi, this message translates to:
  /// **'Gửi phiếu'**
  String get submitVote;

  /// No description provided for @voteLocked.
  ///
  /// In vi, this message translates to:
  /// **'Bạn đã bỏ phiếu — phiếu đã được chốt'**
  String get voteLocked;

  /// No description provided for @upvoteFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không cập nhật được upvote'**
  String get upvoteFailed;

  /// No description provided for @statusUpdateFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không cập nhật được trạng thái'**
  String get statusUpdateFailed;

  /// No description provided for @qaWithCount.
  ///
  /// In vi, this message translates to:
  /// **'Hỏi – Đáp ({count})'**
  String qaWithCount(int count);

  /// No description provided for @noQuestions.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có câu hỏi nào'**
  String get noQuestions;

  /// No description provided for @askQuestionHint.
  ///
  /// In vi, this message translates to:
  /// **'Đặt câu hỏi...'**
  String get askQuestionHint;

  /// No description provided for @handsRaisedCount.
  ///
  /// In vi, this message translates to:
  /// **'Đang giơ tay ({count})'**
  String handsRaisedCount(int count);

  /// No description provided for @noRaisedHands.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có ai giơ tay'**
  String get noRaisedHands;

  /// No description provided for @listSourcesFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không liệt kê được nguồn: {error}'**
  String listSourcesFailed(String error);

  /// No description provided for @noShareSources.
  ///
  /// In vi, this message translates to:
  /// **'Không có nguồn nào để chia sẻ'**
  String get noShareSources;

  /// No description provided for @chooseWhatToShare.
  ///
  /// In vi, this message translates to:
  /// **'Chọn nội dung để chia sẻ'**
  String get chooseWhatToShare;

  /// No description provided for @shareSourceHint.
  ///
  /// In vi, this message translates to:
  /// **'Chọn một Màn hình để chia sẻ toàn bộ (đổi tab/ứng dụng vẫn thấy). Chọn một Cửa sổ chỉ chia sẻ đúng ứng dụng đó.'**
  String get shareSourceHint;

  /// No description provided for @personalStickerTab.
  ///
  /// In vi, this message translates to:
  /// **'Của tôi'**
  String get personalStickerTab;

  /// No description provided for @personalStickerEmptyTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có sticker nào'**
  String get personalStickerEmptyTitle;

  /// No description provided for @personalStickerEmptyHint.
  ///
  /// In vi, this message translates to:
  /// **'Bấm + để tạo sticker từ ảnh của bạn'**
  String get personalStickerEmptyHint;

  /// No description provided for @personalStickerCreate.
  ///
  /// In vi, this message translates to:
  /// **'Tạo sticker'**
  String get personalStickerCreate;

  /// No description provided for @personalStickerCreateAction.
  ///
  /// In vi, this message translates to:
  /// **'Tạo'**
  String get personalStickerCreateAction;

  /// No description provided for @personalStickerCropHint.
  ///
  /// In vi, this message translates to:
  /// **'Kéo khung hoặc các góc để chọn phần ảnh làm sticker'**
  String get personalStickerCropHint;

  /// No description provided for @personalStickerProcessing.
  ///
  /// In vi, this message translates to:
  /// **'Đang tạo sticker…'**
  String get personalStickerProcessing;

  /// No description provided for @personalStickerCreated.
  ///
  /// In vi, this message translates to:
  /// **'Đã thêm vào Sticker của tôi'**
  String get personalStickerCreated;

  /// No description provided for @personalStickerAlreadyExists.
  ///
  /// In vi, this message translates to:
  /// **'Sticker đã có trong bộ sưu tập'**
  String get personalStickerAlreadyExists;

  /// No description provided for @personalStickerSaveAsSticker.
  ///
  /// In vi, this message translates to:
  /// **'Lưu thành sticker'**
  String get personalStickerSaveAsSticker;

  /// No description provided for @personalStickerDelete.
  ///
  /// In vi, this message translates to:
  /// **'Xoá khỏi Sticker của tôi'**
  String get personalStickerDelete;

  /// No description provided for @personalStickerDeleteConfirmTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xoá sticker này?'**
  String get personalStickerDeleteConfirmTitle;

  /// No description provided for @personalStickerDeleteConfirmBody.
  ///
  /// In vi, this message translates to:
  /// **'Sticker sẽ biến mất khỏi bộ sưu tập của bạn. Các tin đã gửi vẫn hiển thị bình thường.'**
  String get personalStickerDeleteConfirmBody;

  /// No description provided for @personalStickerDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá sticker'**
  String get personalStickerDeleted;

  /// No description provided for @personalStickerDeleteFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không xoá được sticker'**
  String get personalStickerDeleteFailed;

  /// No description provided for @personalStickerCreateFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tạo được sticker'**
  String get personalStickerCreateFailed;

  /// No description provided for @personalStickerSaveFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu được sticker'**
  String get personalStickerSaveFailed;

  /// No description provided for @personalStickerLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được Sticker của tôi'**
  String get personalStickerLoadFailed;

  /// No description provided for @personalStickerCollectionFull.
  ///
  /// In vi, this message translates to:
  /// **'Bộ sưu tập đã đủ {max} sticker, hãy xoá bớt để thêm mới'**
  String personalStickerCollectionFull(int max);

  /// No description provided for @personalStickerDailyLimit.
  ///
  /// In vi, this message translates to:
  /// **'Bạn đã dùng hết {limit} lượt tạo sticker hôm nay, hãy thử lại vào ngày mai'**
  String personalStickerDailyLimit(int limit);

  /// No description provided for @personalStickerFileTooLarge.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh quá nặng để làm sticker'**
  String get personalStickerFileTooLarge;

  /// No description provided for @personalStickerUnsupportedFormat.
  ///
  /// In vi, this message translates to:
  /// **'Định dạng này chưa dùng được để làm sticker. Hãy chọn ảnh JPG, PNG hoặc WebP.'**
  String get personalStickerUnsupportedFormat;

  /// No description provided for @personalStickerInvalidImage.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh bị lỗi nên không đọc được. Hãy thử ảnh khác.'**
  String get personalStickerInvalidImage;

  /// No description provided for @personalStickerGifNotSupported.
  ///
  /// In vi, this message translates to:
  /// **'Sticker chỉ dùng ảnh tĩnh nên chưa nhận ảnh GIF. Hãy chọn ảnh JPG, PNG hoặc WebP.'**
  String get personalStickerGifNotSupported;

  /// No description provided for @personalStickerAnimatedNotice.
  ///
  /// In vi, this message translates to:
  /// **'Đây là ảnh động. Sticker chỉ lấy khung hình đầu tiên nên sẽ không chuyển động.'**
  String get personalStickerAnimatedNotice;

  /// No description provided for @personalStickerImageTooLarge.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh quá lớn, hãy chọn ảnh nhỏ hơn'**
  String get personalStickerImageTooLarge;

  /// No description provided for @personalStickerBadAspectRatio.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh quá dài hoặc quá dẹt để làm sticker'**
  String get personalStickerBadAspectRatio;

  /// No description provided for @personalStickerBusy.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ đang bận xử lý ảnh, vui lòng thử lại sau ít phút'**
  String get personalStickerBusy;

  /// No description provided for @personalStickerNotPersonal.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ lưu được sticker cá nhân'**
  String get personalStickerNotPersonal;

  /// No description provided for @personalStickerRemovedOnSend.
  ///
  /// In vi, this message translates to:
  /// **'Sticker này đã bị xoá khỏi bộ sưu tập'**
  String get personalStickerRemovedOnSend;

  /// No description provided for @personalStickerNotOwned.
  ///
  /// In vi, this message translates to:
  /// **'Không thể gửi sticker cá nhân của người khác'**
  String get personalStickerNotOwned;

  /// No description provided for @privacyPolicy.
  ///
  /// In vi, this message translates to:
  /// **'Chính sách quyền riêng tư'**
  String get privacyPolicy;

  /// No description provided for @privacyPolicyOpenFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được trang chính sách quyền riêng tư'**
  String get privacyPolicyOpenFailed;

  /// No description provided for @formatUnderline.
  ///
  /// In vi, this message translates to:
  /// **'Gạch chân'**
  String get formatUnderline;

  /// No description provided for @formatCode.
  ///
  /// In vi, this message translates to:
  /// **'Code'**
  String get formatCode;

  /// No description provided for @formatFontSize.
  ///
  /// In vi, this message translates to:
  /// **'Cỡ chữ'**
  String get formatFontSize;

  /// No description provided for @formatTextColor.
  ///
  /// In vi, this message translates to:
  /// **'Màu chữ'**
  String get formatTextColor;

  /// No description provided for @formatClear.
  ///
  /// In vi, this message translates to:
  /// **'Xoá định dạng'**
  String get formatClear;

  /// No description provided for @formatBulletList.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách gạch đầu dòng'**
  String get formatBulletList;

  /// No description provided for @formatNumberedList.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách đánh số'**
  String get formatNumberedList;

  /// No description provided for @formatIndent.
  ///
  /// In vi, this message translates to:
  /// **'Tăng thụt lề'**
  String get formatIndent;

  /// No description provided for @formatOutdent.
  ///
  /// In vi, this message translates to:
  /// **'Giảm thụt lề'**
  String get formatOutdent;

  /// No description provided for @formatUndo.
  ///
  /// In vi, this message translates to:
  /// **'Hoàn tác'**
  String get formatUndo;

  /// No description provided for @formatRedo.
  ///
  /// In vi, this message translates to:
  /// **'Làm lại'**
  String get formatRedo;

  /// No description provided for @formatExpandComposer.
  ///
  /// In vi, this message translates to:
  /// **'Phóng to ô soạn'**
  String get formatExpandComposer;

  /// No description provided for @formatCollapseComposer.
  ///
  /// In vi, this message translates to:
  /// **'Thu nhỏ ô soạn'**
  String get formatCollapseComposer;

  /// No description provided for @formatSizeSmall.
  ///
  /// In vi, this message translates to:
  /// **'Nhỏ'**
  String get formatSizeSmall;

  /// No description provided for @formatSizeNormal.
  ///
  /// In vi, this message translates to:
  /// **'Thường'**
  String get formatSizeNormal;

  /// No description provided for @formatSizeLarge.
  ///
  /// In vi, this message translates to:
  /// **'Lớn'**
  String get formatSizeLarge;

  /// No description provided for @formatSizeExtraLarge.
  ///
  /// In vi, this message translates to:
  /// **'Rất lớn'**
  String get formatSizeExtraLarge;

  /// No description provided for @formatColorDefault.
  ///
  /// In vi, this message translates to:
  /// **'Mặc định'**
  String get formatColorDefault;

  /// No description provided for @formatColorRed.
  ///
  /// In vi, this message translates to:
  /// **'Đỏ'**
  String get formatColorRed;

  /// No description provided for @formatColorOrange.
  ///
  /// In vi, this message translates to:
  /// **'Cam'**
  String get formatColorOrange;

  /// No description provided for @formatColorYellow.
  ///
  /// In vi, this message translates to:
  /// **'Vàng'**
  String get formatColorYellow;

  /// No description provided for @formatColorGreen.
  ///
  /// In vi, this message translates to:
  /// **'Xanh lá'**
  String get formatColorGreen;

  /// No description provided for @formatColorBlue.
  ///
  /// In vi, this message translates to:
  /// **'Xanh dương'**
  String get formatColorBlue;

  /// No description provided for @formatColorPurple.
  ///
  /// In vi, this message translates to:
  /// **'Tím'**
  String get formatColorPurple;

  /// No description provided for @formatHintWithShortcut.
  ///
  /// In vi, this message translates to:
  /// **'Nhấn {shortcut} để định dạng tin nhắn'**
  String formatHintWithShortcut(String shortcut);

  /// No description provided for @formatTooLarge.
  ///
  /// In vi, this message translates to:
  /// **'Tin nhắn có quá nhiều định dạng'**
  String get formatTooLarge;

  /// No description provided for @errLdapUnavailable.
  ///
  /// In vi, this message translates to:
  /// **'Không kết nối được máy chủ xác thực của công ty. Vui lòng thử lại sau.'**
  String get errLdapUnavailable;

  /// No description provided for @errLdapAccessDenied.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản của bạn chưa được cấp quyền dùng ứng dụng. Vui lòng liên hệ quản trị viên.'**
  String get errLdapAccessDenied;

  /// No description provided for @errPasswordManagedByLdap.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu tài khoản này do hệ thống của công ty quản lý. Vui lòng đổi mật khẩu ở đó.'**
  String get errPasswordManagedByLdap;

  /// No description provided for @authSourceLdapBadge.
  ///
  /// In vi, this message translates to:
  /// **'LDAP'**
  String get authSourceLdapBadge;

  /// No description provided for @auditLogTitle.
  ///
  /// In vi, this message translates to:
  /// **'Nhật ký hoạt động'**
  String get auditLogTitle;

  /// No description provided for @auditLogDescription.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập, đổi mật khẩu và thao tác quản trị. Giữ tối thiểu 12 tháng.'**
  String get auditLogDescription;

  /// No description provided for @auditFilterAll.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả sự kiện'**
  String get auditFilterAll;

  /// No description provided for @auditEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có sự kiện nào'**
  String get auditEmpty;

  /// No description provided for @auditLoadMore.
  ///
  /// In vi, this message translates to:
  /// **'Tải thêm'**
  String get auditLoadMore;

  /// No description provided for @auditFailedBadge.
  ///
  /// In vi, this message translates to:
  /// **'Thất bại'**
  String get auditFailedBadge;

  /// No description provided for @auditActionLoginSucceeded.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập'**
  String get auditActionLoginSucceeded;

  /// No description provided for @auditActionLoginFailed.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập thất bại'**
  String get auditActionLoginFailed;

  /// No description provided for @auditActionPasswordChanged.
  ///
  /// In vi, this message translates to:
  /// **'Tự đổi mật khẩu'**
  String get auditActionPasswordChanged;

  /// No description provided for @auditActionUserCreated.
  ///
  /// In vi, this message translates to:
  /// **'Tạo tài khoản'**
  String get auditActionUserCreated;

  /// No description provided for @auditActionUserUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Sửa thông tin tài khoản'**
  String get auditActionUserUpdated;

  /// No description provided for @auditActionUserPasswordReset.
  ///
  /// In vi, this message translates to:
  /// **'Đặt lại mật khẩu'**
  String get auditActionUserPasswordReset;

  /// No description provided for @auditActionUserRoleChanged.
  ///
  /// In vi, this message translates to:
  /// **'Đổi quyền'**
  String get auditActionUserRoleChanged;

  /// No description provided for @auditActionUserDeactivated.
  ///
  /// In vi, this message translates to:
  /// **'Khoá tài khoản'**
  String get auditActionUserDeactivated;

  /// No description provided for @auditActionUserReactivated.
  ///
  /// In vi, this message translates to:
  /// **'Mở khoá tài khoản'**
  String get auditActionUserReactivated;

  /// No description provided for @twoFactorTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xác thực 2 lớp'**
  String get twoFactorTitle;

  /// No description provided for @twoFactorDescription.
  ///
  /// In vi, this message translates to:
  /// **'Ngoài mật khẩu, mỗi lần đăng nhập cần thêm mã 6 số từ ứng dụng Google Authenticator hoặc Microsoft Authenticator trên điện thoại.'**
  String get twoFactorDescription;

  /// No description provided for @twoFactorStatusOn.
  ///
  /// In vi, this message translates to:
  /// **'Đang bật'**
  String get twoFactorStatusOn;

  /// No description provided for @twoFactorStatusOff.
  ///
  /// In vi, this message translates to:
  /// **'Đang tắt'**
  String get twoFactorStatusOff;

  /// No description provided for @twoFactorRecoveryRemaining.
  ///
  /// In vi, this message translates to:
  /// **'Còn {count} mã dự phòng'**
  String twoFactorRecoveryRemaining(int count);

  /// No description provided for @twoFactorEnable.
  ///
  /// In vi, this message translates to:
  /// **'Bật xác thực 2 lớp'**
  String get twoFactorEnable;

  /// No description provided for @twoFactorDisable.
  ///
  /// In vi, this message translates to:
  /// **'Tắt xác thực 2 lớp'**
  String get twoFactorDisable;

  /// No description provided for @twoFactorScanQr.
  ///
  /// In vi, this message translates to:
  /// **'1. Mở ứng dụng Authenticator và quét mã QR này'**
  String get twoFactorScanQr;

  /// No description provided for @twoFactorManualKey.
  ///
  /// In vi, this message translates to:
  /// **'Không quét được? Nhập khoá này vào ứng dụng:'**
  String get twoFactorManualKey;

  /// No description provided for @twoFactorEnterCode.
  ///
  /// In vi, this message translates to:
  /// **'2. Nhập mã 6 số đang hiện trong ứng dụng'**
  String get twoFactorEnterCode;

  /// No description provided for @twoFactorCodeHint.
  ///
  /// In vi, this message translates to:
  /// **'Mã 6 số'**
  String get twoFactorCodeHint;

  /// No description provided for @twoFactorConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận'**
  String get twoFactorConfirm;

  /// No description provided for @twoFactorRecoveryTitle.
  ///
  /// In vi, this message translates to:
  /// **'Lưu mã dự phòng'**
  String get twoFactorRecoveryTitle;

  /// No description provided for @twoFactorRecoveryBody.
  ///
  /// In vi, this message translates to:
  /// **'Mỗi mã dùng được một lần khi bạn mất điện thoại. Hãy lưu ở nơi an toàn — đây là lần duy nhất các mã này được hiện.'**
  String get twoFactorRecoveryBody;

  /// No description provided for @twoFactorCopyCodes.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép tất cả'**
  String get twoFactorCopyCodes;

  /// No description provided for @twoFactorCodesCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép mã dự phòng'**
  String get twoFactorCodesCopied;

  /// No description provided for @twoFactorDone.
  ///
  /// In vi, this message translates to:
  /// **'Tôi đã lưu xong'**
  String get twoFactorDone;

  /// No description provided for @twoFactorDisableBody.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mã 6 số hiện tại hoặc một mã dự phòng để tắt xác thực 2 lớp.'**
  String get twoFactorDisableBody;

  /// No description provided for @twoFactorLoginTitle.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mã xác thực'**
  String get twoFactorLoginTitle;

  /// No description provided for @twoFactorLoginBody.
  ///
  /// In vi, this message translates to:
  /// **'Mở ứng dụng Authenticator trên điện thoại và nhập mã 6 số. Mất điện thoại? Nhập một mã dự phòng.'**
  String get twoFactorLoginBody;

  /// No description provided for @twoFactorCodeOrRecoveryHint.
  ///
  /// In vi, this message translates to:
  /// **'Mã 6 số hoặc mã dự phòng'**
  String get twoFactorCodeOrRecoveryHint;

  /// No description provided for @twoFactorForcedTitle.
  ///
  /// In vi, this message translates to:
  /// **'Công ty yêu cầu bật xác thực 2 lớp'**
  String get twoFactorForcedTitle;

  /// No description provided for @twoFactorForcedBody.
  ///
  /// In vi, this message translates to:
  /// **'Bạn cần bật xác thực 2 lớp trước khi tiếp tục sử dụng ứng dụng.'**
  String get twoFactorForcedBody;

  /// No description provided for @twoFactorEnabledToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã bật xác thực 2 lớp'**
  String get twoFactorEnabledToast;

  /// No description provided for @twoFactorDisabledToast.
  ///
  /// In vi, this message translates to:
  /// **'Đã tắt xác thực 2 lớp'**
  String get twoFactorDisabledToast;

  /// No description provided for @adminResetTwoFactor.
  ///
  /// In vi, this message translates to:
  /// **'Gỡ xác thực 2 lớp'**
  String get adminResetTwoFactor;

  /// No description provided for @adminResetTwoFactorConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Gỡ xác thực 2 lớp của {name}? Lần đăng nhập tới người này chỉ cần mật khẩu.'**
  String adminResetTwoFactorConfirm(String name);

  /// No description provided for @adminResetTwoFactorDone.
  ///
  /// In vi, this message translates to:
  /// **'Đã gỡ xác thực 2 lớp'**
  String get adminResetTwoFactorDone;

  /// No description provided for @errInvalidTwoFactorCode.
  ///
  /// In vi, this message translates to:
  /// **'Mã xác thực không đúng hoặc đã được dùng.'**
  String get errInvalidTwoFactorCode;

  /// No description provided for @errTwoFactorChallengeExpired.
  ///
  /// In vi, this message translates to:
  /// **'Quá thời gian nhập mã. Vui lòng đăng nhập lại.'**
  String get errTwoFactorChallengeExpired;

  /// No description provided for @errTwoFactorSetupRequired.
  ///
  /// In vi, this message translates to:
  /// **'Công ty yêu cầu bật xác thực 2 lớp trước khi tiếp tục.'**
  String get errTwoFactorSetupRequired;

  /// No description provided for @auditActionTwoFactorEnabled.
  ///
  /// In vi, this message translates to:
  /// **'Bật xác thực 2 lớp'**
  String get auditActionTwoFactorEnabled;

  /// No description provided for @auditActionTwoFactorDisabled.
  ///
  /// In vi, this message translates to:
  /// **'Tắt xác thực 2 lớp'**
  String get auditActionTwoFactorDisabled;

  /// No description provided for @auditActionTwoFactorReset.
  ///
  /// In vi, this message translates to:
  /// **'Admin gỡ xác thực 2 lớp'**
  String get auditActionTwoFactorReset;

  /// No description provided for @auditActionTwoFactorRecoveryCodeUsed.
  ///
  /// In vi, this message translates to:
  /// **'Dùng mã dự phòng'**
  String get auditActionTwoFactorRecoveryCodeUsed;

  /// No description provided for @messageRetentionNotice.
  ///
  /// In vi, this message translates to:
  /// **'Theo chính sách của công ty, tin nhắn và tệp cũ hơn {days} ngày được tự động xoá vĩnh viễn.'**
  String messageRetentionNotice(int days);

  /// No description provided for @auditActionMessagesExpired.
  ///
  /// In vi, this message translates to:
  /// **'Tự xoá tin quá hạn giữ'**
  String get auditActionMessagesExpired;

  /// No description provided for @adminExportUserData.
  ///
  /// In vi, this message translates to:
  /// **'Xuất dữ liệu'**
  String get adminExportUserData;

  /// No description provided for @adminEraseUserData.
  ///
  /// In vi, this message translates to:
  /// **'Xoá dữ liệu cá nhân'**
  String get adminEraseUserData;

  /// No description provided for @adminEraseUserDataBody.
  ///
  /// In vi, this message translates to:
  /// **'Xoá vĩnh viễn hồ sơ của {name}: tên, phòng ban, chức danh, email, ảnh đại diện, ảnh bìa và tên đăng nhập. Không hoàn tác được.'**
  String adminEraseUserDataBody(String name);

  /// No description provided for @adminEraseAlsoMessages.
  ///
  /// In vi, this message translates to:
  /// **'Xoá cả mọi tin nhắn và tệp người này đã gửi'**
  String get adminEraseAlsoMessages;

  /// No description provided for @adminEraseAlsoMessagesHint.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ chọn để giữ lại tin nhắn làm hồ sơ công việc của nhóm (hiện tên \"Người dùng đã xoá\").'**
  String get adminEraseAlsoMessagesHint;

  /// No description provided for @adminEraseConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Xoá vĩnh viễn'**
  String get adminEraseConfirm;

  /// No description provided for @adminEraseDone.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá dữ liệu cá nhân'**
  String get adminEraseDone;

  /// No description provided for @auditActionUserDataExported.
  ///
  /// In vi, this message translates to:
  /// **'Xuất dữ liệu người dùng'**
  String get auditActionUserDataExported;

  /// No description provided for @auditActionUserDataErased.
  ///
  /// In vi, this message translates to:
  /// **'Xoá dữ liệu cá nhân'**
  String get auditActionUserDataErased;

  /// No description provided for @draftImageCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} ảnh'**
  String draftImageCount(int count);

  /// No description provided for @draftFileCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} tệp'**
  String draftFileCount(int count);

  /// No description provided for @draftRemoveAll.
  ///
  /// In vi, this message translates to:
  /// **'Xoá tất cả'**
  String get draftRemoveAll;

  /// No description provided for @draftAddImages.
  ///
  /// In vi, this message translates to:
  /// **'Thêm ảnh'**
  String get draftAddImages;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'vi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
