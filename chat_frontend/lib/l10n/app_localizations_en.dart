// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'ViVi Chat';

  @override
  String get settings => 'Settings';

  @override
  String get settingsGeneral => 'General Settings';

  @override
  String get settingsNotifications => 'Notifications';

  @override
  String get settingsShortcuts => 'Shortcuts';

  @override
  String get settingsAbout => 'About';

  @override
  String get languageDisplay => 'Display Language';

  @override
  String get close => 'Close';

  @override
  String get startWithSystem => 'Start with system';

  @override
  String get startWithSystemDesc =>
      'Automatically open application when computer turns on.';

  @override
  String get languageVi => 'Tiếng Việt';

  @override
  String get languageEn => 'English';

  @override
  String get settingsMessages => 'Messages';

  @override
  String get autoMentionOnReply => 'Auto-mention when replying in groups';

  @override
  String get autoMentionOnReplyDesc =>
      'Automatically insert the @name of the person you reply to into the composer in group chats.';

  @override
  String get notificationConfig => 'Notification Configuration';

  @override
  String get playNotificationSound => 'Play sound when there is a new message';

  @override
  String get playNotificationSoundDesc =>
      'Application will play a notification sound.';

  @override
  String get desktopNotifications => 'Desktop Notifications';

  @override
  String get showDesktopNotifications =>
      'Show notifications when there is a message';

  @override
  String get showDesktopNotificationsDesc =>
      'Notification popup will appear on the corner of the screen.';

  @override
  String get previewMessage => 'Preview message content';

  @override
  String get previewMessageDesc =>
      'Show message content in notifications. When off, notifications only say \"New message\".';

  @override
  String get shortcutList => 'Shortcut List';

  @override
  String get shortcutDesc => 'Using shortcuts helps you message faster.';

  @override
  String get shortcutSendMessage => 'Send message';

  @override
  String get shortcutNewLine => 'New line';

  @override
  String get shortcutSearch => 'Search messages in the open conversation';

  @override
  String get shortcutClose => 'Close current window';

  @override
  String get aboutAppTitle => 'ViVi Chat - Internal Comm';

  @override
  String aboutVersion(String version, String build) {
    return 'Version $version (build $build)';
  }

  @override
  String get aboutDesc =>
      'Business internal communication and collaboration application. All of your data is absolutely secure.';

  @override
  String get aboutCopyright => '© 2026 Company Internal. All rights reserved.';

  @override
  String get messages => 'Messages';

  @override
  String get contacts => 'Contacts';

  @override
  String get contactsComingSoon => 'Contacts — feature coming soon';

  @override
  String get importantMessages => 'Starred Messages';

  @override
  String get fileCabinet => 'Document Cabinet';

  @override
  String get fileCabinetComingSoon => 'Document Cabinet — feature coming soon';

  @override
  String get work => 'Tasks';

  @override
  String get workComingSoon => 'Tasks — feature coming soon';

  @override
  String get accountInfo => 'Account Info';

  @override
  String get myProfile => 'My Profile';

  @override
  String get logout => 'Log out';

  @override
  String get unpin => 'Unpin';

  @override
  String get pin => 'Pin conversation';

  @override
  String get moveToPriority => 'Move to Priority';

  @override
  String get moveToOther => 'Move to Other';

  @override
  String get assignedTagRemoved => 'Removed conversation classification';

  @override
  String assignedTagAdded(String tag) {
    return 'Classified conversation into group: $tag';
  }

  @override
  String get manageTags => 'Manage classification tags';

  @override
  String get classify => 'Classify';

  @override
  String get markAsRead => 'Mark as read';

  @override
  String get markAsUnread => 'Mark as unread';

  @override
  String get conversationOptions => 'Options';

  @override
  String get swipeActionMore => 'More';

  @override
  String get swipeActionDelete => 'Delete';

  @override
  String get swipeActionRead => 'Read';

  @override
  String get swipeActionUnread => 'Unread';

  @override
  String get inviteToGroup => 'Add to group';

  @override
  String get muteConversation => 'Mute notifications';

  @override
  String get unmuteConversation => 'Unmute notifications';

  @override
  String get deleteHistory => 'Delete chat history';

  @override
  String get deleteHistoryConfirm => 'Delete chat history?';

  @override
  String get cannotUndo => 'This action cannot be undone.';

  @override
  String get delete => 'Delete';

  @override
  String get cancel => 'Cancel';

  @override
  String get toastMuteEnabled => 'Conversation muted';

  @override
  String get toastMuteDisabled => 'Conversation unmuted';

  @override
  String get loginSubTitle =>
      'Log in to your ViVi Chat Account\nto connect and collaborate with colleagues';

  @override
  String get loginWithPassword => 'Log in with password';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get noAccountRegisterNow => 'Don\'t have an account? Register now';

  @override
  String get registerSubTitle =>
      'Register a ViVi Chat Account\nto connect and collaborate with colleagues';

  @override
  String get register => 'Register';

  @override
  String get usernameRegisterHint => 'Username (3-32, letters/numbers/_)';

  @override
  String get passwordRegisterHint => 'Password (min 8 characters)';

  @override
  String get displayNameHint => 'Display Name';

  @override
  String get createAccount => 'Create Account';

  @override
  String get alreadyHaveAccount => 'Already have an account? Log in now';

  @override
  String get errInvalidCredentials => 'Invalid username or password';

  @override
  String get errUsernameLength => 'Username must be 3-32 characters long';

  @override
  String get errUsernameFormat =>
      'Username can only contain letters, numbers, underscores';

  @override
  String get errPasswordLength => 'Password must be at least 8 characters long';

  @override
  String get emptyOtherConversations => 'No conversations in Other tab';

  @override
  String get emptyConversations => 'No conversations yet';

  @override
  String get addConversation => 'Add Conversation';

  @override
  String errLoadConversations(Object error) {
    return 'Failed to load list: $error';
  }

  @override
  String get retry => 'Retry';

  @override
  String get search => 'Search';

  @override
  String get createGroup => 'Create Group';

  @override
  String get tabPriority => 'Priority';

  @override
  String get tabOther => 'Other';

  @override
  String get unread => 'Unread';

  @override
  String get filtering => 'Filtering';

  @override
  String get byStatus => 'By Status';

  @override
  String get all => 'All';

  @override
  String get byTags => 'By Tags';

  @override
  String get options => 'Options';

  @override
  String get confirm => 'Confirm';

  @override
  String get confirmMarkAllAsRead =>
      'Are you sure you want to mark all conversations as read?';

  @override
  String get cancelCaps => 'CANCEL';

  @override
  String get markAllAsReadCaps => 'MARK ALL AS READ';

  @override
  String featureComingSoon(String label) {
    return '$label — feature under development';
  }

  @override
  String get hideConversation => 'Hide conversation';

  @override
  String get hideConversationDesc =>
      'Enter 4-digit PIN to hide this conversation:';

  @override
  String get setupPinTitle => 'Set 4-digit PIN';

  @override
  String get setupPinDesc =>
      'Create a 4-digit PIN to protect hidden conversations:';

  @override
  String get confirmPinTitle => 'Confirm PIN';

  @override
  String get confirmPinDesc => 'Re-enter 4-digit PIN to confirm:';

  @override
  String get enterPinToUnlock => 'Enter PIN to open hidden conversation:';

  @override
  String get pinMismatchError => 'PINs do not match. Please try again!';

  @override
  String get incorrectPinError => 'Incorrect PIN. Please try again!';

  @override
  String get unhideConversation => 'Unhide conversation';

  @override
  String get unhideConversationDesc =>
      'Are you sure you want to restore this conversation to the chat list?';

  @override
  String get toastUnhideSuccess => 'Conversation unhidden';

  @override
  String get hiddenConversationsSection => 'Hidden Conversations';

  @override
  String get enterPin => 'Enter PIN';

  @override
  String get hide => 'HIDE';

  @override
  String get deleteConversation => 'Delete conversation';

  @override
  String get deleteConversationDesc =>
      'Are you sure you want to delete this conversation? All message history will be deleted and cannot be recovered.';

  @override
  String get reportViolation => 'Report violation';

  @override
  String get reportViolationDesc =>
      'Are you sure you want to report this account/group for violating the system\'s terms of service?';

  @override
  String get report => 'REPORT';

  @override
  String get reportViolationSuccess =>
      'Thank you for your report. We will review it as soon as possible.';

  @override
  String get toastMute1h => 'Notifications muted for 1 hour';

  @override
  String get toastMute4h => 'Notifications muted for 4 hours';

  @override
  String get toastMute8h => 'Notifications muted for 8 hours';

  @override
  String get toastMuteForever => 'Notifications muted indefinitely';

  @override
  String get mute1h => 'For 1 hour';

  @override
  String get mute4h => 'For 4 hours';

  @override
  String get mute8h => 'For 8 hours';

  @override
  String get muteForever => 'Until unmuted';

  @override
  String get toastMuteOff => 'Notifications unmuted';

  @override
  String get toastMuteOn => 'Notifications muted';

  @override
  String get toastHideSuccess => 'Conversation hidden';

  @override
  String get toastDeleteSuccess => 'Conversation deleted';

  @override
  String get toastAutoDeleteOff => 'Auto-delete messages turned off';

  @override
  String get toastAutoDelete1d => 'Messages set to auto-delete after 1 day';

  @override
  String get toastAutoDelete7d => 'Messages set to auto-delete after 7 days';

  @override
  String get toastAutoDelete30d => 'Messages set to auto-delete after 30 days';

  @override
  String get noAutoDelete => 'Do not delete';

  @override
  String get autoDelete1d => 'Auto-delete after 1 day';

  @override
  String get autoDelete7d => 'Auto-delete after 7 days';

  @override
  String get autoDelete30d => 'Auto-delete after 30 days';

  @override
  String get autoDeleteMessages => 'Auto-delete messages';

  @override
  String get deleteConversationMenu => 'Delete conversation';

  @override
  String get clearChatHistoryMenu => 'Clear chat history';

  @override
  String get clearChatHistoryTitle => 'Clear chat history';

  @override
  String get clearChatHistoryDesc =>
      'All messages in this conversation will be removed on your side only. The other person keeps their messages. Are you sure?';

  @override
  String get clearChatHistoryConfirm => 'CLEAR HISTORY';

  @override
  String get toastClearHistorySuccess => 'Chat history cleared';

  @override
  String get clearChatHistoryFailed => 'Couldn\'t clear chat history';

  @override
  String get reportViolationMenu => 'Report';

  @override
  String get groupChat => 'Group chat';

  @override
  String youWithColon(String text) {
    return 'You: $text';
  }

  @override
  String get you => 'You';

  @override
  String get muteNotification => 'Mute notifications';

  @override
  String get unmuteNotification => 'Unmute notifications';

  @override
  String get strangerLabel => 'user';

  @override
  String get importantMessagesTitle => 'Important messages';

  @override
  String toastLoadBookmarksError(Object error) {
    return 'Error loading bookmarks: $error';
  }

  @override
  String get messageRecalled => 'Message recalled';

  @override
  String get emptyLabel => '(empty)';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get noImportantMessages =>
      'No important messages yet.\nHold a message and select \"Mark Message\" to save.';

  @override
  String get bookmarksSidebarTitle => 'Marked messages';

  @override
  String get removeBookmark => 'Remove bookmark';

  @override
  String toastRemoveBookmarkError(Object error) {
    return 'Could not remove bookmark: $error';
  }

  @override
  String get addConversationTooltip => 'Add conversation';

  @override
  String get exitSelectionMode => 'Exit selection mode';

  @override
  String selectedMessagesCount(int count) {
    return 'Selected $count messages';
  }

  @override
  String get copySelected => 'Copy selected messages';

  @override
  String copiedMessagesCount(int count) {
    return 'Copied $count messages';
  }

  @override
  String get shareSelected => 'Share selected messages';

  @override
  String get recallSelected => 'Recall selected messages';

  @override
  String recalledMessagesCount(int count) {
    return 'Recalled $count messages';
  }

  @override
  String get recallSelectedConfirmAction => 'Recall';

  @override
  String get recallSelectedConfirmTitle => 'Recall messages?';

  @override
  String recallSelectedConfirmBody(int count) {
    return '$count messages will be recalled for everyone in the conversation. This cannot be undone.';
  }

  @override
  String get deleteForYou => 'Delete for you';

  @override
  String get inviteToGroupTitle => 'Invite to group';

  @override
  String get searchGroupHint => 'Search group by name';

  @override
  String get noMatchingGroup => 'No matching group found';

  @override
  String inviteSentTo(String name) {
    return 'Sent invite to join group to $name';
  }

  @override
  String get adminPermissionRequired =>
      'Only administrators have permission to add members';

  @override
  String inviteToGroupError(String error) {
    return 'Cannot invite to group: $error';
  }

  @override
  String addedToGroupSuccess(int successCount, int failCount) {
    return 'Added to $successCount groups, failed for $failCount groups (Admin permission required)';
  }

  @override
  String get invite => 'Invite';

  @override
  String get chatsTab => 'Chats';

  @override
  String get groupsTab => 'Groups';

  @override
  String errLoadMoreHistory(Object error) {
    return 'Failed to load more history: $error';
  }

  @override
  String get errMessageNotFound => 'Message not found or too old';

  @override
  String get errMessageDeleted => 'Message does not exist or has been deleted';

  @override
  String get jumpingToMessage => 'Opening message…';

  @override
  String get errJumpToMessage =>
      'Could not scroll to the message — please try again';

  @override
  String errRealtimeConnect(Object error) {
    return 'Failed to connect to realtime: $error';
  }

  @override
  String errLoadHistory(Object error) {
    return 'Failed to load history: $error';
  }

  @override
  String errRealtimeError(Object error) {
    return 'Realtime error: $error';
  }

  @override
  String errUnpinFailed(Object error) {
    return 'Failed to unpin: $error';
  }

  @override
  String errReactionFailed(Object error) {
    return 'Failed to save reaction: $error';
  }

  @override
  String errImageSelectFailed(Object error) {
    return 'Failed to open image picker: $error';
  }

  @override
  String errImageSendFailed(String name, Object error) {
    return 'Failed to send image \"$name\": $error';
  }

  @override
  String errFileSelectFailed(Object error) {
    return 'Failed to open file picker: $error';
  }

  @override
  String errFileReadFailed(String name) {
    return 'Failed to read file \"$name\"';
  }

  @override
  String get filePickerStillBusy =>
      'Still preparing the selected file, please wait';

  @override
  String get filePickerPreparing => 'Loading the selected file…';

  @override
  String errFileTooLarge(String name, int maxMb) {
    return 'File \"$name\" exceeds ${maxMb}MB and cannot be sent';
  }

  @override
  String errFileSendFailed(String name, Object error) {
    return 'Failed to send file \"$name\": $error';
  }

  @override
  String errCardSendFailed(Object error) {
    return 'Failed to send name card: $error';
  }

  @override
  String errStickerSendFailed(Object error) {
    return 'Failed to send sticker: $error';
  }

  @override
  String errSendFailed(Object error) {
    return 'Failed to send: $error';
  }

  @override
  String membersCount(int count) {
    return '$count members';
  }

  @override
  String get connectingWithDots => 'Connecting…';

  @override
  String get disconnected => 'Disconnected';

  @override
  String get inactive => 'Inactive';

  @override
  String get active => 'Active';

  @override
  String lastSeenMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Active $count minutes ago',
      one: 'Active 1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String lastSeenHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Active $count hours ago',
      one: 'Active 1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String lastSeenDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Active $count days ago',
      one: 'Active 1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get repliedToYou => 'yourself';

  @override
  String get noMessagesGetStarted =>
      'No messages yet — send a greeting to start';

  @override
  String toastDeleteMessagesSuccess(int count) {
    return 'Deleted $count messages on your side';
  }

  @override
  String toastDeleteMessagesError(Object error) {
    return 'Failed to delete: $error';
  }

  @override
  String get shareComingSoon => 'Sharing — feature under development';

  @override
  String get repliedOriginalMessageRecalled =>
      'Original message recalled — quote cancelled';

  @override
  String get quickLikeTooltip => 'Quick 👍 reaction';

  @override
  String get isTyping => 'typing...';

  @override
  String get justNow => 'just now';

  @override
  String minutesAgo(int count) {
    return '${count}m';
  }

  @override
  String hoursAgo(int count) {
    return '${count}h';
  }

  @override
  String daysAgo(int count) {
    return '${count}d';
  }

  @override
  String get send => 'Send';

  @override
  String get sticker => 'Sticker';

  @override
  String get stickerComingSoon => 'Sticker (coming soon)';

  @override
  String get images => 'Send images';

  @override
  String get imagesComingSoon => 'Send images (coming soon)';

  @override
  String get photosAndVideos => 'Photos/Videos';

  @override
  String get composerFileAction => 'File';

  @override
  String get attachFile => 'Attach file';

  @override
  String get attachFileComingSoon => 'Attach (coming soon)';

  @override
  String get formatText => 'Text formatting';

  @override
  String get shareContact => 'Share contact card';

  @override
  String get voiceMessage => 'Voice message';

  @override
  String get moreOptions => 'More options';

  @override
  String get moreOptionsComingSoon => 'More options (coming soon)';

  @override
  String get inputMessageHint => 'Enter message...';

  @override
  String get group => 'Group';

  @override
  String chatWith(String name) {
    return 'Chat with $name';
  }

  @override
  String get messageDetails => 'Message Details';

  @override
  String get sender => 'Sender';

  @override
  String get time => 'Time';

  @override
  String get length => 'Length';

  @override
  String charactersCount(int count) {
    return '$count characters';
  }

  @override
  String get back => 'Back';

  @override
  String get members => 'Members';

  @override
  String get addMember => 'Add member';

  @override
  String membersListWithCount(int count) {
    return 'Member list ($count)';
  }

  @override
  String get groupOwner => 'Group Owner';

  @override
  String get memberDeactivated => 'Deactivated';

  @override
  String get groupAdmin => 'Group Admin';

  @override
  String get transferOwnershipAndLeave => 'Transfer ownership and leave';

  @override
  String get transferOwnershipAndLeaveConfirm =>
      'Group owner permission will be transferred to the selected member, then you will leave the group. Continue?';

  @override
  String get leaveRoom => 'Leave group';

  @override
  String get leaveRoomConfirm =>
      'Are you sure you want to leave this group? You will not receive new messages from this group after leaving.';

  @override
  String transferOwnershipFailed(Object error) {
    return 'Failed to transfer ownership: $error';
  }

  @override
  String get leftRoomToast => 'Left the group';

  @override
  String leaveRoomFailed(Object error) {
    return 'Failed to leave group: $error';
  }

  @override
  String promotedToAdminToast(String name) {
    return 'Promoted $name to group admin';
  }

  @override
  String demotedToMemberToast(String name) {
    return 'Demoted $name to member';
  }

  @override
  String changeRoleFailed(Object error) {
    return 'Failed to change role: $error';
  }

  @override
  String get removeFromGroup => 'Remove from group';

  @override
  String removeFromGroupConfirm(String name) {
    return 'Are you sure you want to remove $name from the group?';
  }

  @override
  String get remove => 'Remove';

  @override
  String removedFromGroupToast(String name) {
    return 'Removed $name from the group';
  }

  @override
  String removeFailed(Object error) {
    return 'Failed to remove: $error';
  }

  @override
  String get demoteAdmin => 'Demote group admin';

  @override
  String get promoteToAdmin => 'Promote to group admin';

  @override
  String get copyGroup => 'Copy group';

  @override
  String noSearchResults(String query) {
    return 'No results found for \"$query\"';
  }

  @override
  String get filterBy => 'Filter by:';

  @override
  String get messagesTab => 'Messages';

  @override
  String get filesTab => 'Files';

  @override
  String searchError(Object error) {
    return 'Search error: $error';
  }

  @override
  String get dateSent => 'Date sent';

  @override
  String fromWithDate(String date) {
    return 'From $date';
  }

  @override
  String toWithDate(String date) {
    return 'To $date';
  }

  @override
  String get last7Days => 'Last 7 days';

  @override
  String get last30Days => 'Last 30 days';

  @override
  String get last90Days => 'Last 90 days';

  @override
  String get selectTimeRange => 'Select date range';

  @override
  String get fromDate => 'From date';

  @override
  String get toDate => 'To date';

  @override
  String get suggestedTime => 'Suggested range';

  @override
  String get weekdayCn => 'Su';

  @override
  String get weekdayT2 => 'Mo';

  @override
  String get weekdayT3 => 'Tu';

  @override
  String get weekdayT4 => 'We';

  @override
  String get weekdayT5 => 'Th';

  @override
  String get weekdayT6 => 'Fr';

  @override
  String get weekdayT7 => 'Sa';

  @override
  String get searchEmptyHint =>
      'Enter keywords to start searching for\nmessages and files in the conversation';

  @override
  String get searchInConversation => 'Search in conversation';

  @override
  String get enterKeywordsToSearch => 'Enter keywords to search';

  @override
  String get clearTooltip => 'Clear';

  @override
  String get unnamedFile => '(unnamed file)';

  @override
  String get clearFilter => 'Clear filter';

  @override
  String failedToLoad(Object error) {
    return 'Failed to load: $error';
  }

  @override
  String get globalSearchTabContacts => 'Contacts';

  @override
  String get globalSearchError => 'An error occurred';

  @override
  String get globalSearchSeeAllMessages => 'See all messages';

  @override
  String get globalSearchGroupNotSupported =>
      'Group feature is not supported yet';

  @override
  String get globalSearchFileSearchComingSoon =>
      'File search feature is under development';

  @override
  String get globalSearchEmptyResult => 'No results found';

  @override
  String get globalSearchEmptyHint => 'Please try another keyword';

  @override
  String get globalSearchInitialHint =>
      'Enter keywords to search contacts, messages';

  @override
  String get globalSearchRecentTitle => 'Recent searches';

  @override
  String get globalSearchRecentRemove => 'Remove from recent searches';

  @override
  String get globalSearchFilterFileType => 'Type';

  @override
  String get globalSearchFilterFileTypeFilterLabel => 'Filter by file type';

  @override
  String get globalSearchFilterDateFilterLabel => 'Filter by date sent';

  @override
  String get senderFilterTitle => 'Select sender';

  @override
  String get senderFilterMe => 'Me';

  @override
  String senderFilterMeWithDisplay(String displayName) {
    return 'Me ($displayName)';
  }

  @override
  String get dateFilterClear => 'Clear filter';

  @override
  String get dateFilterApply => 'Apply';

  @override
  String get last365Days => 'Last 365 days';

  @override
  String get personal => 'Personal';

  @override
  String get tagCustomer => 'Customers';

  @override
  String get tagFamily => 'Family';

  @override
  String get tagWork => 'Work';

  @override
  String get tagFriends => 'Friends';

  @override
  String get tagReplyLater => 'Reply later';

  @override
  String get tagColleagues => 'Colleagues';

  @override
  String get searchFieldPlaceholder => 'Phone number / Username';

  @override
  String get searchInitialPrompt =>
      'Enter phone number or Username to search for colleagues.';

  @override
  String get searchResultsTitle => 'Search results';

  @override
  String get sendMessageButton => 'Message';

  @override
  String get profileCallButton => 'Call';

  @override
  String get profilePersonalInfo => 'Personal information';

  @override
  String get profilePhotos => 'Photos';

  @override
  String get profileNoPersonalInfo => 'No information yet';

  @override
  String get coverChange => 'Change cover photo';

  @override
  String get coverRemove => 'Remove cover photo';

  @override
  String get coverUpdateTitle => 'Update cover photo';

  @override
  String get coverUpdated => 'Cover photo updated';

  @override
  String get coverRemoved => 'Cover photo removed';

  @override
  String get coverRemoveConfirmTitle => 'Remove cover photo?';

  @override
  String get coverRemoveConfirmMessage =>
      'Your profile will go back to the default background.';

  @override
  String createGroupFailed(Object error) {
    return 'Failed to create group: $error';
  }

  @override
  String get groupNameHint => 'Enter group name...';

  @override
  String get searchMemberHint => 'Search by name or @username';

  @override
  String get noRecentChatsToGroup =>
      'No recent chats — type name/@username to find friends to add to group.';

  @override
  String get recentChats => 'Recent chats';

  @override
  String noMembersFound(String query) {
    return 'No one matches \"$query\"';
  }

  @override
  String get deselectTooltip => 'Deselect';

  @override
  String get creating => 'Creating...';

  @override
  String get selected => 'Selected';

  @override
  String get statusMuted => 'Muted';

  @override
  String get statusPinned => 'Pinned';

  @override
  String get toastPinEnabled => 'Conversation pinned';

  @override
  String get toastPinDisabled => 'Conversation unpinned';

  @override
  String cannotUpdate(Object error) {
    return 'Cannot update: $error';
  }

  @override
  String get searchNoResultsFound =>
      'No matching account found for this keyword.';

  @override
  String get copy => 'Copy';

  @override
  String pinnedListWithCount(int count) {
    return 'Pinned list ($count)';
  }

  @override
  String get collapse => 'Collapse';

  @override
  String get message => 'Message';

  @override
  String get note => 'Note';

  @override
  String get poll => 'Poll';

  @override
  String get appointment => 'Reminder';

  @override
  String morePins(int count) {
    return '+$count pinned';
  }

  @override
  String get unpinMessage => 'Unpin message';

  @override
  String get pinMessage => 'Pin message';

  @override
  String get toastPinGroupEnabled => 'Group pinned';

  @override
  String errPinFailed(Object error) {
    return 'Failed to pin message: $error';
  }

  @override
  String get verbPinned => 'pinned';

  @override
  String get verbUnpinned => 'unpinned';

  @override
  String get fallbackMessagePreview => 'the message';

  @override
  String get view => 'View';

  @override
  String get permissionPinDesc =>
      'Pin messages, notes, polls to the top of the conversation';

  @override
  String get conversationInfo => 'Conversation Info';

  @override
  String errLoadConversation(Object error) {
    return 'Failed to load conversation: $error';
  }

  @override
  String get errNoPeerData => 'Panel has no peer data.';

  @override
  String get mediaPhotosVideos => 'Photos/Videos';

  @override
  String errLoadMedia(Object error) {
    return 'Failed to load photos/videos: $error';
  }

  @override
  String get viewAll => 'View all';

  @override
  String get mediaFiles => 'Files';

  @override
  String errLoadFiles(Object error) {
    return 'Failed to load files: $error';
  }

  @override
  String get mediaLinks => 'Links';

  @override
  String errLoadLinks(Object error) {
    return 'Failed to load links: $error';
  }

  @override
  String errLoadInfo(Object error) {
    return 'Failed to load info: $error';
  }

  @override
  String get muteUntil8AM => 'Until 8:00 AM';

  @override
  String get unmuteLabel => 'Unmute notifications';

  @override
  String get muteConfirmDesc =>
      'Are you sure you want to mute notifications for this conversation:';

  @override
  String get agree => 'Agree';

  @override
  String get select => 'Select';

  @override
  String get noLinksShared => 'No links shared in this conversation yet';

  @override
  String get noFilesShared => 'No files shared in this conversation yet';

  @override
  String get noMediaShared =>
      'No photos or videos shared in this conversation yet';

  @override
  String get viewOriginalMessage => 'View original message';

  @override
  String get downloadToDevice => 'Download to device';

  @override
  String get deleteForMeOnly => 'Delete for me only';

  @override
  String get recallForEveryone => 'Recall for everyone';

  @override
  String get toastLinkCopied => 'Link copied';

  @override
  String get toastMessageHidden => 'Message hidden';

  @override
  String errHideFailed(Object error) {
    return 'Failed to hide: $error';
  }

  @override
  String get toastRecallSuccess => 'Message recalled';

  @override
  String errRecallFailed(Object error) {
    return 'Failed to recall: $error';
  }

  @override
  String featureUnderDevelopment(String feature) {
    return '$feature — feature under development';
  }

  @override
  String get filterBySender => 'Filter by sender';

  @override
  String get filterByDate => 'Filter by date';

  @override
  String errorWithMessage(String message) {
    return 'Error: $message';
  }

  @override
  String get noPhotosOrVideos => 'No photos or videos yet';

  @override
  String get noFiles => 'No files yet';

  @override
  String get noLinks => 'No links yet';

  @override
  String dateGroupHeader(int day, int month) {
    return 'Month $month Day $day';
  }

  @override
  String get storageArchive => 'Storage';

  @override
  String get editNicknameTooltip => 'Edit nickname';

  @override
  String get needFirstMessage => 'Send the first message to use this feature';

  @override
  String get toastEditNicknameComingSoon =>
      'Edit nickname — feature coming soon';

  @override
  String get share => 'Share';

  @override
  String get viewProfile => 'View\nprofile';

  @override
  String get hrInfo => 'HR Information';

  @override
  String get hrInfoDesc => 'View department, employee ID, job title';

  @override
  String get personalDrive => 'Personal Drive';

  @override
  String get personalDriveDesc => 'Store files and work documents';

  @override
  String get workCalendar => 'Work Calendar & Tasks';

  @override
  String get workCalendarDesc => 'Manage meetings and project progress';

  @override
  String get accountSecurity => 'Account Security';

  @override
  String get accountSecurityDesc => 'Set password and access devices';

  @override
  String get systemSettingsDesc => 'Language, theme, keyboard shortcuts';

  @override
  String get personalDriveComingSoon =>
      'Document storage feature is under development';

  @override
  String get workCalendarComingSoon =>
      'Work calendar feature is under development';

  @override
  String get accountSecurityComingSoon =>
      'Account security feature is under development';

  @override
  String get updateHrInfoComingSoon => 'Update HR info — coming soon';

  @override
  String get staffId => 'Employee ID';

  @override
  String get department => 'Department';

  @override
  String get jobTitle => 'Job Title';

  @override
  String get workEmail => 'Work Email';

  @override
  String get deptBoardOfDirectors => 'Board of Directors';

  @override
  String get deptSoftwareDev => 'Software Development Dept';

  @override
  String get titleCto => 'Chief Technology Officer';

  @override
  String get titleSoftwareEngineer => 'Software Engineer';

  @override
  String get update => 'Update';

  @override
  String get logoutConfirm => 'Are you sure you want to log out?';

  @override
  String get discover => 'Discover';

  @override
  String get diary => 'Diary';

  @override
  String errorLoadingProfile(String error) {
    return 'Failed to load profile: $error';
  }

  @override
  String get loadingPersonalInfo => 'Loading personal info...';

  @override
  String get mockContactsSearchHint => 'Search friends, messages...';

  @override
  String get mockContactsFriendRequests => 'Friend Requests';

  @override
  String get mockContactsDeviceContacts => 'Device Contacts';

  @override
  String get mockContactsGroups => 'Groups';

  @override
  String get mockContactsOfficialAccount => 'Official Account';

  @override
  String get mockContactsFriendList => 'Friend List';

  @override
  String mockContactsOnlineAgo(int minutes) {
    return 'Active $minutes minutes ago';
  }

  @override
  String get mockContactsActiveNow => 'Active now';

  @override
  String get mockDiscoverySearchHint => 'Discover features...';

  @override
  String get mockDiscoveryMiniApps => 'Mini Apps';

  @override
  String get mockDiscoveryMiniAppsDesc =>
      'Experience hundreds of utility services right on the application without installing anything else.';

  @override
  String get mockDiscoveryPopularServices => 'Popular Services';

  @override
  String get mockDiscoveryWallet => 'Linked Wallet';

  @override
  String get mockDiscoveryEntertainment => 'Entertainment';

  @override
  String get mockDiscoveryGifts => 'Gifts';

  @override
  String get mockDiscoveryEducation => 'Education';

  @override
  String get mockDiscoveryFlightTickets => 'Flight Tickets';

  @override
  String get mockDiscoveryShopping => 'Shopping';

  @override
  String get mockDiscoveryPublicServices => 'Public Services';

  @override
  String get mockDiscoveryHealth => 'Health';

  @override
  String get mockNewsfeedStatusHint => 'How are you today?';

  @override
  String get mockNewsfeedOneHourAgo => '1 hour ago';

  @override
  String get mockNewsfeedFiveHoursAgo => '5 hours ago';

  @override
  String get mockNewsfeedPost1 => 'Wonderful summer trip with everyone! 🌊🏖️';

  @override
  String get mockNewsfeedPost2 =>
      'Successfully finished the chat project. Thank you everyone for your support!';

  @override
  String get mockNewsfeedLike => 'Like';

  @override
  String get mockNewsfeedComment => 'Comment';

  @override
  String comingSoonFeatureTitle(String name) {
    return '\"$name\" Feature';
  }

  @override
  String get comingSoonFeatureDesc =>
      'This feature is under development and not ready to use. Please come back later!';

  @override
  String get comingSoonBackToMessages => 'Back to Messages';

  @override
  String errorPickImage(String error) {
    return 'Cannot open image picker: $error';
  }

  @override
  String get errorReadImage => 'Cannot read image';

  @override
  String get errorImageTooLarge => 'Image maximum size is 5 MB';

  @override
  String get toastAvatarUpdated => 'Profile picture updated successfully';

  @override
  String errorUploadFailed(String error) {
    return 'Upload failed: $error';
  }

  @override
  String get toastAvatarDeleted => 'Profile picture deleted successfully';

  @override
  String errorDeleteFailed(String error) {
    return 'Delete failed: $error';
  }

  @override
  String errorLoadPresetFailed(int statusCode) {
    return 'Cannot load preset image: HTTP $statusCode';
  }

  @override
  String errorLoadPresetGeneric(String error) {
    return 'Error loading preset image: $error';
  }

  @override
  String get avatarPresetLibrary => 'Preset Library';

  @override
  String get currentAvatarTitle => 'Current Profile Picture';

  @override
  String get deleteAvatarBtn => 'Delete Picture';

  @override
  String get updateAvatarTitle => 'Update Profile Picture';

  @override
  String get avatarEmptyStateText =>
      'You haven\'t uploaded any profile picture yet';

  @override
  String get deleteAvatarConfirmTitle => 'Delete profile picture?';

  @override
  String get deleteAvatarConfirmMessage =>
      'After deleting, the profile picture will revert to the initial of the name.';

  @override
  String get uploadFromComputer => 'Upload from computer';

  @override
  String get changePassword => 'Change Password';

  @override
  String get oldPassword => 'Current Password';

  @override
  String get newPassword => 'New Password';

  @override
  String get confirmNewPassword => 'Confirm New Password';

  @override
  String get changePasswordOtherDevicesNotice =>
      'Other devices you are signed in on will be signed out.';

  @override
  String get changePasswordSuccess => 'Password changed successfully!';

  @override
  String get passwordsDoNotMatch => 'Confirm password does not match';

  @override
  String get errOldPasswordIncorrect => 'Current password is incorrect';

  @override
  String get changePasswordBtn => 'Update Password';

  @override
  String get errPasswordLengthShort =>
      'New password must be at least 8 characters long';

  @override
  String get meetingsTab => 'Meetings';

  @override
  String get tasksTab => 'Tasks';

  @override
  String get noMeetings => 'No upcoming meetings';

  @override
  String get noTasks => 'No tasks to do';

  @override
  String get createMeeting => 'Create Meeting';

  @override
  String get createTask => 'Create Task';

  @override
  String get taskTitle => 'Task Title';

  @override
  String get meetingTitle => 'Meeting Title';

  @override
  String get meetingTime => 'Meeting Time';

  @override
  String get meetingLocation => 'Location / Link';

  @override
  String get assignee => 'Assignee';

  @override
  String get dueDate => 'Due Date';

  @override
  String get description => 'Description';

  @override
  String get accept => 'Accept';

  @override
  String get decline => 'Decline';

  @override
  String get statusAccepted => 'Accepted';

  @override
  String get statusDeclined => 'Declined';

  @override
  String get statusPending => 'Pending';

  @override
  String get statusTodo => 'To Do';

  @override
  String get statusInProgress => 'In Progress';

  @override
  String get statusDone => 'Done';

  @override
  String get toastCreateSuccess => 'Created successfully!';

  @override
  String get toastUpdateSuccess => 'Updated successfully!';

  @override
  String get overdue => 'Overdue';

  @override
  String get startTimeLabel => 'Start';

  @override
  String get endTimeLabel => 'End';

  @override
  String get yourTags => 'Your labels';

  @override
  String get addTag => 'Add label';

  @override
  String get addTagTitle => 'Add new label';

  @override
  String get editTagTitle => 'Edit label';

  @override
  String get tagNameLabel => 'Label name';

  @override
  String get tagNameHint => 'Input label name';

  @override
  String get tagColorLabel => 'Label color';

  @override
  String get tagConversations => 'Conversation labels';

  @override
  String get addConversationToTag => 'Add conversation';

  @override
  String get noConversationInTag => 'No conversation assigned yet';

  @override
  String get selectConversations => 'Select conversations';

  @override
  String get saveTag => 'Save label';

  @override
  String get deleteTagTitle => 'Delete this label?';

  @override
  String get tagDeleted => 'Label deleted';

  @override
  String get tagSaveFailed => 'Could not save the label, try again later';

  @override
  String get emptyTagList => 'No labels yet';

  @override
  String get doneLabel => 'Done';

  @override
  String deleteTagBody(int count) {
    return '$count conversations will lose this classification. This cannot be undone.';
  }

  @override
  String get pollEnterQuestion => 'Enter poll question';

  @override
  String get pollNeedMinOptions => 'At least 2 options required';

  @override
  String get pollCreateTitle => 'Create Poll';

  @override
  String get pollQuestionLabel => 'Poll Question';

  @override
  String get pollOptionLabel => 'Option';

  @override
  String pollOptionPlaceholder(int number) {
    return 'Option $number';
  }

  @override
  String get pollDeleteOption => 'Delete option';

  @override
  String get pollAddOption => 'Add option';

  @override
  String get pollAllowMultiple => 'Allow multiple choices';

  @override
  String get pollAllowSingle => 'Single choice only';

  @override
  String get pollDetailTitle => 'Poll Details';

  @override
  String get pollNoVotersYet => 'No votes yet';

  @override
  String pollVoterCount(int count) {
    return '$count people voted';
  }

  @override
  String pollVoterSelectionSummary(int voters, int selections) {
    return '$voters voters · $selections selections';
  }

  @override
  String get pollOptionsHeader => 'Poll Options';

  @override
  String get pollViewVotes => 'View Poll';

  @override
  String get pollViewDetails => 'View Details';

  @override
  String get pollUnpin => 'Unpin Poll';

  @override
  String get pollPin => 'Pin Poll';

  @override
  String get pollShareToGroup => 'Share to Group';

  @override
  String get pollEnd => 'End Poll';

  @override
  String get pollUserLeftGroup => 'User left the group';

  @override
  String get pollQuickLike => 'Quick 👍 reaction';

  @override
  String stickerLoadError(String error) {
    return 'Failed to load sticker pack: $error';
  }

  @override
  String get stickerStoreComingSoon => 'Sticker Store feature coming soon';

  @override
  String get stickerRecent => 'Recent Stickers';

  @override
  String get stickerMinimize => 'Minimize';

  @override
  String get stickerExpand => 'Expand';

  @override
  String get stickerSearchHint => 'Search stickers';

  @override
  String get stickerNoRecent => 'No recent stickers';

  @override
  String get stickerNoPacks => 'No sticker packs available';

  @override
  String get stickerPackEmpty => 'This pack has no stickers';

  @override
  String get stickerManage => 'Manage Stickers';

  @override
  String get stickerManageComingSoon =>
      'Sticker Management feature coming soon';

  @override
  String get stickerAdd => 'Add Sticker';

  @override
  String get viewerNoPermission =>
      'You do not have permission to view this document';

  @override
  String get viewerCannotPreview => 'Cannot preview this document';

  @override
  String get viewerEmptyFile => '(empty file)';

  @override
  String viewerCsvRowsInfo(int current, int total) {
    return 'Showing $current/$total rows — download to view full';
  }

  @override
  String get videoCannotPlay => 'Cannot play this video';

  @override
  String unreadMessagesCount(int count) {
    return '$count unread messages';
  }

  @override
  String get unreadMessagesLabel => 'Unread messages';

  @override
  String userIsTyping(String who) {
    return '$who is typing...';
  }

  @override
  String usersAreTyping(int count) {
    return '$count people are typing...';
  }

  @override
  String reactionsTitle(int count) {
    return 'Reactions ($count)';
  }

  @override
  String andMoreUsers(int count) {
    return 'and $count others';
  }

  @override
  String replyingTo(String name) {
    return 'Replying to $name';
  }

  @override
  String get cancelReply => 'Cancel reply';

  @override
  String get forwardTag => '[Forwarded]';

  @override
  String forwardSuccessCount(int count) {
    return 'Forwarded to $count conversations';
  }

  @override
  String forwardError(String error) {
    return 'Forward failed: $error';
  }

  @override
  String get forwardTitle => 'Forward Messages';

  @override
  String forwardCountTitle(int count) {
    return 'Forward $count messages';
  }

  @override
  String get addNoteHint => 'Add a note...';

  @override
  String get forwardIncludeCaption => 'Include caption';

  @override
  String forwardImagesTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Share $count photos',
      one: 'Share photo',
    );
    return '$_temp0';
  }

  @override
  String get shareSystemTitle => 'Received system share';

  @override
  String shareUploadingProgress(int current, int total) {
    return 'Uploading file $current/$total...';
  }

  @override
  String get sharePreparing => 'Preparing...';

  @override
  String get shareFailedAll => 'Failed to share with all recipients';

  @override
  String shareSuccessCount(int count) {
    return 'Shared with $count recipients';
  }

  @override
  String get shareSearchRecipient => 'Search recipient...';

  @override
  String searchNoResultsFor(String query) {
    return 'No results found matching \"$query\"';
  }

  @override
  String get searchAllFileTypes => 'All file types';

  @override
  String timeDaysAgo(int count) {
    return '$count days';
  }

  @override
  String licenseExpiredAlert(String deadline) {
    return 'System license has expired. The system will stop working in $deadline. Please contact administrator to renew.';
  }

  @override
  String licenseWillExpireAlert(String remaining) {
    return 'System license will expire in $remaining. Please contact administrator to renew.';
  }

  @override
  String get licenseSystemStopped => 'System stopped operating';

  @override
  String get hideNotification => 'Hide notification';

  @override
  String get updateProfileSuccess => 'Profile updated successfully';

  @override
  String updateProfileFailed(String error) {
    return 'Update failed: $error';
  }

  @override
  String get updateProfileTitle => 'Update Profile';

  @override
  String get displayNameRequired => 'Display Name *';

  @override
  String get displayNameEmptyError => 'Display name cannot be empty';

  @override
  String get sysNotifications => 'System Notifications';

  @override
  String get sysNotificationsDesc =>
      'Receive notifications when new messages arrive.';

  @override
  String get assigneeRequired => 'Please select an assignee';

  @override
  String get searchAssigneeHint => 'Search by name or username...';

  @override
  String selectedAssignee(String name) {
    return 'Selected: $name';
  }

  @override
  String get selectDueDate => 'Select due date...';

  @override
  String dueDateLabel(String date) {
    return 'Due: $date';
  }

  @override
  String get meetingEndTimeAfterStart => 'End time must be after start time';

  @override
  String get inviteParticipants => 'Invite participants';

  @override
  String get searchParticipantsHint => 'Search and add participants...';

  @override
  String get meetingCreator => 'Meeting Host';

  @override
  String get invalidFilePath => 'Invalid file path';

  @override
  String get downloadingFile => 'Downloading file...';

  @override
  String downloadingFileNamed(String fileName) {
    return 'Downloading $fileName';
  }

  @override
  String get downloadCancelled => 'Download cancelled';

  @override
  String downloadFileFailed(String error) {
    return 'File download failed: $error';
  }

  @override
  String get fileSavedSuccess => 'File saved successfully';

  @override
  String get selectSaveDirectory => 'Select directory to save file';

  @override
  String get saveFileDialogTitle => 'Save file to your device';

  @override
  String fileSavedTo(String fileName) {
    return 'Saved $fileName';
  }

  @override
  String fileDownloadedToDownloads(String fileName) {
    return 'Downloaded $fileName — find it in your Downloads folder';
  }

  @override
  String fileDownloadedToFilesApp(String fileName) {
    return 'Downloaded $fileName — find it in the Files app';
  }

  @override
  String get openContainingFolder => 'Open folder';

  @override
  String get openFolderFailed => 'Could not open the containing folder';

  @override
  String get openAppTitle => 'Open ViVi Chat';

  @override
  String get exit => 'Exit';

  @override
  String get recalledMessage => 'Message was recalled';

  @override
  String get groupBoard => 'Group board';

  @override
  String get conversationBoard => 'Conversation board';

  @override
  String get reminderBoard => 'Reminders';

  @override
  String get pinnedNotesPolls => 'Pinned, notes, polls';

  @override
  String get groupMembers => 'Group members';

  @override
  String get unmuteSuccess => 'Unmuted notifications';

  @override
  String get muteGroupSuccess => 'Muted group notifications';

  @override
  String get adminOnlyAddMember => 'Only admins can add members';

  @override
  String get leaveGroupConfirmTitle => 'Leave group';

  @override
  String get leaveGroupConfirmMessage =>
      'Are you sure you want to leave this group? You will no longer receive new messages.';

  @override
  String get leaveGroupSuccess => 'Left group';

  @override
  String leaveGroupFailed(String error) {
    return 'Failed to leave group: $error';
  }

  @override
  String get mutedStatus => 'Muted';

  @override
  String get muteNotifications => 'Mute notifications';

  @override
  String get addMemberButton => 'Add\nmember';

  @override
  String get manageGroupButton => 'Manage\ngroup';

  @override
  String get leaveGroupButton => 'Leave group';

  @override
  String get renameGroupSuccess => 'Group name updated';

  @override
  String renameGroupFailed(String error) {
    return 'Failed to rename group: $error';
  }

  @override
  String get changeAlias => 'Change alias';

  @override
  String createGroupWith(String name) {
    return 'Create group with $name';
  }

  @override
  String get searchMessages => 'Search\nmessages';

  @override
  String get changeBackground => 'Change\nbackground';

  @override
  String get unmute => 'Unmute';

  @override
  String get mute => 'Mute';

  @override
  String get createPollButton => 'Create poll';

  @override
  String get createNoteButton => 'Create note';

  @override
  String get boardTabAll => 'All';

  @override
  String get boardTabPinned => 'Pinned';

  @override
  String get boardTabNote => 'Notes';

  @override
  String get boardTabPoll => 'Polls';

  @override
  String get boardEmptyAll => 'No content in the board yet';

  @override
  String get boardEmptyPinned => 'No pinned messages yet';

  @override
  String get boardEmptyNote => 'No notes yet';

  @override
  String get boardEmptyPoll => 'No polls yet';

  @override
  String get boardLoadFailed => 'Failed to load board';

  @override
  String get userHasLeft => 'User has left group';

  @override
  String get pinnedMessageTag => 'Pinned message';

  @override
  String get noteTag => 'Note';

  @override
  String get viewMessage => 'View message';

  @override
  String get noteOptions => 'Note options';

  @override
  String get editLabel => 'Edit';

  @override
  String get pinNote => 'Pin note';

  @override
  String get unpinNote => 'Unpin note';

  @override
  String get deleteLabel => 'Delete';

  @override
  String get editedLabel => 'edited';

  @override
  String get timeToday => 'Today';

  @override
  String get timeAt => 'at';

  @override
  String get photoTag => '[Photo]';

  @override
  String get videoTag => '[Video]';

  @override
  String get fileTag => '[Attachment]';

  @override
  String get stickerTag => '[Sticker]';

  @override
  String get locationTag => '[Location]';

  @override
  String get messageTag => '[Message]';

  @override
  String get createNew => 'Create new';

  @override
  String get noTextsShared => 'No text messages yet';

  @override
  String get noVoicesShared => 'No voice messages yet';

  @override
  String get noRemindersShared => 'No reminders in this conversation yet';

  @override
  String noFilesCategoryMatch(String category) {
    return 'No files in category \"$category\"';
  }

  @override
  String get sessionNotSavedTitle =>
      'Could not save your sign-in on this computer';

  @override
  String get sessionNotSavedBody =>
      'You can keep working right now, but you will have to sign in again after closing the app. This is usually caused by antivirus software or a company security policy preventing the app from writing its sign-in file on this computer.';

  @override
  String sessionNotSavedErrorCode(String code) {
    return 'Error code: $code';
  }

  @override
  String get sessionNotSavedLogHint => 'Send this log file to your IT team:';

  @override
  String get sessionNotSavedCopyLog => 'Copy path';

  @override
  String get sessionNotSavedCopied => 'Log file path copied';

  @override
  String get sessionNotSavedDismiss => 'Got it';

  @override
  String get connectionBlameClient => 'Your network';

  @override
  String get connectionBlameServer => 'The server';

  @override
  String get connectionBlameUndetermined => 'Cause not determined';

  @override
  String get connectionDeviceOfflineTitle => 'This device has no network';

  @override
  String get connectionDeviceOfflineHint =>
      'Turn on Wi-Fi or mobile data, then try again.';

  @override
  String get connectionNetworkBrokenTitle =>
      'Your network cannot reach the server';

  @override
  String get connectionNetworkBrokenHint =>
      'The device is online but cannot find a route to the server. Check Wi-Fi, VPN or DNS.';

  @override
  String get connectionServerUnavailableTitle => 'The server is not responding';

  @override
  String get connectionServerUnavailableHint =>
      'Your network is fine — the server is the side that stopped serving. Please notify your system administrator.';

  @override
  String get connectionServerDegradedTitle => 'The server is having trouble';

  @override
  String get connectionServerDegradedHint =>
      'The server replies but one of its internal components is down. Please notify your system administrator.';

  @override
  String get connectionRealtimeUnavailableTitle =>
      'Realtime messaging is interrupted';

  @override
  String get connectionRealtimeUnavailableHint =>
      'The server is healthy but this device cannot open the realtime channel — usually a firewall or proxy. New messages may arrive late.';

  @override
  String get connectionSlowLinkTitle => 'Slow or unstable network';

  @override
  String get connectionSlowLinkHint =>
      'The server still answers, but the link to this device is very slow or keeps dropping. Messages may arrive late. Try another Wi-Fi network or move somewhere with better signal.';

  @override
  String get connectionBlameLikelyNetwork => 'Most likely the network link';

  @override
  String get connectionUndeterminedTitle => 'Cannot reach the server';

  @override
  String get connectionUndeterminedHint =>
      'The request got no answer, so we cannot yet tell whether the problem is on your side or the server\'s.';

  @override
  String get connectionDetailsTitle => 'Connection details';

  @override
  String get connectionCheckDevice => 'Device network';

  @override
  String get connectionCheckServer => 'Server responds';

  @override
  String get connectionCheckDatabase => 'Server database';

  @override
  String get connectionCheckRealtime => 'Realtime channel';

  @override
  String get connectionCheckOk => 'OK';

  @override
  String get connectionCheckFailed => 'Failed';

  @override
  String get connectionCheckUnknown => 'Unknown';

  @override
  String get connectionRecheck => 'Check again';

  @override
  String get connectionChecking => 'Checking…';

  @override
  String get connectionTechnicalDetail => 'Technical detail';

  @override
  String connectionLastChecked(String time) {
    return 'Checked at $time';
  }

  @override
  String connectionHttpStatus(int status) {
    return 'Server returned HTTP $status';
  }

  @override
  String connectionLatency(int ms) {
    return 'Server answered in $ms ms';
  }

  @override
  String get deviceFilePickerTitle => 'Recents';

  @override
  String get deviceFilePickerSearchHint => 'Search';

  @override
  String deviceFilePickerSend(int count) {
    return 'Send ($count)';
  }

  @override
  String get deviceFilePickerSelectAll => 'Select all';

  @override
  String get deviceFilePickerDeselectAll => 'Deselect all';

  @override
  String get deviceFilePickerBrowseMore => 'Browse more…';

  @override
  String get deviceFilePickerEmpty => 'No files yet';

  @override
  String get deviceFilePickerNoResults => 'No files found';

  @override
  String get deviceFilePickerLoadFailed => 'Couldn\'t load files';

  @override
  String deviceFilePickerLimitReached(int max) {
    return 'You can send up to $max files at a time';
  }

  @override
  String get deviceFilePickerGridView => 'Grid view';

  @override
  String get deviceFilePickerListView => 'List view';

  @override
  String get fileAccessExplainerTitle => 'Allow file access';

  @override
  String get fileAccessExplainerBody =>
      'To show recent files on this device for quick sending, the app needs \"All files access\". It only reads the files you choose to send.';

  @override
  String get fileAccessExplainerAllow => 'Allow';

  @override
  String get fileAccessExplainerUseSystemPicker => 'Use the device picker';

  @override
  String get fileAccessExplainerDontAskAgain => 'Don\'t ask again';

  @override
  String get errGeneric => 'Something went wrong, please try again';

  @override
  String get errNetwork =>
      'Can\'t reach the server. Check your connection and try again';

  @override
  String get errTimeout =>
      'The server took too long to respond, please try again';

  @override
  String get errServer =>
      'The server is busy or having problems, please try again later';

  @override
  String get errSessionExpired =>
      'Your session has expired, please sign in again';

  @override
  String get errForbidden => 'You don\'t have permission to do this';

  @override
  String get errNotFound => 'This content no longer exists';

  @override
  String get errPayloadTooLarge => 'The file exceeds the allowed size';

  @override
  String get errTooManyRequests =>
      'You\'re doing that too fast, please try again in a few minutes';

  @override
  String get errWidgetFailed =>
      'This section couldn\'t be displayed.\nTry reopening it or restarting the app.';

  @override
  String get previewFile => '[File]';

  @override
  String get previewAudio => '[Voice message]';

  @override
  String get previewSticker => '[Sticker]';

  @override
  String get previewContact => '[Contact card]';

  @override
  String get previewPoll => '[Poll]';

  @override
  String get previewAppointment => '[Appointment]';

  @override
  String get previewCall => '[Call]';

  @override
  String get previewMedia => '[Media]';

  @override
  String get storageKindImage => 'Photos';

  @override
  String get storageKindVideo => 'Videos';

  @override
  String get storageKindFile => 'Files';

  @override
  String get adminFilterLocked => 'Locked';

  @override
  String get callOngoingTitle => 'In a call';

  @override
  String get callOngoingVideo => 'Video call in progress';

  @override
  String get callOngoingVoice => 'Voice call in progress';

  @override
  String get callOngoingChannelName => 'Ongoing calls';

  @override
  String get callOngoingChannelDesc =>
      'Keeps calls running while the screen is off';

  @override
  String get callKindVideo => 'Video call';

  @override
  String get callKindVoice => 'Voice call';

  @override
  String get incomingCall => 'Incoming call';

  @override
  String get missedCall => 'Missed call';

  @override
  String get answer => 'Answer';

  @override
  String get notifChannelMessagesSilent => 'Messages (silent)';

  @override
  String get notifChannelMessagesDesc => 'Notifications for new chat messages';

  @override
  String get notifChannelMessagesSilentDesc =>
      'Message notifications when sound is turned off in Settings';

  @override
  String get notifSenderAvatarAlt => 'Sender\'s avatar';

  @override
  String get newMessage => 'New message';

  @override
  String get unnamedSource => 'Untitled';

  @override
  String downloadFailed(String error) {
    return 'Download failed: $error';
  }

  @override
  String savedFileName(String name) {
    return 'Saved $name';
  }

  @override
  String get cannotDownloadFile => 'Couldn\'t download the file';

  @override
  String get cannotLoadTextFile => 'Couldn\'t load the text file';

  @override
  String get appointmentNotificationTitle => '⏰ Reminder';

  @override
  String get unknownMember => 'Member';

  @override
  String get mentionedPrefix => '[@Mentioned] ';

  @override
  String get newGroup => 'New group';

  @override
  String get youWereAddedToGroup => 'You were added to the group';

  @override
  String get callEnded => 'Call ended';

  @override
  String get callNoAnswer => 'No answer';

  @override
  String get groupCreated => 'Group created';

  @override
  String get outboxLegacyFailure => 'Message not sent';

  @override
  String get outboxExpired => 'Couldn\'t be sent within 24 hours';

  @override
  String get sendFailedGeneric => 'Couldn\'t send the message';

  @override
  String get sendFailedLocalFileMissing =>
      'The file is no longer on this device — please choose it again';

  @override
  String get roomSettingsSaveFailed =>
      'Couldn\'t save group settings, please try again';

  @override
  String searchFailed(String error) {
    return 'Search failed: $error';
  }

  @override
  String get adminScreenTitle => 'Employee management';

  @override
  String get adminGrantAdmin => 'Grant admin rights';

  @override
  String get adminUnlockAccount => 'Unlock account';

  @override
  String get adminRevokeAdminTitle => 'Revoke admin rights?';

  @override
  String get adminRevoke => 'Revoke';

  @override
  String adminAccountCount(int count) {
    return '$count accounts';
  }

  @override
  String get adminSearchShortHint => 'Search employees...';

  @override
  String get adminPaneDescription =>
      'View the list, edit details, assign roles or lock staff accounts in the chat system.';

  @override
  String get adminSearchHint =>
      'Search employees by name, username, department...';

  @override
  String adminLoadListFailed(String error) {
    return 'Couldn\'t load the list: $error';
  }

  @override
  String get adminNoMatchingEmployees => 'No matching employees found';

  @override
  String get adminNoLockedAccounts => 'No locked accounts yet';

  @override
  String get adminNoEmployees => 'No employees yet';

  @override
  String get adminColAccount => 'ACCOUNT / EMPLOYEE';

  @override
  String get adminColDepartment => 'DEPARTMENT';

  @override
  String get adminColJobTitle => 'JOB TITLE / POSITION';

  @override
  String get adminColWorkEmail => 'WORK EMAIL';

  @override
  String get adminColStatus => 'STATUS';

  @override
  String get adminColActions => 'ACTIONS';

  @override
  String get adminEditInfo => 'Edit details';

  @override
  String get adminMoreActions => 'More actions';

  @override
  String get adminResetPassword => 'Reset password';

  @override
  String get adminRevokeAdmin => 'Revoke admin rights';

  @override
  String get adminLockAccount => 'Lock account';

  @override
  String get adminResetPasswordTitle => 'Reset password?';

  @override
  String adminResetPasswordBody(String name, String username) {
    return 'The system will generate a temporary password for \"$name\" (@$username) and show it so you can pass it on.\n\nTheir current password stops working immediately, all their devices are signed out, and they must change the password at their next sign-in.';
  }

  @override
  String get adminResetPasswordFailed => 'Couldn\'t reset the password';

  @override
  String get adminGrantAdminTitle => 'Grant admin rights?';

  @override
  String adminGrantAdminBody(String name, String username) {
    return '\"$name\" (@$username) will be able to manage all staff accounts, including granting rights to others.';
  }

  @override
  String adminRevokeAdminBody(String name, String username) {
    return '\"$name\" (@$username) will lose access to employee management immediately.';
  }

  @override
  String get adminGrant => 'Grant';

  @override
  String adminGrantedToast(String name) {
    return 'Granted admin rights to \"$name\"';
  }

  @override
  String adminRevokedToast(String name) {
    return 'Revoked admin rights from \"$name\"';
  }

  @override
  String get adminChangeRoleFailed => 'Couldn\'t change the role';

  @override
  String adminLockedToast(String name) {
    return 'Locked the account \"$name\"';
  }

  @override
  String get adminLockFailed => 'Couldn\'t lock the account';

  @override
  String get adminLockAccountTitle => 'Lock account?';

  @override
  String adminLockAccountBody(String name, String username) {
    return 'The account \"$name\" (@$username) will be signed out on all devices and can no longer sign in. Message history is kept, and you can unlock it at any time.';
  }

  @override
  String get adminCheckingOwnedGroups => 'Checking which groups they lead…';

  @override
  String get adminCheckOwnedGroupsFailed =>
      'Couldn\'t check which groups they lead. You can still lock the account, but the system will pick new group owners for you.';

  @override
  String adminTransferOwnershipCount(int count) {
    return 'Transfer group ownership ($count groups)';
  }

  @override
  String get adminTransferOwnershipHint =>
      'Unlocking will NOT restore this role. Tap a group to change the person.';

  @override
  String adminStrandedRooms(int count, String names) {
    return '$count groups have only them as a member, so they stay the owner: $names.';
  }

  @override
  String adminRoomSubtitle(int count, String names) {
    return '$count members · $names';
  }

  @override
  String get adminNotChosen => 'Not chosen';

  @override
  String adminSuccessorLocked(String name) {
    return '$name · locked';
  }

  @override
  String get adminChange => 'Change';

  @override
  String adminNewOwnerFor(String room) {
    return 'New owner for \"$room\"';
  }

  @override
  String get adminSearchMember => 'Search members';

  @override
  String get adminNoMatch => 'No matches';

  @override
  String get adminCandidateLocked => 'Locked — can\'t be group owner';

  @override
  String get adminCreateUserSuccess => 'Employee account created';

  @override
  String get adminCreateUser => 'Add new employee';

  @override
  String get adminUsernameLabel => 'Username';

  @override
  String get adminUsernameHelper =>
      'Lowercase letters without accents, digits, underscores';

  @override
  String get adminUsernameRequired => 'Please enter a username';

  @override
  String get adminMin3Chars => 'At least 3 characters';

  @override
  String get adminPasswordHint => 'Enter at least 8 characters';

  @override
  String get adminPasswordRequired => 'Please enter a password';

  @override
  String get adminMin8Chars => 'At least 8 characters';

  @override
  String get adminDisplayNameLabel => 'Display name';

  @override
  String get adminDisplayNameHint => 'e.g. John Smith';

  @override
  String get adminDisplayNameRequired => 'Please enter a display name';

  @override
  String get adminUpdateSuccess => 'Details updated';

  @override
  String adminEditUserTitle(String username) {
    return 'Edit details: @$username';
  }

  @override
  String get adminDepartmentHint => 'e.g. Accounting, HR, Software Development';

  @override
  String get adminJobTitleLabel => 'Job title / Position';

  @override
  String get adminJobTitleHint => 'e.g. Department Head, Flutter Developer';

  @override
  String get adminWorkEmailLabel => 'Work email';

  @override
  String get adminWorkEmailHint => 'e.g. employee@company.com';

  @override
  String get adminInvalidEmail => 'Invalid email format';

  @override
  String get adminResetPasswordOptional =>
      'Reset password (leave blank to keep)';

  @override
  String get adminResetPasswordMin8 =>
      'The new password must be at least 8 characters';

  @override
  String get saveChanges => 'Save changes';

  @override
  String adminUnlockedToast(String name) {
    return 'Unlocked the account \"$name\"';
  }

  @override
  String get adminUnlockTitle => 'Unlock account?';

  @override
  String adminUnlockBody(String name, String username) {
    return '\"$name\" (@$username) will be able to sign in again with their old password.';
  }

  @override
  String get adminNewPasswordOptional => 'Set a new password (optional)';

  @override
  String get adminNewPasswordMin8 =>
      'The new password must be at least 8 characters';

  @override
  String get adminUnlock => 'Unlock';

  @override
  String get adminPasswordResetDone => 'Password reset';

  @override
  String adminTempPasswordOf(String name, String username) {
    return 'Temporary password for \"$name\" (@$username):';
  }

  @override
  String get copyAction => 'Copy';

  @override
  String get adminTempPasswordCopied => 'Temporary password copied';

  @override
  String get adminTempPasswordNote =>
      'This password is shown only once — after closing this dialog you can\'t see it again and must reset it once more. The employee will have to change it right after signing in.';

  @override
  String get currentPasswordRequired => 'Please enter your current password';

  @override
  String get sessionEndedPasswordChanged => 'Your password was changed';

  @override
  String get sessionEndedPasswordReset => 'Your password was reset';

  @override
  String get sessionEndedDeviceLimit => 'Signed in on another device';

  @override
  String get sessionEndedGeneric => 'Your session has ended';

  @override
  String get sessionEndedBackToLogin => 'Back to sign-in';

  @override
  String get sessionEndedSignInAgain => 'Sign in again';

  @override
  String appUpdateAvailable(String version) {
    return 'New version $version available';
  }

  @override
  String get appUpdateRequiredNote =>
      'This version is no longer supported. Please update to keep using the app.';

  @override
  String shareUploadingCount(int count) {
    return 'Uploading $count files...';
  }

  @override
  String shareDeliveredPrefix(int count) {
    return 'Sent to $count recipients. ';
  }

  @override
  String forwardCountMessages(int count) {
    return 'Forward $count messages';
  }

  @override
  String get appUpdateOptionalNote =>
      'Download and install over the current version — your data and sign-in are kept.';

  @override
  String get licenseWithinToday => 'today';

  @override
  String get passwordChangedSuccess => 'Password changed';

  @override
  String get forcedChangeWrongCurrent =>
      'The current password is incorrect. Check with your administrator.';

  @override
  String get forcedChangeTitle => 'Change your password to continue';

  @override
  String get forcedChangeBody =>
      'Your current password was issued by an administrator and can only be used once. Please set your own password.';

  @override
  String get newPasswordRequired => 'Please enter a new password';

  @override
  String get retypeNewPassword => 'Re-enter new password';

  @override
  String get retypePasswordMismatch => 'Passwords don\'t match';

  @override
  String get forgotPasswordNotAvailable =>
      'Password reset is still in development. Please contact your administrator for help.';

  @override
  String get forgotPasswordSubtitle =>
      'Enter your username\nto receive password reset instructions';

  @override
  String get forgotPasswordTitle => 'Forgot password';

  @override
  String get usernameHint => 'Username';

  @override
  String get sendRequest => 'Send request';

  @override
  String get backToSignIn => 'Back to sign-in';

  @override
  String get accountLockedTitle => 'Your account has been locked';

  @override
  String sessionEndedAt(String time) {
    return 'Time: $time';
  }

  @override
  String appUpdateRequired(String version) {
    return 'Update required — version $version';
  }

  @override
  String get appUpdateDownload => 'Download update';

  @override
  String get appUpdateLater => 'Later';

  @override
  String get appUpdateOpenFailed => 'Couldn\'t open the download page';

  @override
  String get noMatchingGroups => 'No matching groups found';

  @override
  String memberCount(int count) {
    return '$count members';
  }

  @override
  String daysShort(int count) {
    return '${count}d';
  }

  @override
  String errorOccurredWith(String error) {
    return 'An error occurred: $error';
  }

  @override
  String get errorLabel => 'Error';

  @override
  String get titleRequired => 'Please enter a title';

  @override
  String get uploading => 'Uploading...';

  @override
  String get compressingVideo => 'Compressing video...';

  @override
  String shareFileMissing(String name) {
    return '$name (no longer on this device)';
  }

  @override
  String shareFileTooLarge(String name, int maxMb) {
    return '$name (over ${maxMb}MB)';
  }

  @override
  String shareUploadFailed(String files) {
    return 'Not sent — couldn\'t upload $files. Tap Share to try again.';
  }

  @override
  String shareDelivered(int count) {
    return 'Shared with $count recipients';
  }

  @override
  String get sending => 'Sending...';

  @override
  String sharePartialFailure(String delivered, String names) {
    return '${delivered}Couldn\'t send to $names. Tap Share to try again.';
  }

  @override
  String get recentTab => 'Recent';

  @override
  String get noGroups => 'No groups.';

  @override
  String noOneMatches(String query) {
    return 'No one matches \"$query\"';
  }

  @override
  String get noConversations => 'No conversations.';

  @override
  String forwardedToCount(int count) {
    return 'Forwarded to $count conversations';
  }

  @override
  String get forwardFailed => 'Forwarding failed';

  @override
  String get searchHintDots => 'Search...';

  @override
  String get closeSearch => 'Close search';

  @override
  String get closeConversationInfo => 'Close conversation info';

  @override
  String get groupInfo => 'Group info';

  @override
  String get callPermissionCameraMic =>
      'Allow camera/microphone access in Settings to make calls';

  @override
  String get callPermissionMic =>
      'Allow microphone access in Settings to make calls';

  @override
  String callFailedWith(String error) {
    return 'Couldn\'t call: $error';
  }

  @override
  String get showImageList => 'Show photo list';

  @override
  String get hideImageList => 'Hide photo list';

  @override
  String get bookmarkRemovedToast => 'Bookmark removed';

  @override
  String get bookmarkAddedToast => 'Message bookmarked';

  @override
  String get bookmarkMessage => 'Bookmark message';

  @override
  String get bookmarkShort => 'Bookmark';

  @override
  String featureInDevelopment(String feature) {
    return '$feature — coming soon';
  }

  @override
  String featureRestrictedByOwner(String feature) {
    return '$feature — the group owner has turned this off for members';
  }

  @override
  String get comingSoonShort => 'Coming soon';

  @override
  String get voiceCallTooltip => 'Voice call';

  @override
  String get videoCallTooltip => 'Video call';

  @override
  String get callCalleeBusy => 'Busy — the recipient is on another call';

  @override
  String get callCallerBusy => 'You\'re already on another call';

  @override
  String get callFull => 'The call is full';

  @override
  String get callFailed => 'Couldn\'t call';

  @override
  String get deletedForYouToast => 'Deleted for you';

  @override
  String get deleteFailed => 'Couldn\'t delete';

  @override
  String get recallImageConfirmBody =>
      'Neither side will be able to see this photo anymore. Reactions and pins on it will be removed.';

  @override
  String get recallFailed => 'Couldn\'t recall';

  @override
  String get copyImage => 'Copy image';

  @override
  String get cannotLoadVideo => 'Couldn\'t load the video';

  @override
  String get copyLink => 'Copy link';

  @override
  String get download => 'Download';

  @override
  String get zoomIn => 'Zoom in';

  @override
  String get zoomOut => 'Zoom out';

  @override
  String get reactFailed => 'Couldn\'t add the reaction';

  @override
  String get saveToDevice => 'Save to device';

  @override
  String get maxAttachmentsReached => 'You can select up to 10 photos/files';

  @override
  String get micPermissionForVoice =>
      'The app needs microphone access to record voice messages.';

  @override
  String messageTooLong(int max) {
    return 'Messages can be at most $max characters';
  }

  @override
  String get mentionAllName => 'Mention everyone';

  @override
  String get mentionAllDesc => 'Notify everyone in the group';

  @override
  String get mentionGifName => 'Search GIFs';

  @override
  String get mentionGifDesc => 'Quickly send an animated image';

  @override
  String get mentionStickerName => 'Search stickers';

  @override
  String get mentionStickerDesc => 'Quickly send a sticker';

  @override
  String get location => 'Location';

  @override
  String get document => 'Document';

  @override
  String get cancelRecording => 'Cancel recording';

  @override
  String get recording => 'Recording...';

  @override
  String get sendVoiceMessage => 'Send voice message';

  @override
  String get exitGifSearch => 'Exit GIF search';

  @override
  String get messageCopied => 'Message copied';

  @override
  String get bookmarkFailed => 'Couldn\'t bookmark';

  @override
  String get recallTooOld => 'Messages older than 24 hours can\'t be recalled';

  @override
  String get undoFailed => 'Couldn\'t undo';

  @override
  String get reply => 'Reply';

  @override
  String get saveToMyDocuments => 'Save to My Documents';

  @override
  String get copyMessage => 'Copy message';

  @override
  String get showInFolder => 'Show in folder';

  @override
  String get selectMultipleMessages => 'Select multiple messages';

  @override
  String get forwardShort => 'Forward';

  @override
  String get saveToStoreShort => 'Save';

  @override
  String get copyImageShort => 'Copy image';

  @override
  String get selectMultipleShort => 'Select';

  @override
  String get detailsShort => 'Details';

  @override
  String get savedToMyDocuments => 'Saved to My Documents';

  @override
  String get saveToMyDocumentsFailed => 'Couldn\'t save to My Documents';

  @override
  String get savedFileMissing =>
      'The file is no longer where it was saved — please download it again';

  @override
  String get undo => 'Undo';

  @override
  String get recallMessageConfirmBody =>
      'Neither side will be able to see this message anymore. Reactions and pins on it will be removed.';

  @override
  String get createAppointment => 'Create reminder';

  @override
  String get turnedOff => 'Turned off';

  @override
  String stickerPacksLoadFailed(String error) {
    return 'Couldn\'t load sticker packs: $error';
  }

  @override
  String stickerLoadFailed(String error) {
    return 'Couldn\'t load stickers: $error';
  }

  @override
  String appointmentWithOlder(int count) {
    return 'Reminder (+$count more)';
  }

  @override
  String get editAppointment => 'Edit reminder';

  @override
  String weekdayLong(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      '1': 'Monday',
      '2': 'Tuesday',
      '3': 'Wednesday',
      '4': 'Thursday',
      '5': 'Friday',
      '6': 'Saturday',
      'other': 'Sunday',
    });
    return '$_temp0';
  }

  @override
  String weekdayShort(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      '1': 'Mon',
      '2': 'Tue',
      '3': 'Wed',
      '4': 'Thu',
      '5': 'Fri',
      '6': 'Sat',
      'other': 'Sun',
    });
    return '$_temp0';
  }

  @override
  String monthLabel(String month) {
    String _temp0 = intl.Intl.selectLogic(month, {
      '1': 'January',
      '2': 'February',
      '3': 'March',
      '4': 'April',
      '5': 'May',
      '6': 'June',
      '7': 'July',
      '8': 'August',
      '9': 'September',
      '10': 'October',
      '11': 'November',
      'other': 'December',
    });
    return '$_temp0';
  }

  @override
  String monthYearLabel(String month, String year) {
    String _temp0 = intl.Intl.selectLogic(month, {
      '1': 'January',
      '2': 'February',
      '3': 'March',
      '4': 'April',
      '5': 'May',
      '6': 'June',
      '7': 'July',
      '8': 'August',
      '9': 'September',
      '10': 'October',
      '11': 'November',
      'other': 'December',
    });
    return '$_temp0 $year';
  }

  @override
  String appointmentWhen(String weekday, String date, String time) {
    return '$weekday $date at $time';
  }

  @override
  String get repeatDaily => 'Daily';

  @override
  String get repeatWeekly => 'Weekly';

  @override
  String get repeatMonthly => 'Monthly';

  @override
  String get repeatNone => 'Doesn\'t repeat';

  @override
  String get repeatOnce => 'Once';

  @override
  String get remindEveryone => 'Remind everyone';

  @override
  String remindSomePeople(int count) {
    return 'Remind $count people';
  }

  @override
  String get appointmentCancelledStatus => 'Cancelled';

  @override
  String get appointmentRemindedStatus => 'Reminded';

  @override
  String get appointmentUpcomingStatus => 'Upcoming';

  @override
  String todayAt(String time) {
    return 'Today at $time';
  }

  @override
  String tomorrowAt(String time) {
    return 'Tomorrow at $time';
  }

  @override
  String dateAt(String date, String time) {
    return '$date at $time';
  }

  @override
  String get imageCopied => 'Image copied';

  @override
  String get imageCopyFailed => 'Couldn\'t copy the image to the clipboard';

  @override
  String get gifDisabled => 'GIFs aren\'t enabled';

  @override
  String get gifLoadFailed => 'Couldn\'t load GIFs, please try again';

  @override
  String get noGifs => 'No GIFs yet';

  @override
  String get noMatchingGifs => 'No matching GIFs';

  @override
  String get gifImage => 'GIF';

  @override
  String gifImageTitled(String title) {
    return 'GIF $title';
  }

  @override
  String get gifKeywordSuggestions =>
      'lol,good morning,hello,ok,angry,thank you,congrats,cry';

  @override
  String filePreviewTooLarge(int maxMb) {
    return 'Large file (>${maxMb}MB) — download it to open faster';
  }

  @override
  String get previewAction => 'Preview';

  @override
  String get pollEnded => 'Ended';

  @override
  String get pollChangeVote => 'Change vote';

  @override
  String pollVotersCount(int count) {
    return '$count people voted';
  }

  @override
  String get pollSharedLabel => 'Shared poll';

  @override
  String get at9Tomorrow => '9:00 tmrw';

  @override
  String get createShort => 'Create';

  @override
  String get seenAction => 'Seen';

  @override
  String get cancelAppointment => 'Cancel reminder';

  @override
  String get appointmentDetails => 'Reminder details';

  @override
  String get cancelAppointmentShort => 'Cancel reminder';

  @override
  String get appointmentContentRequired => 'Enter the reminder text';

  @override
  String get appointmentTimeRequired => 'Choose a reminder time';

  @override
  String get appointmentTimeInPast => 'The reminder time must be in the future';

  @override
  String get appointmentContentLabel => 'Content';

  @override
  String get appointmentContentHint => 'Enter text or paste a link';

  @override
  String get chooseTime => 'Choose time';

  @override
  String get in15Minutes => '15 min';

  @override
  String get in30Minutes => '30 min';

  @override
  String get reminderDateTime => 'Reminder date & time';

  @override
  String get repeatLabel => 'Repeat';

  @override
  String get skip => 'Skip';

  @override
  String get timeNotChosen => 'No time chosen';

  @override
  String get reminderTime => 'Reminder time';

  @override
  String get formatBold => 'Bold';

  @override
  String get formatItalic => 'Italic';

  @override
  String get formatStrike => 'Strikethrough';

  @override
  String get addFriend => 'Add friend';

  @override
  String get imageCopyFailedShort => 'Couldn\'t copy the image';

  @override
  String get documentNoPermission =>
      'You don\'t have permission to view this document';

  @override
  String get documentPreviewFailed => 'Couldn\'t preview this document';

  @override
  String get gifByKlipy => 'GIFs by KLIPY';

  @override
  String get searchGifHint => 'Search GIFs';

  @override
  String get photoPermissionForSend =>
      'The app needs access to your photo library to send photos.';

  @override
  String get grantPermission => 'Allow access';

  @override
  String get takePhoto => 'Take photo';

  @override
  String get photoLimitedAccessNotice =>
      'You\'ve allowed access to only some photos.';

  @override
  String get photoLimitedAccessManage => 'Manage';

  @override
  String get photoLimitedAccessSelectMore => 'Select more photos';

  @override
  String get photoLimitedAccessAllowAll => 'Allow access to all photos';

  @override
  String selectedPhotosCount(int count) {
    return '$count photos selected';
  }

  @override
  String sendWithCount(int count) {
    return 'Send ($count)';
  }

  @override
  String get fetchingLocation => 'Getting your current location…';

  @override
  String get mentionKeyboardHint => 'Press ↑, ↓ to choose, Enter to use';

  @override
  String get forwardedLabel => 'Forwarded';

  @override
  String get sendFailedShort => 'Failed';

  @override
  String get sentStatus => 'Sent';

  @override
  String get sendFailedTapToRetry => 'Failed to send. Tap to retry.';

  @override
  String voicePlayFailed(String error) {
    return 'Couldn\'t play the voice message: $error';
  }

  @override
  String get callBack => 'Call back';

  @override
  String get thisIsYou => 'This is you';

  @override
  String get attachment => 'Attachment';

  @override
  String get officePreviewProdOnly =>
      'Office preview only works in production (not locally) — downloading the file instead';

  @override
  String get sharedLocation => 'Shared location';

  @override
  String get viewOnMap => 'View on map';

  @override
  String get stickerUnavailable => 'Sticker unavailable';

  @override
  String get messageStatus => 'Message status';

  @override
  String get noOneSeenYet => 'No one has seen this yet';

  @override
  String seenByCount(int count) {
    return 'Seen ($count)';
  }

  @override
  String get addReaction => 'React';

  @override
  String get sendFailedAction => 'Couldn\'t send';

  @override
  String openFailedWith(String error) {
    return 'Couldn\'t open: $error';
  }

  @override
  String get documentViewerOpenFailed => 'Couldn\'t open the document viewer';

  @override
  String get emojiSmileys => 'Smileys & Emotion';

  @override
  String get emojiAnimals => 'Animals & Nature';

  @override
  String get emojiFoods => 'Food & Drink';

  @override
  String get emojiActivities => 'Activities';

  @override
  String get emojiTravel => 'Travel & Places';

  @override
  String get emojiObjects => 'Objects';

  @override
  String get emojiSymbols => 'Symbols';

  @override
  String get emojiFlags => 'Flags';

  @override
  String get unsentCancelSend => 'Cancel sending';

  @override
  String get unsentPending => 'Message waiting to be sent';

  @override
  String get chatSearchLoading => 'Searching...';

  @override
  String chatSearchResultIndex(int index, int total) {
    return 'Result $index / $total';
  }

  @override
  String get peerDeactivatedComposerReason =>
      'This account has been locked and can\'t receive new messages';

  @override
  String get roomLockedComposerReason =>
      'The group is locked; only the owner and deputies can send messages';

  @override
  String get welcomeHintMessaging => 'Instant messaging';

  @override
  String get welcomeHintCalls => 'Voice & video calls';

  @override
  String get welcomeHintDocuments => 'Document sharing';

  @override
  String get unknownUser => 'User';

  @override
  String pollCreatedBy(String name, String when) {
    return 'Created by $name · $when';
  }

  @override
  String get pollNotInYourConversation =>
      'This poll is in a conversation you\'re not part of';

  @override
  String get groupDissolved => 'The group has been dissolved';

  @override
  String get removedFromGroup => 'You were removed from the group';

  @override
  String pollCreateFailed(String error) {
    return 'Couldn\'t create the poll: $error';
  }

  @override
  String pollVoteFailed(String error) {
    return 'Couldn\'t vote: $error';
  }

  @override
  String get closePoll => 'Close poll';

  @override
  String get closePollConfirm => 'Once closed, nobody can vote anymore.';

  @override
  String closePollFailed(String error) {
    return 'Couldn\'t close the poll: $error';
  }

  @override
  String get locationServiceOff => 'Turn on location services (GPS) to share';

  @override
  String get locationPermissionNeeded =>
      'Location permission is needed to share';

  @override
  String get currentLocation => 'Current location';

  @override
  String get locationUnavailable =>
      'Couldn\'t determine your location, try again somewhere more open';

  @override
  String locationFailed(String error) {
    return 'Couldn\'t get your location: $error';
  }

  @override
  String voiceSendFailed(String error) {
    return 'Couldn\'t send the voice message: $error';
  }

  @override
  String appointmentCreateFailed(String error) {
    return 'Couldn\'t create the reminder: $error';
  }

  @override
  String get appointmentUpdated => 'Reminder updated';

  @override
  String appointmentUpdateFailed(String error) {
    return 'Couldn\'t update the reminder: $error';
  }

  @override
  String get cancelAppointmentConfirm =>
      'Are you sure you want to cancel this reminder?';

  @override
  String get appointmentCancelled => 'Reminder cancelled';

  @override
  String appointmentCancelFailed(String error) {
    return 'Couldn\'t cancel the reminder: $error';
  }

  @override
  String get appointmentCannotForward => 'Reminders can\'t be forwarded';

  @override
  String deletedCountForYou(int count) {
    return 'Deleted $count messages for you';
  }

  @override
  String undoFailedWith(String error) {
    return 'Couldn\'t undo: $error';
  }

  @override
  String deleteFailedWith(String error) {
    return 'Couldn\'t delete: $error';
  }

  @override
  String gifSendFailed(String error) {
    return 'Couldn\'t send the GIF: $error';
  }

  @override
  String noteCreateFailed(String error) {
    return 'Couldn\'t create the note: $error';
  }

  @override
  String noteUnpinFailed(String error) {
    return 'Couldn\'t unpin the note: $error';
  }

  @override
  String noteEditFailed(String error) {
    return 'Couldn\'t edit the note: $error';
  }

  @override
  String get dropFilesHere => 'Drop files here to send';

  @override
  String get dropFilesHint => 'Photos and documents up to 50MB are supported';

  @override
  String get messageNoLongerInConversation =>
      'This message is no longer in your conversation';

  @override
  String get chatSearchPrompt => 'Search messages';

  @override
  String get welcomeTitle => 'Welcome to ViVi Chat';

  @override
  String get welcomeBody =>
      'Pick a conversation from the list on the left to get started, or search for a colleague to message.';

  @override
  String get resend => 'Resend';

  @override
  String get contactSearchFailed => 'Search failed. Try again later.';

  @override
  String get contactSearchHint => 'Search contacts by name';

  @override
  String get contactEmpty => 'No contacts yet — type a name to find someone.';

  @override
  String contactNoMatch(String query) {
    return 'No one matches \"$query\".';
  }

  @override
  String addMembersAddedAndPending(int added, int pending) {
    return 'Added $added members, $pending waiting for owner/deputy approval';
  }

  @override
  String addMembersAdded(int count) {
    return 'Added $count members';
  }

  @override
  String get addMembersPendingOne =>
      'Request sent, waiting for owner/deputy approval';

  @override
  String addMembersPendingMany(int count) {
    return 'Requests sent for $count people, waiting for owner/deputy approval';
  }

  @override
  String addMembersSkipped(int count) {
    return '$count people couldn\'t be added to the group';
  }

  @override
  String get adding => 'Adding…';

  @override
  String get alreadyJoined => 'Joined';

  @override
  String get pendingApproval => 'Pending approval';

  @override
  String membersWithCount(int count) {
    return 'Members ($count)';
  }

  @override
  String promotedToAdmin(String name) {
    return 'Promoted $name to admin';
  }

  @override
  String demotedToMember(String name) {
    return 'Demoted $name to member';
  }

  @override
  String joinApproved(String name) {
    return 'Approved $name to join';
  }

  @override
  String joinRejected(String name) {
    return 'Declined $name';
  }

  @override
  String get approveFailed => 'Couldn\'t approve';

  @override
  String get rejectFailed => 'Couldn\'t decline';

  @override
  String joinRequestAddedBy(String name, String time) {
    return 'Added by $name · $time';
  }

  @override
  String joinRequestAccountLocked(String origin) {
    return '$origin · Account locked';
  }

  @override
  String transferOwnershipConfirm(String name) {
    return 'Transfer group ownership to $name? You will become a deputy.';
  }

  @override
  String get thisMember => 'this member';

  @override
  String get deputiesNoMembers => 'The group has no members to appoint.';

  @override
  String deputiesNoMatch(String query) {
    return 'No members match \"$query\".';
  }

  @override
  String get welcomeChoose => 'Choose ';

  @override
  String get welcomeReplyQuoted => '\"Reply\"';

  @override
  String get welcomeToQuote => ' to quote a message';

  @override
  String groupMaxMembers(int count) {
    return 'Groups can have at most $count members';
  }

  @override
  String get groupAvatar => 'Group photo';

  @override
  String get groupNoAvatar => 'The group has no photo yet';

  @override
  String get groupAvatarDeleteTitle => 'Remove group photo?';

  @override
  String get groupAvatarDeleteBody =>
      'The group will go back to the default icon.';

  @override
  String get groupCreatedAvatarFailed =>
      'The group was created but its photo couldn\'t be set. You can try again in Group management.';

  @override
  String get addMembersFailed => 'Couldn\'t add members';

  @override
  String get noChatsYetSearchHint =>
      'No chats yet — type a name/@username to find colleagues.';

  @override
  String get changeRoleFailedAction => 'Couldn\'t change the role';

  @override
  String removeMemberConfirm(String name) {
    return 'Are you sure you want to remove $name from the group?';
  }

  @override
  String memberRemoved(String name) {
    return 'Removed $name from the group';
  }

  @override
  String get removeFailedAction => 'Couldn\'t remove';

  @override
  String get demoteToMember => 'Demote to member';

  @override
  String get promoteToAdminLabel => 'Promote to admin';

  @override
  String get administrator => 'Admin';

  @override
  String groupLoadFailed(String error) {
    return 'Couldn\'t load the group: $error';
  }

  @override
  String groupNamedNoAvatar(String name) {
    return 'The group \"$name\" has no photo yet';
  }

  @override
  String get groupAvatarDeleteBodyAll =>
      'The group will go back to the default icon for all members.';

  @override
  String get blockFromGroup => 'Block from group';

  @override
  String get blockedExplanation =>
      'Blocked people can\'t rejoin the group unless the owner or a deputy unblocks them or adds them back.';

  @override
  String get addToBlockList => 'Add to block list';

  @override
  String blockedListCount(int count) {
    return 'Blocked ($count)';
  }

  @override
  String get noMembersToBlock => 'There are no members who can be blocked';

  @override
  String blockMemberConfirm(String name) {
    return 'Are you sure you want to block $name from the group? They will be removed and can\'t rejoin until unblocked.';
  }

  @override
  String get block => 'Block';

  @override
  String memberBlocked(String name) {
    return 'Blocked $name from the group';
  }

  @override
  String get blockFailed => 'Couldn\'t block';

  @override
  String get unblockMember => 'Unblock member';

  @override
  String unblockConfirm(String name) {
    return 'Unblock $name? They can be added back to the group.';
  }

  @override
  String get unblock => 'Unblock';

  @override
  String memberUnblocked(String name) {
    return 'Unblocked $name';
  }

  @override
  String get unblockFailed => 'Couldn\'t unblock';

  @override
  String get searchMembers => 'Search members';

  @override
  String get noMatchingMembers => 'No matching members';

  @override
  String get blockMember => 'Block member';

  @override
  String loadListFailed(String error) {
    return 'Couldn\'t load the list: $error';
  }

  @override
  String get adjustDeputies => 'Manage deputies';

  @override
  String get renameGroup => 'Rename group';

  @override
  String get groupName => 'Group name';

  @override
  String joinRequestsPending(int count) {
    return '$count join requests awaiting approval';
  }

  @override
  String get reviewMembers => 'Member approval';

  @override
  String pendingApprovalCount(int count) {
    return 'Pending approval ($count)';
  }

  @override
  String get joinRequestAlreadyHandled =>
      'This request has already been handled';

  @override
  String get approve => 'Approve';

  @override
  String get noJoinRequests =>
      'No requests awaiting approval.\nWhen members add people to the group, requests will show up here.';

  @override
  String get ownerAndDeputies => 'Owner & deputies';

  @override
  String deputiesCount(int count) {
    return 'Deputies ($count)';
  }

  @override
  String get noDeputies => 'The group has no deputies yet.';

  @override
  String get transferOwnership => 'Transfer ownership';

  @override
  String get transferOwnershipHint =>
      'The selected person will become the group owner. You stay in the group but can\'t get this role back unless they give it back.';

  @override
  String get transferShort => 'Transfer';

  @override
  String get ownershipTransferred => 'Ownership transferred';

  @override
  String get transferFailed => 'Couldn\'t transfer ownership';

  @override
  String get removeShort => 'Remove';

  @override
  String cannotLoadList(String error) {
    return 'Couldn\'t load the list: $error';
  }

  @override
  String get manageGroup => 'Manage group';

  @override
  String get deleteGroup => 'Delete group';

  @override
  String get allowMembersTo => 'Allow group members to:';

  @override
  String get permChangeNameAvatar => 'Change the group name & photo';

  @override
  String get permCreateNoteAppointment => 'Create notes and reminders';

  @override
  String get permCreatePoll => 'Create polls';

  @override
  String get permSendMessages => 'Send messages';

  @override
  String get permRequireApproval => 'Approve new members';

  @override
  String get permHighlightAdmins => 'Highlight messages from owner/deputies';

  @override
  String get permNewMembersReadHistory =>
      'Let new members read recent messages';

  @override
  String get permJoinLink => 'Allow joining via group link';

  @override
  String get comingSoonBadge => 'Soon';

  @override
  String get changeGroupPhoto => 'Change group photo';

  @override
  String get dissolveGroup => 'Dissolve group';

  @override
  String get dissolveGroupConfirm =>
      'Remove everyone from the group and delete its messages? A dissolved group CANNOT be restored.';

  @override
  String get no => 'No';

  @override
  String get groupDissolvedToast => 'Group dissolved';

  @override
  String get transferAndLeaveConfirm =>
      'Ownership will be transferred to the selected member, then you will leave the group. Continue?';

  @override
  String get leaveGroupConfirm =>
      'Are you sure you want to leave this group? You won\'t get new messages from it after leaving.';

  @override
  String get leaveGroupFailedAction => 'Couldn\'t leave the group';

  @override
  String get chooseNewOwner => 'Choose a new owner';

  @override
  String get transferBeforeLeaving =>
      'You need to transfer ownership to another member before leaving the group.';

  @override
  String loadFailedWith(String error) {
    return 'Couldn\'t load: $error';
  }

  @override
  String get noOneToTransferTo =>
      'There\'s no one left to take over. Use \"Dissolve group\" instead of leaving.';

  @override
  String get continueAction => 'Continue';

  @override
  String get welcomeInvite => 'Invite colleagues';

  @override
  String get welcomeToGroup => ' to the group ';

  @override
  String get welcomeType => 'Type ';

  @override
  String get welcomeTo => ' to ';

  @override
  String get welcomeMention => 'mention and get the attention';

  @override
  String get welcomeOfColleagues => ' of colleagues in the group';

  @override
  String get storeFullKeepFailed =>
      'Storage is full — free up space, then keep this item';

  @override
  String get keepFailed => 'Couldn\'t keep this item, try again later';

  @override
  String get goToOriginalMessage => 'Go to original message';

  @override
  String get originalMessageGone => 'Original message no longer exists';

  @override
  String get kindVoiceShort => 'Voice';

  @override
  String get myDocumentsSubtitle => 'Save and sync data across your devices';

  @override
  String get tabLinks => 'Links';

  @override
  String get tabTexts => 'Text';

  @override
  String get storageFull =>
      'Storage is full. New items will be deleted after a while — free up space to keep them.';

  @override
  String get storageNearlyFull =>
      'Storage is almost full. Free up space so new items are kept long-term.';

  @override
  String get expiresToday => 'Expires today';

  @override
  String daysLeft(int days) {
    return '$days days left';
  }

  @override
  String get unpinShort => 'Unpin';

  @override
  String notePinToggleFailed(String action, String error) {
    return 'Couldn\'t $action the note: $error';
  }

  @override
  String get pinVerb => 'pin';

  @override
  String get unpinVerb => 'unpin';

  @override
  String createdByName(String name) {
    return 'Created by $name';
  }

  @override
  String noteCreatedBy(String name, String when) {
    return 'Created by $name - $when';
  }

  @override
  String get editedSuffix => ' · edited';

  @override
  String get saveNote => 'Save note';

  @override
  String get editNote => 'Edit note';

  @override
  String get bgDefault => 'Default';

  @override
  String get bgSoftBlue => 'Soft blue';

  @override
  String get bgFreshGreen => 'Fresh green';

  @override
  String get bgDreamyPink => 'Dreamy pink';

  @override
  String get bgWarmYellow => 'Warm yellow';

  @override
  String get bgMinimalGray => 'Minimal gray';

  @override
  String get fileTypeAll => 'File type';

  @override
  String get fileTypeDocument => 'Documents';

  @override
  String get fileTypeSpreadsheet => 'Spreadsheets';

  @override
  String get fileTypePresentation => 'Presentations';

  @override
  String get fileTypeArchive => 'Archives';

  @override
  String get cleanUpStorage => 'Clean up storage';

  @override
  String get listLoadFailedPullToRetry =>
      'Couldn\'t load the list. Pull down to try again.';

  @override
  String get storageEmpty => 'Nothing in storage is taking up space yet.';

  @override
  String selectedItemsSize(int count, String size) {
    return '$count items selected · $size';
  }

  @override
  String get deleteFromStorageTitle => 'Delete from storage?';

  @override
  String deleteFromStorageBody(int count, String size) {
    return 'Delete $count items and free $size.\nDeleted items can\'t be recovered.';
  }

  @override
  String freedSpace(String size) {
    return 'Freed $size';
  }

  @override
  String get deleteUnsuccessful => 'Couldn\'t delete, try again later';

  @override
  String get movedToLongTerm => 'Moved to long-term storage';

  @override
  String get filePreviewUnavailable => 'This file can\'t be previewed';

  @override
  String get originalMessageUnavailable =>
      'The original message is no longer available';

  @override
  String get expiringSoon => 'Expiring soon';

  @override
  String get keepLongTerm => 'Keep long-term';

  @override
  String get openMyDocumentsFailed => 'Couldn\'t open My Documents';

  @override
  String get myDocumentsIntroTitle => 'Your own private storage';

  @override
  String get myDocumentsIntroBody =>
      'My Documents lets you save photos, videos, files, or keep messages from any conversation. Pin it for quick access next time.';

  @override
  String get myDocumentsPinned => 'Pinned My Documents';

  @override
  String get pinFailedAction => 'Couldn\'t pin';

  @override
  String storageUsed(String used, String quota) {
    return 'Used $used / $quota';
  }

  @override
  String temporaryItemsWillExpire(int count) {
    return '$count temporary items will be deleted when they expire';
  }

  @override
  String get cleanUp => 'Clean up';

  @override
  String temporaryItemsSummary(int count, String size) {
    return '$count temporary items · $size';
  }

  @override
  String get viewNote => 'View note';

  @override
  String get noteCreateFailedAction => 'Couldn\'t create the note';

  @override
  String get noteEditFailedAction => 'Couldn\'t edit the note';

  @override
  String get deleteNoteTitle => 'Delete note?';

  @override
  String get deleteNoteBody =>
      'The note will be removed from everyone\'s board.';

  @override
  String get deleteNoteFailed => 'Couldn\'t delete the note';

  @override
  String get pollCreateFailedAction => 'Couldn\'t create the poll';

  @override
  String get pollVoteFailedAction => 'Couldn\'t vote';

  @override
  String get unpinFailedAction => 'Couldn\'t unpin';

  @override
  String get endPollFailed => 'Couldn\'t end the poll';

  @override
  String get featureInDevelopmentPlain => 'This feature is under development';

  @override
  String get nicknameExplanation =>
      'A nickname helps you recognize colleagues more easily and is only visible to you.';

  @override
  String get nicknameHint => 'Enter a nickname';

  @override
  String get nicknameUpdated => 'Nickname updated';

  @override
  String get updateFailedAction => 'Couldn\'t update';

  @override
  String get contentLabel => 'Content';

  @override
  String get noteContentHint => 'Enter text or paste a link';

  @override
  String get pinConversationNote => 'Pin note to conversation';

  @override
  String get copyContent => 'Copy content';

  @override
  String get noteCopied => 'Note copied';

  @override
  String get remindersLoadFailed => 'Couldn\'t load reminders';

  @override
  String get appointmentCreateFailedShort => 'Couldn\'t create the reminder';

  @override
  String get appointmentUpdateFailedShort => 'Couldn\'t update the reminder';

  @override
  String cancelNamedAppointment(String title) {
    return 'Cancel the reminder \"$title\"?';
  }

  @override
  String get appointmentCancelFailedShort => 'Couldn\'t cancel the reminder';

  @override
  String get pastSection => 'Past';

  @override
  String get changeChatBackground => 'Change chat background';

  @override
  String get backgroundFromPhotoApplied => 'Background applied from photo';

  @override
  String backgroundApplied(String name) {
    return 'Applied background \"$name\"';
  }

  @override
  String get photoFromDevice => 'Photo from device';

  @override
  String get filterByFileType => 'Filter by file type';

  @override
  String get noResultsFound => 'No results found';

  @override
  String get deleteFileFailed => 'Couldn\'t delete the file';

  @override
  String get actionsTooltip => 'Actions';

  @override
  String gridColumnsChanged(int count) {
    return 'Changed layout to $count columns';
  }

  @override
  String get shareSuccess => 'Shared!';

  @override
  String get shareFailedAction => 'Couldn\'t share';

  @override
  String get allConversationsLoaded => 'All conversations loaded';

  @override
  String get createGroupInDevelopment =>
      'Creating a new group here is coming soon';

  @override
  String get callRinging => 'Ringing...';

  @override
  String get callConnecting => 'Connecting...';

  @override
  String get callReconnecting => 'Reconnecting...';

  @override
  String get youAreSharingScreen => 'You\'re sharing your screen';

  @override
  String someoneSharingScreen(String name) {
    return '$name is sharing their screen';
  }

  @override
  String get mutedLabel => 'Muted';

  @override
  String namesMuted(String names) {
    return '$names muted';
  }

  @override
  String get incomingVideoCall => 'Incoming video call...';

  @override
  String get incomingVoiceCall => 'Incoming voice call...';

  @override
  String get incomingGroupVideoCall => 'Incoming group video call...';

  @override
  String get incomingGroupVoiceCall => 'Incoming group voice call...';

  @override
  String get unmuteMic => 'Unmute';

  @override
  String get lowerHand => 'Lower hand';

  @override
  String get raiseHand => 'Raise hand';

  @override
  String get speakerView => 'Speaker view';

  @override
  String get gridView => 'Grid view';

  @override
  String get stopSharing => 'Stop sharing';

  @override
  String get shareScreen => 'Share screen';

  @override
  String get turnOffCamera => 'Turn off camera';

  @override
  String get turnOnCamera => 'Turn on camera';

  @override
  String get screenShareFailedMac =>
      'Couldn\'t share your screen. Open System Settings › Privacy & Security › Screen Recording, allow this app, then try again.';

  @override
  String get screenShareFailed =>
      'Couldn\'t share your screen. Please try again.';

  @override
  String get inviting => 'Inviting…';

  @override
  String get inviteAction => 'Invite';

  @override
  String inviteCount(int count) {
    return 'Invite $count people';
  }

  @override
  String get speakerShort => 'Speaker';

  @override
  String get gridShort => 'Grid';

  @override
  String get yourScreen => 'Your screen';

  @override
  String screenOf(String name) {
    return 'Screen · $name';
  }

  @override
  String get pollAlreadyOpen => 'A poll is already open — close it first';

  @override
  String get pollCreateFailedShort => 'Couldn\'t create the poll';

  @override
  String get voteLockedOrClosed => 'Your vote is locked or the poll is closed';

  @override
  String get voteSendFailed => 'Couldn\'t submit your vote';

  @override
  String get questionInvalid => 'Invalid question';

  @override
  String get questionSendFailed => 'Couldn\'t send the question';

  @override
  String get participant => 'Participant';

  @override
  String get answered => 'Answered';

  @override
  String entireScreen(String name) {
    return 'Entire screen · $name';
  }

  @override
  String get callTitle => 'Call';

  @override
  String peopleInCall(int count) {
    return '$count people in the call';
  }

  @override
  String get waitingForOthers => 'Waiting for others...';

  @override
  String get fullScreenIntentTitle => 'Turn on incoming call screen';

  @override
  String get fullScreenIntentBody =>
      'Android hasn\'t allowed this app to show the incoming call screen while the phone is locked. Without it you\'ll only see a small notification and may miss calls.\n\nIn the Settings screen that opens, turn on \"Full screen notifications\".';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get micPermissionNeeded => 'Microphone access needed';

  @override
  String get micPermissionForCall =>
      'Allow microphone access for the app in Settings to take calls.';

  @override
  String get groupCall => 'Group call';

  @override
  String get joinCallFailed => 'Couldn\'t join the call';

  @override
  String callOngoingWithCount(int count) {
    return 'Call in progress · $count people';
  }

  @override
  String get speakerphone => 'Speaker';

  @override
  String get sendReaction => 'React';

  @override
  String get raisedHandsList => 'Raised hands';

  @override
  String get addPeople => 'Add people';

  @override
  String get qaTitle => 'Q&A';

  @override
  String get cameraPermissionNeeded => 'Allow camera access in Settings';

  @override
  String get switchCamera => 'Switch camera';

  @override
  String get replaceSharerTitle => 'Replace the current presenter?';

  @override
  String get replaceSharerBody =>
      'Someone is already sharing their screen. Starting to share will stop their presentation.';

  @override
  String get replace => 'Replace';

  @override
  String invitedToCall(int count) {
    return 'Invited $count people to the call';
  }

  @override
  String get inviteFailed => 'Couldn\'t invite';

  @override
  String get addPeopleToCall => 'Add people to the call';

  @override
  String get inviteSearchHint =>
      'Type a name or @username to find people to invite.';

  @override
  String get reactionsLabel => 'Reactions';

  @override
  String get handsRaised => 'Raised hands';

  @override
  String get youAreSharingThisScreen => 'You\'re sharing this screen';

  @override
  String get question => 'Question';

  @override
  String optionNumber(int number) {
    return 'Option $number';
  }

  @override
  String get startPoll => 'Start poll';

  @override
  String get singleChoice => 'Single choice';

  @override
  String get multipleChoice => 'Multiple choice';

  @override
  String get closePollFailedShort => 'Couldn\'t close the poll';

  @override
  String get closedLabel => 'Closed';

  @override
  String get submitVote => 'Submit vote';

  @override
  String get voteLocked => 'You\'ve voted — your vote is locked';

  @override
  String get upvoteFailed => 'Couldn\'t update the upvote';

  @override
  String get statusUpdateFailed => 'Couldn\'t update the status';

  @override
  String qaWithCount(int count) {
    return 'Q&A ($count)';
  }

  @override
  String get noQuestions => 'No questions yet';

  @override
  String get askQuestionHint => 'Ask a question...';

  @override
  String handsRaisedCount(int count) {
    return 'Raised hands ($count)';
  }

  @override
  String get noRaisedHands => 'No raised hands';

  @override
  String listSourcesFailed(String error) {
    return 'Couldn\'t list sources: $error';
  }

  @override
  String get noShareSources => 'Nothing available to share';

  @override
  String get chooseWhatToShare => 'Choose what to share';

  @override
  String get shareSourceHint =>
      'Choose a Screen to share everything (others still see it when you switch tabs/apps). Choose a Window to share only that app.';

  @override
  String get personalStickerTab => 'Mine';

  @override
  String get personalStickerEmptyTitle => 'No stickers yet';

  @override
  String get personalStickerEmptyHint =>
      'Tap + to make a sticker from your photo';

  @override
  String get personalStickerCreate => 'Create sticker';

  @override
  String get personalStickerCreateAction => 'Create';

  @override
  String get personalStickerCropHint =>
      'Drag the frame or its corners to choose the part to use';

  @override
  String get personalStickerProcessing => 'Creating sticker…';

  @override
  String get personalStickerCreated => 'Added to My stickers';

  @override
  String get personalStickerAlreadyExists =>
      'This sticker is already in your collection';

  @override
  String get personalStickerSaveAsSticker => 'Save as sticker';

  @override
  String get personalStickerDelete => 'Remove from My stickers';

  @override
  String get personalStickerDeleteConfirmTitle => 'Remove this sticker?';

  @override
  String get personalStickerDeleteConfirmBody =>
      'It will disappear from your collection. Messages you already sent will still show it.';

  @override
  String get personalStickerDeleted => 'Sticker removed';

  @override
  String get personalStickerDeleteFailed => 'Couldn\'t remove the sticker';

  @override
  String get personalStickerCreateFailed => 'Couldn\'t create the sticker';

  @override
  String get personalStickerSaveFailed => 'Couldn\'t save the sticker';

  @override
  String get personalStickerLoadFailed => 'Couldn\'t load My stickers';

  @override
  String personalStickerCollectionFull(int max) {
    return 'Your collection already has $max stickers. Remove some to add new ones';
  }

  @override
  String personalStickerDailyLimit(int limit) {
    return 'You\'ve used all $limit sticker creations for today. Try again tomorrow';
  }

  @override
  String get personalStickerFileTooLarge =>
      'The image is too large to use as a sticker';

  @override
  String get personalStickerUnsupportedFormat =>
      'This format can\'t be used for a sticker. Choose a JPG, PNG or WebP image.';

  @override
  String get personalStickerInvalidImage =>
      'This image is damaged and can\'t be read. Try another one.';

  @override
  String get personalStickerGifNotSupported =>
      'Stickers are still images, so GIFs aren\'t supported yet. Choose a JPG, PNG or WebP image.';

  @override
  String get personalStickerAnimatedNotice =>
      'This is an animated image. The sticker uses only the first frame, so it won\'t move.';

  @override
  String get personalStickerImageTooLarge =>
      'The image is too big, please choose a smaller one';

  @override
  String get personalStickerBadAspectRatio =>
      'The image is too long or too wide for a sticker';

  @override
  String get personalStickerBusy =>
      'The server is busy processing images, please try again in a moment';

  @override
  String get personalStickerNotPersonal =>
      'Only personal stickers can be saved';

  @override
  String get personalStickerRemovedOnSend =>
      'This sticker was removed from your collection';

  @override
  String get personalStickerNotOwned =>
      'You can\'t send someone else\'s personal sticker';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get privacyPolicyOpenFailed =>
      'Couldn\'t open the privacy policy page';

  @override
  String get formatUnderline => 'Underline';

  @override
  String get formatCode => 'Code';

  @override
  String get formatFontSize => 'Font size';

  @override
  String get formatTextColor => 'Text color';

  @override
  String get formatClear => 'Clear formatting';

  @override
  String get formatBulletList => 'Bulleted list';

  @override
  String get formatNumberedList => 'Numbered list';

  @override
  String get formatIndent => 'Increase indent';

  @override
  String get formatOutdent => 'Decrease indent';

  @override
  String get formatUndo => 'Undo';

  @override
  String get formatRedo => 'Redo';

  @override
  String get formatExpandComposer => 'Expand composer';

  @override
  String get formatCollapseComposer => 'Collapse composer';

  @override
  String get formatSizeSmall => 'Small';

  @override
  String get formatSizeNormal => 'Normal';

  @override
  String get formatSizeLarge => 'Large';

  @override
  String get formatSizeExtraLarge => 'Extra large';

  @override
  String get formatColorDefault => 'Default';

  @override
  String get formatColorRed => 'Red';

  @override
  String get formatColorOrange => 'Orange';

  @override
  String get formatColorYellow => 'Yellow';

  @override
  String get formatColorGreen => 'Green';

  @override
  String get formatColorBlue => 'Blue';

  @override
  String get formatColorPurple => 'Purple';

  @override
  String formatHintWithShortcut(String shortcut) {
    return 'Press $shortcut to format your message';
  }

  @override
  String get formatTooLarge => 'This message has too much formatting';

  @override
  String get errLdapUnavailable =>
      'Can\'t reach your company\'s sign-in server. Please try again later.';

  @override
  String get errLdapAccessDenied =>
      'Your account hasn\'t been granted access to this app. Please contact your administrator.';

  @override
  String get errPasswordManagedByLdap =>
      'This account\'s password is managed by your company\'s system. Please change it there.';

  @override
  String get authSourceLdapBadge => 'LDAP';

  @override
  String get auditLogTitle => 'Activity log';

  @override
  String get auditLogDescription =>
      'Sign-ins, password changes and admin actions. Kept for at least 12 months.';

  @override
  String get auditFilterAll => 'All events';

  @override
  String get auditEmpty => 'No events yet';

  @override
  String get auditLoadMore => 'Load more';

  @override
  String get auditFailedBadge => 'Failed';

  @override
  String get auditActionLoginSucceeded => 'Signed in';

  @override
  String get auditActionLoginFailed => 'Sign-in failed';

  @override
  String get auditActionPasswordChanged => 'Changed own password';

  @override
  String get auditActionUserCreated => 'Account created';

  @override
  String get auditActionUserUpdated => 'Account updated';

  @override
  String get auditActionUserPasswordReset => 'Password reset';

  @override
  String get auditActionUserRoleChanged => 'Role changed';

  @override
  String get auditActionUserDeactivated => 'Account locked';

  @override
  String get auditActionUserReactivated => 'Account unlocked';

  @override
  String get twoFactorTitle => 'Two-factor authentication';

  @override
  String get twoFactorDescription =>
      'Besides your password, every sign-in also needs a 6-digit code from Google Authenticator or Microsoft Authenticator on your phone.';

  @override
  String get twoFactorStatusOn => 'On';

  @override
  String get twoFactorStatusOff => 'Off';

  @override
  String twoFactorRecoveryRemaining(int count) {
    return '$count recovery codes left';
  }

  @override
  String get twoFactorEnable => 'Turn on two-factor';

  @override
  String get twoFactorDisable => 'Turn off two-factor';

  @override
  String get twoFactorScanQr =>
      '1. Open your authenticator app and scan this QR code';

  @override
  String get twoFactorManualKey => 'Can\'t scan? Enter this key in the app:';

  @override
  String get twoFactorEnterCode => '2. Enter the 6-digit code shown in the app';

  @override
  String get twoFactorCodeHint => '6-digit code';

  @override
  String get twoFactorConfirm => 'Confirm';

  @override
  String get twoFactorRecoveryTitle => 'Save your recovery codes';

  @override
  String get twoFactorRecoveryBody =>
      'Each code works once if you lose your phone. Keep them somewhere safe — this is the only time they are shown.';

  @override
  String get twoFactorCopyCodes => 'Copy all';

  @override
  String get twoFactorCodesCopied => 'Recovery codes copied';

  @override
  String get twoFactorDone => 'I\'ve saved them';

  @override
  String get twoFactorDisableBody =>
      'Enter your current 6-digit code or a recovery code to turn off two-factor.';

  @override
  String get twoFactorLoginTitle => 'Enter verification code';

  @override
  String get twoFactorLoginBody =>
      'Open the authenticator app on your phone and enter the 6-digit code. Lost your phone? Enter a recovery code.';

  @override
  String get twoFactorCodeOrRecoveryHint => '6-digit code or recovery code';

  @override
  String get twoFactorForcedTitle =>
      'Your company requires two-factor authentication';

  @override
  String get twoFactorForcedBody =>
      'Please turn on two-factor authentication before continuing.';

  @override
  String get twoFactorEnabledToast => 'Two-factor authentication is on';

  @override
  String get twoFactorDisabledToast => 'Two-factor authentication is off';

  @override
  String get adminResetTwoFactor => 'Remove two-factor';

  @override
  String adminResetTwoFactorConfirm(String name) {
    return 'Remove two-factor for $name? Their next sign-in will only need a password.';
  }

  @override
  String get adminResetTwoFactorDone => 'Two-factor removed';

  @override
  String get errInvalidTwoFactorCode =>
      'The code is wrong or has already been used.';

  @override
  String get errTwoFactorChallengeExpired =>
      'Time ran out. Please sign in again.';

  @override
  String get errTwoFactorSetupRequired =>
      'Your company requires two-factor authentication before continuing.';

  @override
  String get auditActionTwoFactorEnabled => 'Two-factor turned on';

  @override
  String get auditActionTwoFactorDisabled => 'Two-factor turned off';

  @override
  String get auditActionTwoFactorReset => 'Two-factor removed by admin';

  @override
  String get auditActionTwoFactorRecoveryCodeUsed => 'Recovery code used';

  @override
  String messageRetentionNotice(int days) {
    return 'Per company policy, messages and files older than $days days are permanently deleted.';
  }

  @override
  String get auditActionMessagesExpired => 'Expired messages deleted';

  @override
  String get adminExportUserData => 'Export data';

  @override
  String get adminEraseUserData => 'Erase personal data';

  @override
  String adminEraseUserDataBody(String name) {
    return 'Permanently erase $name\'s profile: name, department, job title, email, avatar, cover and username. This cannot be undone.';
  }

  @override
  String get adminEraseAlsoMessages =>
      'Also delete every message and file this person sent';

  @override
  String get adminEraseAlsoMessagesHint =>
      'Leave unchecked to keep messages as the team\'s work record (shown as \"Deleted user\").';

  @override
  String get adminEraseConfirm => 'Erase permanently';

  @override
  String get adminEraseDone => 'Personal data erased';

  @override
  String get auditActionUserDataExported => 'User data exported';

  @override
  String get auditActionUserDataErased => 'Personal data erased';

  @override
  String draftImageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String draftFileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String get draftRemoveAll => 'Remove all';

  @override
  String get draftAddImages => 'Add photos';
}
