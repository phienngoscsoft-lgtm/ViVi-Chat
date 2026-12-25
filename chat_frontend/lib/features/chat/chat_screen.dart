import 'dart:async';
import 'dart:collection' show ListBase;
import 'dart:developer' as developer;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'dart:ui';
import 'package:desktop_drop/desktop_drop.dart';

import '../call/call_controller.dart';
import '../call/widgets/call_banner.dart';
import '../../core/layout/responsive.dart';
import '../../core/router.dart';
import '../../core/utils/focus_tracker.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/app_toast.dart';
import '../connection/connection_status_banner.dart';
import '../../data/api_client.dart' show ApiException;
import '../../data/attachment_repository.dart';
import 'package:geolocator/geolocator.dart';

import '../../data/appointment_repository.dart';
import '../../data/note_repository.dart';
import '../../data/models/note.dart';
import '../../data/poll_repository.dart';
import '../../data/conversation_repository.dart';
import '../../data/media_repository.dart';
import '../../data/message_repository.dart';
import '../../data/room_repository.dart';
import '../../data/models/room_settings.dart';
import 'room/room_settings_provider.dart';
import 'media/gallery_media_picker.dart';
import 'media/image_send_preparation.dart';
import 'outbox/message_outbox.dart';
import 'outbox/outbox_message_mapper.dart';
import 'outbox/unsent_message_actions.dart';
import 'state/message_timeline_order.dart';
import '../../data/outbox/outbox_entry.dart';
import 'state/conversations_notifier.dart';
import '../../data/models/message.dart';
import '../../data/my_documents_repository.dart';
import 'my_documents/my_documents_identity.dart';
import 'my_documents/my_documents_intro_card.dart';
import 'my_documents/storage_usage_card.dart';
import 'my_documents/my_documents_tab_bar.dart';
import 'info/storage_screen.dart' show StorageTab;
import 'info/widgets/mobile_storage_panel.dart';
import '../../data/models/room.dart';
import '../../data/typing_repository.dart';
import '../../services/auth_storage.dart';
import '../../services/centrifugo_service.dart';
import 'global_chat_listener.dart';
import '../../services/clipboard_service.dart';
import '../../l10n/app_localizations.dart';
import '../../data/models/user_summary.dart';
import '../../data/models/avatar.dart';
import 'search/chat_search_state.dart';
import 'state/active_peer_state.dart';
import 'state/chat_interactions_state.dart';
import 'state/typing_notifier.dart';
import 'state/presence_text.dart';
import 'state/user_presence_state.dart';
import 'state/chat_background_state.dart';
import 'info/widgets/change_background_dialog.dart';
import '../../data/models/gif_item.dart';
import '../../data/models/sticker.dart';
import 'sticker/sticker_picker_sheet.dart';
import 'sticker/state/recent_sticker_repository.dart';
import 'widgets/chat_header.dart';
import 'widgets/location_fetch_progress_dialog.dart';
import 'widgets/picked_file_loading_dialog.dart';
import '../../services/android_document_picker.dart';
import '../../services/device_files_service.dart' show DeviceFile;
import 'device_file_picker/device_file_picker_flow.dart';
import 'widgets/more_actions_menu.dart';
import 'widgets/send_from_my_documents_sheet.dart';
import 'room/room_state.dart';
import 'info/conversation_info_state.dart';
import 'info/note_editor_dialog.dart';
import 'info/note_view_dialog.dart';
import 'room/widgets/room_join_request_banner.dart';
import 'room/widgets/room_welcome_card.dart';
import 'widgets/date_separator.dart';
import 'widgets/dismiss_keyboard_area.dart';
import 'widgets/system_event_bubble.dart';
import 'media_window/media_viewer_launcher.dart';
import 'media_window/media_viewer_open_request.dart';
import 'media_window/media_viewer_window_host.dart';
import 'widgets/media_viewer.dart';
import 'widgets/message_bubble.dart';
import 'widgets/single_media_box.dart';
import 'composer_disabled_reason.dart';
import 'widgets/composer_draft.dart';
import 'widgets/message_composer.dart';
import 'widgets/message_context_menu.dart';
import 'widgets/message_details_sheet.dart';
import '../profile/peer_profile_dialog.dart';
import '../profile/profile_state.dart';
import '../profile/settings_state.dart';
import 'widgets/appointment_detail_dialog.dart';
import 'widgets/appointment_dialog.dart';
import 'widgets/poll_card.dart';
import 'widgets/poll_context_menu.dart';
import 'widgets/poll_detail_sheet.dart';
import 'widgets/poll_dialog.dart';
import 'widgets/poll_dialog_shell.dart';
import 'contact/share_name_card_modal.dart';
import 'widgets/pin_event_chip.dart';
import 'widgets/appointment_alert_banner.dart';
import 'widgets/pinned_message_banner.dart';
import 'widgets/reaction_picker.dart';
import 'widgets/reaction_users_sheet.dart';
import 'widgets/reply_preview.dart';
import 'widgets/selection_action_bar.dart';
import 'widgets/typing_indicator.dart';
import 'state/conversation_ui_state.dart';
import 'state/message_merge.dart';
import 'text/mention_text.dart';
import 'state/nickname_revision.dart';
import 'chat_item.dart';
import 'message_cluster.dart';
import 'room/room_role_label.dart';
import 'message_album.dart';
import 'message_retention_window.dart';
import 'widgets/bubble_anchor.dart';
import 'widgets/message_album_grid.dart';
import 'widgets/room_members_strip.dart';
import 'widgets/empty_chat_state.dart';
import 'widgets/scroll_to_bottom_fab.dart';
import 'widgets/unread_divider.dart';
import '../../core/errors/user_facing_error.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final String peerId;

  /// Tên hiển thị peer — truyền qua router extra khi mở từ list. Khi vào
  /// trực tiếp bằng URL có thể null → fallback hiển thị peerId.
  final String? peerDisplayName;

  /// Avatar peer mà danh sách hội thoại đã hiển thị — truyền sẵn để header hiện
  /// avatar ngay frame đầu (ảnh đã cache), không phải chờ resolve async.
  final Avatar? initialAvatar;

  const ChatScreen({
    super.key,
    required this.peerId,
    this.peerDisplayName,
    this.initialAvatar,
  });

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver {
  /// Khoảng thời gian tối đa giữa 2 tin để gom vào cùng một "cụm" (cluster).
  /// Trong cùng cụm, chỉ tin cuối hiển thị avatar peer.
  static const Duration _clusterGap = Duration(minutes: 3);

  /// Debounce phía client cho typing. Khớp với rate-limit server 2s
  /// (research.md R3) — chỉ phát ra 1 publish trong cửa sổ này.
  static const Duration _typingDebounce = Duration(seconds: 2);

  final _RevisionedList<ChatMessage> _messages = _RevisionedList();
  final Set<String> _seenIds = {};
  final _RevisionedList<PinEventEntry> _pinEvents = _RevisionedList();
  final Set<String> _seenPinEventIds = {};

  // Cache của _buildItems — chỉ tính lại khi _messages/_pinEvents/hiddenIds/
  // _myId thực sự đổi. Tránh quét O(N) toàn bộ tin nhắn ở MỌI lần build
  // (presence, typing, search state... đều kích build).
  List<ChatItem>? _itemsCache;
  int _itemsCacheMessagesRevision = -1;
  int _itemsCachePinEventsRevision = -1;
  Set<String>? _itemsCacheHiddenIds;
  String? _itemsCacheMyId;
  String? _itemsCacheUnreadAnchorId;
  final _scroll = ScrollController();
  String? _myId;
  late String _channel;
  late String _typingChannel;
  StreamSubscription<ChatEvent>? _msgSub;
  StreamSubscription<ChatEvent>? _typingSub;
  StreamSubscription<CentrifugoState>? _stateSub;
  DateTime? _lastTypingEmitAt;
  CentrifugoState _connState = CentrifugoState.disconnected;

  /// Số tin xin trong một lượt "nhảy tới tin" — khớp trần cửa sổ của server
  /// (MessageHistoryWindow.JUMP_WINDOW_MAX). Xin nhiều hơn cũng bị server cắt.
  static const int _jumpWindowLimit = 500;

  /// Trần số bước "bò" khi truy tìm vị trí một tin chưa được dựng. Mỗi bước tốn
  /// một frame và đi 0.8 viewport, nên 80 bước đủ quét hết cửa sổ 500 tin mà vẫn
  /// chặn được vòng lặp chạy mãi nếu layout không hội tụ.
  static const int _maxScrollHuntSteps = 80;

  bool _historyLoaded = false;

  /// Lượt tải lịch sử từ server lúc mở hội thoại đã xong (thành công hay lỗi).
  /// Khác [_historyLoaded] — cờ đó bật ngay khi có cache để vẽ tức thì.
  bool _initialHistoryFetched = false;

  /// Lần gần nhất tự nạp bù tin mới nhất — xem [_catchUpLatestMessages].
  DateTime? _lastCatchUpAt;

  /// Khoảng tối thiểu giữa hai lần tự nạp bù. Desktop focus/blur liên tục khi
  /// người dùng chuyển cửa sổ; không giãn cách thì mỗi lần là một request.
  static const Duration _catchUpMinInterval = Duration(seconds: 10);

  bool _pinnedListExpanded = false;
  bool _isDraggingFile = false;
  bool _isPickingFile = false;

  /// Navigator đang giữ hộp thoại chờ tệp — giữ lại để vẫn đóng được khi màn
  /// chat đã bị gỡ trong lúc tệp còn sao chép.
  NavigatorState? _pickedFileLoadingNavigator;
  StreamSubscription<OutboxDelivery>? _outboxDeliverySub;

  /// Mỗi hội thoại một khung soạn riêng. Ở bố cục rộng, đổi hội thoại không
  /// dựng lại màn chat (chỉ `didUpdateWidget`), nên khoá này phải được thay ở
  /// đó — giữ nguyên thì chữ và tệp đang soạn cho người này đi theo sang người
  /// khác.
  var _composerKey = GlobalKey<MessageComposerState>();

  /// Nháp của các hội thoại đã rời đi, trả lại khi người dùng quay về.
  final _composerDrafts = ComposerDraftStore();
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();

  final Map<String, ({String messageId, int ts})> _membersReadPositions = {};
  String? _myLastSeenId;
  int? _myLastSeenTs;
  String? _tempMaxSeenId;
  int? _tempMaxSeenTs;
  Timer? _seenDebounceTimer;

  /// Lịch sử tin nhắn cũ hơn
  String? _nextBefore;
  bool _hasMore = false;
  bool _loadingMore = false;
  Future<void>? _loadingHistoryFuture;

  /// Map lưu trữ GlobalKey cho mỗi MessageBubble để cuộn chính xác
  final Map<String, GlobalKey> _messageKeys = {};

  /// Feature 018 — Tin nhắn đang được highlight tạm thời (search-jump).
  /// Bật bởi `_applyHighlight`, tự tắt sau ~2s qua `_highlightClearTimer`.
  String? _highlightedId;
  Timer? _highlightClearTimer;
  String? _pendingHighlightId;

  /// Mã của lượt "nhảy tới tin" hiện hành. Mỗi lần bấm nhảy mới, bấm "Huỷ" hay
  /// đổi hội thoại đều tăng số này ([_supersedeJumps]); lượt cũ thấy mã đã đổi
  /// thì tự dừng im lặng. Lần bấm sau cùng thắng — không để hai vòng cuộn giành
  /// nhau rồi lượt thua báo "Chưa cuộn tới được tin nhắn".
  int _jumpGeneration = 0;

  /// Số vòng "bò" cuộn đang chạy. Đếm thay vì dùng cờ: lượt bị thay thế thoát
  /// ở frame kế, nếu nó tắt cờ thì lượt mới đang chạy mất luôn trạng thái.
  int _activeScrollHunts = 0;
  bool get _isScrollingToMessage => _activeScrollHunts > 0;

  /// Lượt nhảy đang tải lịch sử để tới tin (mở từ Tin nhắn quan trọng / tìm
  /// kiếm). Có giá trị thì bật lớp phủ "đang mở tin nhắn" — thao tác này có thể
  /// tốn vài giây khi tin nằm rất sâu, im lặng thì người dùng tưởng app treo.
  int? _fetchingJumpGeneration;
  bool get _jumpingToMessage => _fetchingJumpGeneration != null;

  /// Viber: khi cuộn, ngày của phần tin ở mép trên khung hiện nổi ở đầu
  /// khung; ẩn 0,5 giây sau khi ngừng cuộn.
  final DateSeparatorRegistry _dateSeparators = DateSeparatorRegistry();
  List<String> _dateLabelsInOrder = const [];
  String? _floatingDateLabel;
  bool _floatingDateVisible = false;
  Timer? _floatingDateHideTimer;
  static const Duration _floatingDateHideDelay = Duration(milliseconds: 500);

  /// Cuộn nhanh về tin nhắn mới nhất
  bool _showScrollToBottom = false;
  int _unreadCountSinceScroll = 0;

  /// Số tin chưa đọc lúc MỞ hội thoại — chụp lại NGAY đầu `_bootstrap` trước khi
  /// `markRead` xoá badge về 0. Dùng để định vị tin chưa đọc đầu tiên + vẽ vạch
  /// ngăn. 0 khi hội thoại đã đọc hết → mở ra ở đáy như bình thường.
  int _pendingUnreadCount = 0;

  /// Id của tin chưa đọc ĐẦU TIÊN (biên read/unread). Vạch ngăn "Tin nhắn chưa
  /// đọc" chèn ngay trên tin này và list cuộn tới đây khi mở. Null = không có
  /// tin chưa đọc hoặc đã cuộn xong không cần đánh dấu.
  String? _firstUnreadAnchorId;

  /// Đảm bảo chỉ cuộn-tới-tin-chưa-đọc MỘT lần cho mỗi lần mở hội thoại (không
  /// lặp lại khi load thêm lịch sử hoặc có tin mới tới).
  bool _didInitialUnreadScroll = false;

  /// Chỉ cho phép tự-ẩn vạch ngăn sau khi người dùng ĐÃ tự cuộn (kéo tay), tránh
  /// vạch nhấp nháy rồi mất ngay khi cú cuộn-tới-tin-chưa-đọc ban đầu (lập trình)
  /// vô tình dừng gần đáy với số tin chưa đọc ít.
  bool _unreadDividerArmed = false;

  /// Feature 014 — peerId có prefix "c_" → đây là conversationId của ROOM.
  /// User prefix là "u_" → DM (peer là user khác).
  /// Branch logic ở các điểm: channel, history endpoint, send endpoint, header.
  ///
  /// Feature 030 — Kho cá nhân cũng mang id "c_…" nên KHÔNG phân biệt được bằng
  /// tiền tố; phải loại nó ra ở đây, nếu không mọi lời gọi sẽ đi vào endpoint
  /// của nhóm và nhận 403.
  bool get _isRoom => widget.peerId.startsWith('c_') && !_isSelfStore;

  /// Feature 029 — Cấu hình quyền của nhóm đang mở. DM và kho cá nhân không có
  /// cấu hình nên dùng bộ mặc định (mọi thứ đều cho phép).
  RoomSettings get _roomSettings => _isRoom
      ? ref.watch(roomSettingsProvider(widget.peerId))
      : RoomSettings.defaults;

  /// Quản trị viên không bị các cờ chi phối (FR-008).
  bool get _amIRoomAdmin =>
      _myId != null && (_roomMembers[_myId]?.isAdmin ?? false);

  /// True khi một quyền của nhóm đang mở với chính người dùng này.
  bool _mayUse(bool flag) => !_isRoom || _amIRoomAdmin || flag;

  /// Feature 029 — Nhãn vai trò cho tin nhắn nhóm: "Trưởng nhóm" cho người lập
  /// nhóm, "Phó nhóm" cho quản trị viên còn lại. Null khi cờ tắt, khi người gửi
  /// là thành viên thường, hoặc khi đây là hội thoại 1-1.
  RoomSenderBadge? _senderBadge(ChatMessage message) {
    if (!_isRoom) return null;
    return roomSenderBadgeFor(
      senderId: message.from,
      currentRole: _roomMembers[message.from]?.role,
      roleWhenSent: message.senderRole,
      membersLoaded: _roomMembers.isNotEmpty,
      ownerId: _roomCreatedBy,
      highlightAdminMessages: _roomSettings.highlightAdminMessages,
    );
  }

  /// Tên vẽ trên bong bóng tin nhắn nhóm của người khác.
  ///
  /// Thành viên hiện tại lấy tên mới nhất từ danh sách thành viên; người đã rời
  /// nhóm rơi về `senderName` mà server đính kèm tin nhắn — nếu không thì bong
  /// bóng hiện userId thô kiểu `u_01M0M55Q…`.
  String? _senderHeaderNameOf(ChatMessage message, {required bool isMe}) {
    if (!_isRoom || isMe) return null;
    return _roomMembers[message.from]?.displayName ??
        message.senderName ??
        message.from;
  }

  /// Ảnh đại diện vẽ cạnh bong bóng, cùng quy tắc với [_senderHeaderNameOf].
  Avatar? _senderAvatarOf(
    ChatMessage message, {
    required bool isMe,
    Avatar? dmAvatar,
  }) {
    if (isMe) return null;
    if (!_isRoom) return dmAvatar ?? _peerAvatar;
    return _roomMembers[message.from]?.avatar ?? message.senderAvatar;
  }

  /// Feature 030 — Hội thoại đang mở là kho cá nhân "My Documents".
  ///
  /// Xác định bằng `type` trong danh sách hội thoại — KHÔNG đọc
  /// `myDocumentsStoreIdProvider` ở đây: provider đó khởi tạo kho ở lần đọc đầu
  /// tiên, nên mở một hội thoại bất kỳ sẽ vô tình tạo kho cho cả những người
  /// chưa từng dùng tính năng. Mọi lối vào kho đều làm mới danh sách trước khi
  /// điều hướng, nên tới đây dữ liệu đã sẵn sàng.
  bool get _isSelfStore {
    if (!widget.peerId.startsWith('c_')) return false;
    final conversations =
        _container.read(conversationsProvider).valueOrNull ?? const [];
    return conversations.any(
      (c) => c.isSelf && c.conversationId == widget.peerId,
    );
  }

  /// Feature 030 — Nhánh nội dung đang xem trong kho cá nhân.
  ///
  /// [MyDocumentsTab.all] là dòng thời gian bình thường; bốn giá trị còn lại
  /// thay dòng thời gian bằng lưới nội dung theo loại, ngay trong màn này.
  MyDocumentsTab _selfStoreTab = MyDocumentsTab.all;

  /// Loại nội dung đang chiếm chỗ dòng thời gian, hoặc null khi đang xem
  /// "Tất cả" — cũng là null ở mọi hội thoại không phải kho và trên desktop
  /// (desktop vào các mục này qua panel thông tin bên phải).
  StorageTab? get _selfStoreSection {
    if (!_isSelfStore) return null;
    return switch (_selfStoreTab) {
      MyDocumentsTab.all => null,
      MyDocumentsTab.media => StorageTab.media,
      MyDocumentsTab.files => StorageTab.files,
      MyDocumentsTab.links => StorageTab.links,
      MyDocumentsTab.texts => StorageTab.texts,
    };
  }

  /// Feature 014 — Tên hiển thị resolve cho ROOM (load async từ /api/rooms/{id}).
  /// Null khi DM hoặc khi room name chưa load xong → fallback peerDisplayName.
  String? _roomName;
  int _roomMemberCount = 0;
  Avatar? _roomAvatar;
  Avatar? _peerAvatar;
  String? _peerDisplayName;

  /// DM: `false` khi tài khoản đối phương đã bị quản trị viên khoá — server từ
  /// chối mọi tin nhắn mới gửi tới họ, nên khung soạn tin phải khoá theo và nói
  /// rõ lý do thay vì để người dùng gõ xong mới báo lỗi.
  bool _peerActive = true;

  /// Feature 014 — Map userId → RoomMember cho ROOM, dùng để lấy cả ảnh đại diện
  /// và tên hiển thị của sender ở đầu cụm.
  final Map<String, RoomMember> _roomMembers = {};

  /// Cùng dữ liệu với [_roomMembers] nhưng ở dạng danh sách, để mỗi bong bóng
  /// dịch được `<@userId>` trong nội dung thành tên người. Giữ sẵn thay vì gọi
  /// `.values.toList()` trong itemBuilder — chỗ đó chạy lại cho từng tin nhắn.
  List<RoomMember> _roomMemberList = const [];

  /// Feature 029 — userId của trưởng nhóm (người lập nhóm). Dùng để phân biệt
  /// nhãn "Trưởng nhóm" với "Phó nhóm"; cả hai đều mang vai trò `admin`.
  ///
  /// Nguồn là [roomInfoProvider] (`GET /api/rooms/{id}`) — KHÔNG phải
  /// `/api/chat/dm/{peerId}/info`: endpoint đó tra `peerId` trong bảng users
  /// nên với một roomId nó trả 404, và nhãn vai trò sẽ không bao giờ hiện.
  String? _roomCreatedBy;

  late ProviderContainer _container;

  bool get _isStateActive {
    return mounted;
  }

  /// Như [_isStateActive] nhưng còn kiểm tra `widget.peerId` chưa đổi kể từ
  /// lúc request async bắt đầu (chụp lại `requestPeerId`). Ở wide-layout đổi
  /// hội thoại không remount `ChatScreen` (chỉ `didUpdateWidget`), nên nếu
  /// response của hội thoại A về SAU khi đã chuyển sang B, `mounted` vẫn true
  /// và có thể ghi đè state đang hiển thị cho B bằng dữ liệu của A.
  bool _isStateActiveFor(String requestPeerId) {
    return mounted && widget.peerId == requestPeerId;
  }

  /// Peer mà State này đã đẩy lên [activePeerStateProvider] gần nhất.
  ActivePeer? _publishedActivePeer;

  void _publishActivePeer(ActivePeer peer) {
    _publishedActivePeer = peer;
    _container.read(activePeerStateProvider.notifier).state = peer;
  }

  /// Màn chat còn mở thì cột thông tin phải luôn có peer. Provider có thể bị
  /// đưa về `null` sau lưng màn này (dispose trễ của một ChatScreen cũ, provider
  /// dựng lại theo phiên) — đặt lại ngay thay vì để nút "Thông tin hội thoại"
  /// chết tới khi người dùng đổi hội thoại.
  void _restoreActivePeerIfCleared(ActivePeer? previous, ActivePeer? next) {
    final published = _publishedActivePeer;
    if (next != null || published == null) return;
    Future.microtask(() {
      if (!_isStateActiveFor(published.peerId)) return;
      if (_container.read(activePeerStateProvider) != null) return;
      _publishActivePeer(published);
    });
  }

  @override
  void initState() {
    super.initState();
    // Avatar (và tên) do danh sách truyền sẵn → header hiện tức thì frame đầu.
    _peerAvatar = widget.initialAvatar;
    _container = ProviderScope.containerOf(context, listen: false);
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _outboxDeliverySub = _container
        .read(messageOutboxProvider.notifier)
        .deliveries
        .listen(_onOutboxDelivered);
    _bootstrap();
    // Feature 018 — Kiểm tra highlight ban đầu nếu có (khi click từ Bookmarks)
    _consumeHighlightRequestAfterFrame();
  }

  /// Nhận yêu cầu "nhảy tới tin" đang treo ở [highlightedMessageIdProvider] nếu
  /// nó nhắm đúng hội thoại này.
  ///
  /// Phải gọi cả ở `initState` LẪN `didUpdateWidget`: ở wide layout, chọn một
  /// tin đã đánh dấu của hội thoại khác không remount ChatScreen — `ref.listen`
  /// đã bắn khi `widget.peerId` vẫn là hội thoại cũ nên bỏ qua yêu cầu, và State
  /// cũ được tái dùng nên `initState` không chạy lại. Không đọc lại ở đây thì
  /// màn chat mở đúng người nhưng đứng ở tin mới nhất.
  void _consumeHighlightRequestAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isStateActive) return;
      final request = _container.read(highlightedMessageIdProvider);
      if (request == null || request.peerId != widget.peerId) return;
      _applyHighlight(request.messageId);
    });
  }

  @override
  void dispose() {
    _floatingDateHideTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _openPollDetail.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _msgSub?.cancel();
    _typingSub?.cancel();
    _stateSub?.cancel();
    _outboxDeliverySub?.cancel();
    _highlightClearTimer?.cancel();
    _seenDebounceTimer?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    // Feature 013 — Clear active peer khi rời ChatScreen (cột InfoPanel ẩn).
    // Chỉ xoá khi giá trị vẫn là của chính State này: nếu ChatScreen bị dựng
    // lại, State mới đã set peer TRƯỚC khi microtask này chạy — xoá bừa sẽ làm
    // nút "Thông tin hội thoại" bấm không ra gì cho tới khi đổi hội thoại.
    final container = _container;
    final published = _publishedActivePeer;
    Future.microtask(() {
      try {
        final notifier = container.read(activePeerStateProvider.notifier);
        if (identical(notifier.state, published)) notifier.state = null;
      } catch (_) {
        // Bỏ qua nếu provider hoặc container đã bị dispose trước đó
      }
    });
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(conversationUiProvider.notifier).markRead(widget.peerId);
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_isScrollingToMessage) return;
    // Với ListView reverse=true, cuộn lên làm pixels tiến gần maxScrollExtent.
    final triggerOffset = _scroll.position.maxScrollExtent - 200;
    if (_scroll.position.pixels >= triggerOffset) {
      _loadMoreHistory();
    }

    _updateFloatingDate();

    // Viber: hiện nút khi đã cuộn lên quá 100px khỏi tin mới nhất.
    final showButton = _scroll.position.pixels > 100;
    if (showButton != _showScrollToBottom) {
      setState(() {
        _showScrollToBottom = showButton;
        if (!showButton) {
          _unreadCountSinceScroll = 0;
        }
      });
    }

    // Tự ẩn vạch ngăn "tin chưa đọc" khi người dùng đã tự cuộn xuống tới đáy
    // (đọc hết phần chưa đọc). Chỉ ẩn sau khi có thao tác cuộn tay để tránh vạch
    // biến mất ngay lúc mở.
    if (_firstUnreadAnchorId != null) {
      if (_scroll.position.userScrollDirection != ScrollDirection.idle) {
        _unreadDividerArmed = true;
      }
      if (_unreadDividerArmed && _scroll.position.pixels <= 40) {
        setState(() {
          _firstUnreadAnchorId = null;
          _unreadDividerArmed = false;
        });
      }
    }

    _trimOldMessagesIfAtBottom();
  }

  /// Nhả bớt phần lịch sử cũ đã nạp khi người dùng đã quay về đáy.
  ///
  /// Giữ nguyên phân trang: `_nextBefore` lùi về tin cũ nhất còn lại và
  /// `_hasMore` bật lại, nên cuộn lên vẫn nạp tiếp đúng chỗ vừa cắt.
  void _trimOldMessagesIfAtBottom() {
    if (!_scroll.hasClients) return;
    final removeCount = planMessageTrimCount(
      loadedCount: _messages.length,
      isAtBottom: _scroll.position.pixels <= kMessageTrimBottomThreshold,
      // Cắt lúc đang giữ mốc sẽ làm mốc biến mất giữa chừng: vạch "tin chưa
      // đọc", tin đang được highlight, hoặc cú nhảy tới tin đang chạy dở.
      hasPendingAnchor:
          _firstUnreadAnchorId != null ||
          _highlightedId != null ||
          _pendingHighlightId != null ||
          _isScrollingToMessage ||
          _jumpingToMessage,
    );
    if (removeCount == 0) return;

    setState(() {
      for (int i = 0; i < removeCount; i++) {
        final dropped = _messages[i];
        _seenIds.remove(dropped.id);
        // GlobalKey neo Element của bong bóng — không gỡ thì phần cây widget
        // vừa cắt vẫn bị giữ lại.
        _messageKeys.remove(dropped.id);
      }
      _messages.removeFirst(removeCount);

      // Pin event là các mốc trên cùng dòng thời gian; bỏ những mốc nằm trước
      // tin cũ nhất còn lại, nếu không chúng trôi lên đầu list thành chip mồ côi.
      final oldestKeptTs = _messages.first.ts;
      final orphanPins = _pinEvents
          .where((e) => e.ts < oldestKeptTs)
          .map((e) => e.id)
          .toSet();
      if (orphanPins.isNotEmpty) {
        _seenPinEventIds.removeAll(orphanPins);
        _pinEvents.removeWhere((e) => orphanPins.contains(e.id));
      }

      _nextBefore = _messages.first.id;
      _hasMore = true;
    });
  }

  /// Nạp lại trang tin mới nhất và gộp vào danh sách đang hiển thị. Dùng khi
  /// một tin vừa được hoàn tác "xoá ở phía tôi": nó có thể không còn trong
  /// `_messages` (vd thao tác đến từ thiết bị khác) nên phải lấy lại từ server.
  Future<void> _reloadHistoryHead() async {
    final requestPeerId = widget.peerId;
    if (!_isStateActiveFor(requestPeerId)) return;
    try {
      // Feature 030 — Kho cá nhân có đường đọc riêng; nó mang id "c_…" nên nếu
      // không tách ở đây sẽ rơi vào endpoint của nhóm và nhận 403.
      if (_isSelfStore) {
        final items = await _container
            .read(myDocumentsRepositoryProvider)
            .fetchHistory(limit: 50);
        if (!_isStateActiveFor(requestPeerId)) return;
        setState(() {
          _mergePreservingOptimistic(items);
          _messages.sort(compareTimelineOrder);
        });
      } else if (_isRoom) {
        final roomRepo = _container.read(roomRepositoryProvider);
        final items = await roomRepo.listRoomMessages(requestPeerId, limit: 50);
        if (!_isStateActiveFor(requestPeerId)) return;
        setState(() {
          _mergePreservingOptimistic(items);
          _messages.sort(compareTimelineOrder);
        });
      } else {
        final messageRepo = _container.read(messageRepositoryProvider);
        final page = await messageRepo.historyDm(requestPeerId, limit: 50);
        if (!_isStateActiveFor(requestPeerId)) return;
        setState(() {
          _mergePreservingOptimistic(page.items);
          _messages.sort(compareTimelineOrder);
        });
      }
    } catch (e) {
      // Hoàn tác đã thành công ở server; hụt một nhịp nạp lại không đáng báo
      // lỗi — lần mở lại màn chat sẽ có đủ tin.
      debugPrint('Reload history head after undo failed: $e');
    }
  }

  Future<void> _loadMoreHistory() async {
    if (!_isStateActive) return;
    if (_loadingHistoryFuture != null) {
      await _loadingHistoryFuture;
      return;
    }
    if (!_hasMore) return;

    final completer = Completer<void>();
    _loadingHistoryFuture = completer.future;
    setState(() {
      _loadingMore = true;
    });

    try {
      final messageRepo = _container.read(messageRepositoryProvider);
      final roomRepo = _container.read(roomRepositoryProvider);
      if (_isSelfStore) {
        final items = await _container
            .read(myDocumentsRepositoryProvider)
            .fetchHistory(before: _nextBefore, limit: 50);
        if (!_isStateActive) return;
        setState(() {
          _mergePreservingOptimistic(items);
          _messages.sort(compareTimelineOrder);
          // Kho trả tin mới → cũ: tin cuối trang mới là mốc xin trang cũ hơn.
          _nextBefore = items.isEmpty ? null : items.last.id;
          _hasMore = items.length >= 50;
        });
        _container
            .read(chatInteractionsProvider(_channel).notifier)
            .hydrateBookmarks(items);
      } else if (_isRoom) {
        // Mốc cũ nhất đang hiển thị — chốt TRƯỚC khi merge trang mới để làm
        // cận trên cho cửa sổ lấy dấu vết ghim.
        final oldestLoadedTs = _messages.isEmpty ? null : _messages.first.ts;
        final items = await roomRepo.listRoomMessages(
          widget.peerId,
          before: _nextBefore,
          limit: 50,
        );
        if (!_isStateActive) return;

        // Feature 025 (FR-014) — Lấy dấu vết ghim đúng khoảng thời gian của
        // trang vừa tải, để chip pin/unpin cũ hiện đúng chỗ trên dòng thời gian.
        List<PinEventEntry> olderPinEvents = const [];
        if (items.isNotEmpty) {
          try {
            final pins = await roomRepo.listPinsRoom(
              widget.peerId,
              from: items.last.ts,
              before: oldestLoadedTs,
            );
            olderPinEvents = pins.events;
          } catch (e) {
            // Thiếu chip dấu vết không đáng để hỏng cả thao tác tải thêm tin.
            debugPrint('Load room pin events failed: $e');
          }
          if (!_isStateActive) return;
        }

        setState(() {
          for (final m in items) {
            if (_seenIds.add(m.id)) _messages.add(m);
          }
          _messages.sort(compareTimelineOrder);
          for (final ev in olderPinEvents) {
            if (_seenPinEventIds.add(ev.id)) _pinEvents.add(ev);
          }
          _pinEvents.sort((a, b) => a.ts.compareTo(b.ts));
          _nextBefore = items.isEmpty ? null : items.last.id;
          _hasMore = items.length >= 50;
        });
        final notifier = _container.read(
          chatInteractionsProvider(_channel).notifier,
        );
        notifier.hydrateReactions(items);
        notifier.hydrateBookmarks(items);
      } else {
        final page = await messageRepo.historyDm(
          widget.peerId,
          before: _nextBefore,
          limit: 50,
        );
        if (!_isStateActive) return;
        setState(() {
          for (final m in page.items) {
            if (_seenIds.add(m.id)) _messages.add(m);
          }
          _messages.sort(compareTimelineOrder);
          for (final ev in page.pinEvents) {
            if (_seenPinEventIds.add(ev.id)) _pinEvents.add(ev);
          }
          _pinEvents.sort((a, b) => a.ts.compareTo(b.ts));
          _nextBefore = page.nextBefore;
          _hasMore = page.hasMore;
        });
        final notifier = _container.read(
          chatInteractionsProvider(_channel).notifier,
        );
        notifier.hydrateReactions(page.items);
        notifier.hydrateBookmarks(page.items);
      }
    } catch (e) {
      if (_isStateActive) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errLoadMoreHistory(friendlyErrorMessage(e)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _loadingMore = false;
        });
      }
      _loadingHistoryFuture = null;
      completer.complete();
    }
  }

  /// Nạp lịch sử tới khi tin [messageId] có mặt trong `_messages`.
  ///
  /// Bước 1 — MỘT request `until`: server trả liền mạch từ tin mốc tới tin mới
  /// nhất, đủ cho gần như mọi lần nhảy. Bước 2 chỉ chạy khi tin nằm ngoài trần
  /// cửa sổ của server: lùi tiếp từng trang như cũ, người dùng huỷ được.
  ///
  /// Ném [ApiException] 404 khi tin mốc không còn tồn tại — caller phân biệt
  /// "tin đã bị xoá" với "tin quá cũ" nhờ đó.
  Future<bool> _fetchUntilFound(String messageId, int generation) async {
    final window = await _fetchWindowUntil(messageId, generation);
    if (window.found || !_isStateActive || !_isCurrentJump(generation)) {
      return window.found;
    }

    // Cửa sổ chưa chạm trần ⇒ server đã trả trọn khoảng từ tin mốc tới hiện tại
    // mà tin vẫn không có mặt: tin không khả dụng với người này (đã "xoá ở phía
    // tôi" — mục ghim vẫn hiện với mọi thành viên, xem 025/FR-010a). Lùi thêm
    // trang chỉ tốn hàng chục request rồi cũng báo không tìm thấy.
    if (!window.reachedLimit) return false;

    int attempts = 0;
    while (!_messages.any((m) => m.id == messageId) &&
        _hasMore &&
        _isCurrentJump(generation) &&
        attempts < 100) {
      if (!_isStateActive) return false;
      attempts++;
      await _loadMoreHistory();
    }
    return _messages.any((m) => m.id == messageId);
  }

  /// Tải cửa sổ lịch sử từ tin [messageId] tới tin mới nhất trong một request.
  ///
  /// `reachedLimit` = cửa sổ trả về chạm trần [_jumpWindowLimit], tức phần cũ
  /// nhất (có thể chứa tin mốc) đã bị server cắt bớt.
  Future<({bool found, bool reachedLimit})> _fetchWindowUntil(
    String messageId,
    int generation,
  ) async {
    // Lượt đã bị thay thế (bấm nhảy khác, huỷ, đổi hội thoại) thì bỏ cửa sổ
    // vừa về: nó có thể là lịch sử của hội thoại trước, gộp vào là lẫn tin.
    bool isStale() => !_isStateActive || !_isCurrentJump(generation);
    int windowSize;
    if (_isSelfStore) {
      final items = await _container
          .read(myDocumentsRepositoryProvider)
          .fetchHistory(until: messageId, limit: _jumpWindowLimit);
      if (isStale()) return (found: false, reachedLimit: false);
      windowSize = items.length;
      _mergeJumpWindow(
        items,
        const [],
        hasMore: items.length >= _jumpWindowLimit,
      );
    } else if (_isRoom) {
      final roomRepo = _container.read(roomRepositoryProvider);
      final items = await roomRepo.listRoomMessages(
        widget.peerId,
        until: messageId,
        limit: _jumpWindowLimit,
      );
      if (isStale()) return (found: false, reachedLimit: false);
      windowSize = items.length;
      _mergeJumpWindow(items, const [], hasMore: true);
    } else {
      final messageRepo = _container.read(messageRepositoryProvider);
      final page = await messageRepo.historyDm(
        widget.peerId,
        until: messageId,
        limit: _jumpWindowLimit,
      );
      if (isStale()) return (found: false, reachedLimit: false);
      windowSize = page.items.length;
      _mergeJumpWindow(page.items, page.pinEvents, hasMore: page.hasMore);
    }
    return (
      found: _messages.any((m) => m.id == messageId),
      reachedLimit: windowSize >= _jumpWindowLimit,
    );
  }

  /// Gộp cửa sổ vừa tải vào lịch sử đang hiển thị. Cursor phân trang phải lùi
  /// theo tin cũ nhất đang giữ, nếu không lần "tải thêm" kế tiếp sẽ nạp lại
  /// đúng những tin vừa có.
  void _mergeJumpWindow(
    List<ChatMessage> items,
    List<PinEventEntry> pinEvents, {
    required bool hasMore,
  }) {
    setState(() {
      for (final m in items) {
        if (_seenIds.add(m.id)) _messages.add(m);
      }
      _messages.sort(compareTimelineOrder);
      for (final ev in pinEvents) {
        if (_seenPinEventIds.add(ev.id)) _pinEvents.add(ev);
      }
      _pinEvents.sort((a, b) => a.ts.compareTo(b.ts));
      _nextBefore = _messages.isEmpty ? null : _messages.first.id;
      _hasMore = hasMore;
    });
    final notifier = _container.read(
      chatInteractionsProvider(_channel).notifier,
    );
    notifier.hydrateReactions(items);
    notifier.hydrateBookmarks(items);
  }

  /// Feature 018 — Khi user click 1 kết quả tìm kiếm hoặc một tin đã đánh dấu,
  /// [highlightedMessageIdProvider] được set → ChatScreen subscribe và:
  /// 1. Tìm tin trong `_messages` đã load.
  /// 2. Chưa có → nạp lịch sử tới tin đó ([_fetchUntilFound]) kèm lớp phủ tiến
  ///    trình cho phép huỷ.
  /// 3. Có: scroll tới (qua `_scrollToMessage` helper hiện có) + bật
  ///    `_highlightedId` để bubble render border vàng trong 2s.
  /// 4. Clear provider sau khi áp dụng để lần click sau cùng id vẫn trigger.
  void _applyHighlight(String? messageId) async {
    if (messageId == null) return;
    final generation = _beginUserJump();

    // Clear provider ngay để tránh re-trigger khi widget rebuild.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isStateActive) {
        _container.read(highlightedMessageIdProvider.notifier).state = null;
      }
    });

    if (!_historyLoaded) {
      _pendingHighlightId = messageId;
      return;
    }

    if (!_messages.any((m) => m.id == messageId)) {
      final found = await _jumpToMessageInHistory(messageId, generation);
      if (!found) return;
    }

    if (!_isStateActive || !_isCurrentJump(generation)) return;

    // Build items hiện hành để derive index → scroll. Reuse _buildItems sau
    // 1 frame để chắc state mới nhất.
    final l10n = AppLocalizations.of(context)!;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_isStateActive || !_isCurrentJump(generation)) return;
      final interactions = _container.read(chatInteractionsProvider(_channel));
      final items = _buildItems(interactions.locallyDeletedIds);
      final reached = await _ensureMessageVisible(
        items,
        messageId,
        generation: generation,
      );
      // Đã có lần bấm mới hơn: lượt này thua là đúng ý người dùng, không báo.
      if (!_isStateActive || !_isCurrentJump(generation)) return;
      // Phủ dải sáng SAU khi tới nơi: tin nằm xa có thể mất vài nhịp cuộn, bật
      // trước thì dải 2 giây tắt mất trước khi người dùng kịp nhìn thấy tin.
      if (reached) {
        _flashHighlight(messageId);
      } else {
        _showInfo(l10n.errJumpToMessage);
      }
    });
  }

  /// Nạp lịch sử để đưa tin [messageId] vào danh sách, kèm lớp phủ tiến trình.
  /// Trả về false khi tin đã bị xoá, quá cũ (hai trường hợp này có thông báo),
  /// hoặc lượt đã bị thay thế bởi lần bấm khác / nút "Huỷ" (im lặng).
  Future<bool> _jumpToMessageInHistory(String messageId, int generation) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _fetchingJumpGeneration = generation);
    try {
      final found = await _fetchUntilFound(messageId, generation);
      if (!_isStateActive || !_isCurrentJump(generation)) return false;
      if (!found) _showInfo(l10n.errMessageNotFound);
      return found;
    } on ApiException catch (e) {
      if (_isStateActive && _isCurrentJump(generation)) {
        _showInfo(
          e.status == 404
              ? l10n.errMessageDeleted
              : l10n.errLoadMoreHistory(friendlyErrorMessage(e)),
        );
      }
      return false;
    } finally {
      // Chỉ tắt lớp phủ của chính lượt này — lượt mới hơn có thể đang tải.
      if (_isStateActive && _fetchingJumpGeneration == generation) {
        setState(() => _fetchingJumpGeneration = null);
      }
    }
  }

  bool _isCurrentJump(int generation) => generation == _jumpGeneration;

  /// Vô hiệu mọi lượt nhảy tới tin đang chạy dở (chúng tự dừng im lặng) và trả
  /// về mã cho lượt mới. Nút "Huỷ" gọi hàm này và bỏ qua mã trả về.
  int _supersedeJumps() {
    _jumpGeneration++;
    if (_fetchingJumpGeneration != null && _isStateActive) {
      setState(() => _fetchingJumpGeneration = null);
    }
    return _jumpGeneration;
  }

  /// Lượt nhảy do người dùng chủ động (đánh dấu, tìm kiếm, trích dẫn, thanh
  /// ghim). Ngoài việc thay lượt cũ, nó tắt luôn cú cuộn tự động tới tin chưa
  /// đọc đầu tiên của lần mở này: cú cuộn đó chờ lịch sử mạng về rồi mới chạy,
  /// có khi rơi đúng lúc đang bò tới tin và kéo khung chat đi chỗ khác.
  int _beginUserJump() {
    _didInitialUnreadScroll = true;
    return _supersedeJumps();
  }

  /// Phủ dải highlight lên hàng của tin trong ~2s rồi tự tắt. Mọi luồng "nhảy
  /// tới một tin" (tìm kiếm, thanh ghim) dùng chung để tín hiệu thị giác giống
  /// nhau — người dùng không phải học hai kiểu phản hồi.
  void _flashHighlight(String messageId) {
    setState(() => _highlightedId = messageId);
    _highlightClearTimer?.cancel();
    _highlightClearTimer = Timer(const Duration(seconds: 2), () {
      if (!_isStateActive) return;
      setState(() => _highlightedId = null);
    });
  }

  /// Feature 014 — Fetch metadata room (name, memberCount) để header hiển thị
  /// "Tên nhóm · N thành viên" thay cho peerId. Best-effort: lỗi → chat vẫn chạy
  /// với fallback tên = peerId (roomId).
  /// Feature 014 — Build danh sách (userId, displayName, avatar) cho
  /// RoomMembersStrip — lấy từ [_roomMembers] đã load (kèm ảnh đại diện).
  /// Sort deterministic theo userId để render ổn định.
  List<({String userId, String displayName, Avatar? avatar})>
  _roomMembersForAvatar() {
    final entries = _roomMembers.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return entries
        .map(
          (e) => (
            userId: e.key,
            displayName: e.value.displayName,
            avatar: e.value.avatar,
          ),
        )
        .toList();
  }

  /// Feature 013 — Gọi GET /api/chat/dm/{peerId}/info để lấy conversationId,
  /// set vào [activePeerStateProvider] để chat_shell có data render
  /// InfoPanel ở cột thứ 4 (wide-layout). Lỗi → không block chat.
  Future<void> _setActivePeer() async {
    final requestPeerId = widget.peerId;
    final conversationRepo = _container.read(conversationRepositoryProvider);
    final mediaRepo = _container.read(mediaRepositoryProvider);

    if (_isSelfStore) {
      final convId = requestPeerId;
      if (!_isStateActiveFor(requestPeerId)) return;
      _publishActivePeer(ActivePeer(peerId: convId, conversationId: convId));
      // Pre-fetch ngầm tệp media/file/link preview của kho cá nhân
      unawaited(() async {
        try {
          await mediaRepo.listConversationMedia(convId, limit: 8);
        } catch (_) {}
      }());
      unawaited(() async {
        try {
          await mediaRepo.listConversationFiles(convId, limit: 5);
        } catch (_) {}
      }());
      unawaited(() async {
        try {
          await mediaRepo.listConversationLinks(convId, limit: 5);
        } catch (_) {}
      }());
      return;
    }

    // 1. Thử lấy từ cache trước để hiển thị tức thì
    try {
      final cached = await conversationRepo.getCachedConversationInfoByPeer(
        requestPeerId,
      );
      if (cached != null && _isStateActiveFor(requestPeerId)) {
        _publishActivePeer(
          ActivePeer(
            peerId: requestPeerId,
            conversationId: cached.conversationId,
          ),
        );
        if (!_isRoom && cached.peer != null) {
          setState(() {
            _peerDisplayName = cached.peer!.displayName;
            _peerAvatar = cached.peer!.avatar;
            _peerActive = cached.peer!.active;
            if (cached.peerLastReadMessageId != null) {
              _membersReadPositions[requestPeerId] = (
                messageId: cached.peerLastReadMessageId!,
                ts: cached.peerLastReadMessageTs ?? 0,
              );
            }
          });
        }
      }
    } catch (_) {}

    // 2. Fetch fresh từ server ngầm để đồng bộ và cập nhật mới nhất
    try {
      final info = await conversationRepo.getConversationInfoByPeer(
        requestPeerId,
      );
      final convId = info.conversationId;
      if (!_isStateActiveFor(requestPeerId)) return;
      _publishActivePeer(
        ActivePeer(peerId: requestPeerId, conversationId: convId),
      );
      if (!_isRoom && info.peer != null) {
        setState(() {
          _peerDisplayName = info.peer!.displayName;
          _peerAvatar = info.peer!.avatar;
          _peerActive = info.peer!.active;
          if (info.peerLastReadMessageId != null) {
            _membersReadPositions[requestPeerId] = (
              messageId: info.peerLastReadMessageId!,
              ts: info.peerLastReadMessageTs ?? 0,
            );
          }
        });
      }
      // Pre-fetch ngầm tệp media/file/link preview của cuộc hội thoại hiện tại
      unawaited(() async {
        try {
          await mediaRepo.listConversationMedia(convId, limit: 8);
        } catch (_) {}
      }());
      unawaited(() async {
        try {
          await mediaRepo.listConversationFiles(convId, limit: 5);
        } catch (_) {}
      }());
      unawaited(() async {
        try {
          await mediaRepo.listConversationLinks(convId, limit: 5);
        } catch (_) {}
      }());
    } catch (_) {
      // Best-effort: panel chỉ ẩn nếu lỗi, không ảnh hưởng phần chat.
    }
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Khi đang ở wide-layout, đổi peer (ví dụ click hội thoại khác trong list)
    // → reset hoàn toàn state và tái khởi tạo subscription.
    if (oldWidget.peerId != widget.peerId) {
      // Lượt nhảy dở của hội thoại cũ phải dừng: cửa sổ lịch sử về muộn sẽ bị
      // gộp nhầm vào hội thoại mới, vòng cuộn thì kéo khung chat mới đi lạc.
      _supersedeJumps();
      _msgSub?.cancel();
      _typingSub?.cancel();
      // Feature 004 (US3) — clear notifier của kênh typing cũ để chỉ báo
      // cuộc trò chuyện trước không "lưu" sang cuộc mới (FR-010).
      _container.invalidate(typingNotifierProvider(_typingChannel));
      _lastTypingEmitAt = null;
      _myLastSeenId = null;
      _myLastSeenTs = null;
      _tempMaxSeenId = null;
      _tempMaxSeenTs = null;
      _seenDebounceTimer?.cancel();
      _membersReadPositions.clear();
      setState(() {
        _messages.clear();
        _seenIds.clear();
        _pinEvents.clear();
        _seenPinEventIds.clear();
        _historyLoaded = false;
        _nextBefore = null;
        _hasMore = false;
        _loadingMore = false;
        _messageKeys.clear();
        _peerDisplayName = null;
        // Mặc định "còn hoạt động" cho tới khi info của peer MỚI về — khoá ô soạn
        // theo trạng thái của người trước là sai và gây hoang mang hơn hẳn.
        _peerActive = true;
        // Đổi peer ở wide layout (không remount): seed lại avatar peer mới từ
        // initialAvatar (danh sách truyền sang) để header hiện ngay, không đọng
        // avatar cũ. Nếu mở không qua danh sách thì null → nạp lại async sau.
        _peerAvatar = widget.initialAvatar;
        _roomAvatar = null;
        _roomName = null;
        _roomMemberCount = 0;
        _showScrollToBottom = false;
        _unreadCountSinceScroll = 0;
        _firstUnreadAnchorId = null;
        _didInitialUnreadScroll = false;
        _unreadDividerArmed = false;
        _pendingUnreadCount = 0;
        // Feature 030 — Tab của kho thuộc về kho: rời sang hội thoại khác mà
        // giữ nguyên "Ảnh" thì quay lại kho sẽ mở nhầm nhánh nội dung.
        _selfStoreTab = MyDocumentsTab.all;
        // Khung soạn của hội thoại cũ bị huỷ (tự cất nháp vào
        // [_composerDrafts]), hội thoại mới nhận khung soạn mới.
        _composerKey = GlobalKey<MessageComposerState>();
      });
      _pendingHighlightId = null;
      final currentQuery =
          _container
              .read(chatSearchProvider(widget.peerId))
              .valueOrNull
              ?.query ??
          '';
      _searchController.text = currentQuery;
      _bootstrap();
      _consumeHighlightRequestAfterFrame();
    }
  }

  /// Số tin chưa đọc lúc MỞ hội thoại này. Ưu tiên ảnh chụp do danh sách ghi
  /// ngay trước markRead ([pendingUnreadSnapshotProvider]) — nguồn đáng tin nhất
  /// vì không bị đua với markRead. Nếu không có ảnh chụp (mở từ deep-link/thông
  /// báo), lùi về override cục bộ rồi summary backend. Tiêu thụ ảnh chụp sau khi
  /// đọc để lần mở sau không dùng lại giá trị cũ.
  int _currentUnreadCount() {
    final chatId = widget.peerId;

    final snapshot = _container.read(pendingUnreadSnapshotProvider);
    final snapped = snapshot[chatId];
    if (snapped != null) {
      Future.microtask(() {
        final next = {..._container.read(pendingUnreadSnapshotProvider)}
          ..remove(chatId);
        _container.read(pendingUnreadSnapshotProvider.notifier).state = next;
      });
      return snapped;
    }

    final override = _container
        .read(conversationUiProvider)
        .unreadOverride[chatId];
    if (override != null) return override;
    final list = _container.read(conversationsProvider).valueOrNull ?? const [];
    for (final c in list) {
      final id = c.chatKey;
      if (id == chatId) return c.unreadCount;
    }
    return 0;
  }

  /// Định vị tin chưa đọc đầu tiên rồi cuộn tới đó + hiện vạch ngăn — chỉ chạy
  /// một lần mỗi lần mở hội thoại, sau khi lịch sử đã nạp. Hội thoại đã đọc hết
  /// (unread = 0) → không làm gì, giữ nguyên vị trí đáy (tin mới nhất).
  void _maybeScrollToFirstUnread() {
    // Mọi cú nhảy người dùng chủ động đều đã tắt cú cuộn này (_beginUserJump).
    if (!_isStateActive || _didInitialUnreadScroll || !_historyLoaded) return;
    final unread = _pendingUnreadCount;
    if (unread <= 0 || _messages.isEmpty) {
      _didInitialUnreadScroll = true;
      return;
    }
    // _messages luôn sort tăng dần theo ts nên `unread` tin cuối là phần chưa
    // đọc; tin đầu của khối đó là biên read/unread. Clamp khi số chưa đọc vượt
    // quá số tin đã nạp (chỉ load 50 gần nhất) → neo về tin cũ nhất đang có.
    final anchorIndex = (_messages.length - unread).clamp(
      0,
      _messages.length - 1,
    );
    final anchorId = _messages[anchorIndex].id;
    _didInitialUnreadScroll = true;
    // Lấy mã lượt ngay bây giờ: người dùng bấm nhảy trong khoảng chờ frame thì
    // lượt của họ mới hơn và cú cuộn này tự bỏ.
    final generation = _supersedeJumps();
    setState(() => _firstUnreadAnchorId = anchorId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isStateActive || !_isCurrentJump(generation)) return;
      final interactions = _container.read(chatInteractionsProvider(_channel));
      final items = _buildItems(interactions.locallyDeletedIds);
      // ListView reverse=true → trục hướng lên: alignment 1.0 = sát ĐỈNH, 0.0 =
      // sát ĐÁY. Đặt ~0.88 để tin chưa đọc đầu tiên gần đỉnh mà vẫn chừa chỗ
      // hiện vạch ngăn phía trên, các tin chưa đọc kế tiếp trải xuống dưới.
      _scrollToMessage(
        items,
        anchorId,
        alignment: 0.88,
        generation: generation,
      );
    });
  }

  /// Đổi hội thoại → đưa panel info về view gốc. Các cờ subview là provider
  /// toàn cục nên nếu không reset, hội thoại mới sẽ mở ngay vào subview của
  /// hội thoại cũ (vd "Kho lưu trữ", hoặc "Quản lý nhóm" khi chuyển nhóm → DM
  /// làm DM mất header đóng panel).
  void _closeInfoPanelSubviews() {
    _container.read(infoPanelViewProvider.notifier).state = InfoPanelView.info;
    _container.read(reminderBoardOpenProvider.notifier).state = false;
    _container.read(conversationBoardOpenProvider.notifier).state = false;
    _container.read(roomManageOpenProvider.notifier).state = false;
    _container.read(roomMembersListOpenProvider.notifier).state = false;
    _container.read(roomLeadersOpenProvider.notifier).state = false;
    _container.read(roomBlockedOpenProvider.notifier).state = false;
    _container.read(roomJoinRequestsOpenProvider.notifier).state = false;
  }

  Future<void> _bootstrap() async {
    // Chụp lại peerId lúc bắt đầu request: ở wide-layout đổi hội thoại không
    // remount ChatScreen (chỉ didUpdateWidget gọi lại _bootstrap trên cùng
    // State), nên nếu bấm rất nhanh, lần gọi cũ có thể trả về SAU lần gọi mới
    // và ghi đè _messages/activePeerStateProvider bằng dữ liệu hội thoại cũ.
    final requestPeerId = widget.peerId;

    // Chụp số tin chưa đọc TRƯỚC khi markRead xoá badge → dùng để cuộn tới tin
    // chưa đọc đầu tiên và vẽ vạch ngăn.
    _pendingUnreadCount = _currentUnreadCount();
    _firstUnreadAnchorId = null;
    _didInitialUnreadScroll = false;
    _unreadDividerArmed = false;
    _container.read(conversationUiProvider.notifier).markRead(requestPeerId);

    // Cập nhật activePeerStateProvider trong microtask để tránh lỗi build-time modification của Riverpod
    Future.microtask(() {
      if (!_isStateActiveFor(requestPeerId)) return;
      _closeInfoPanelSubviews();
      if (_isRoom || _isSelfStore) {
        _publishActivePeer(
          ActivePeer(peerId: requestPeerId, conversationId: requestPeerId),
        );
        _container.read(chatSearchOpenProvider.notifier).state = false;
      } else {
        _publishActivePeer(
          ActivePeer(
            peerId: requestPeerId,
            conversationId:
                '', // Tạm thời để rỗng, _setActivePeer sẽ điền đầy đủ
          ),
        );
      }
    });

    final repo = _container.read(messageRepositoryProvider);

    // Lấy myUserId đồng bộ trước để tối ưu hóa render tức thì
    _myId = _container.read(myUserIdProvider).valueOrNull;
    _myId ??= await _container.read(authStorageProvider).readUserId();
    if (_myId == null) return;
    if (!_isStateActiveFor(requestPeerId)) return;

    // Tải cached messages đồng bộ ngay lập tức để render tức thì 0ms mà không nhấp nháy loading
    final cachedSync = repo.getCachedMessagesSync(requestPeerId);
    if (cachedSync.isNotEmpty) {
      _messages.clear();
      _seenIds.clear();
      for (final m in _confirmedOnly(cachedSync, requestPeerId)) {
        if (_seenIds.add(m.id)) _messages.add(m);
      }
      _applyPendingFromOutbox(_container.read(messageOutboxProvider));
      _messages.sort(compareTimelineOrder);
      _nextBefore = cachedSync.isEmpty ? null : cachedSync.first.id;
      _hasMore = cachedSync.length >= 50;
      _historyLoaded = true;
    }
    if (_isRoom) {
      // Feature 014 — ROOM: kênh message per-conversation + kênh typing riêng
      // trên namespace `typing` (không history) để typing-event không bị
      // recovery-replay như kênh chat:room. conversationId chính là requestPeerId.
      _channel = 'chat:room:$requestPeerId';
      _typingChannel = 'typing:room:$requestPeerId';
    } else {
      final a = _myId!.compareTo(requestPeerId) <= 0 ? _myId! : requestPeerId;
      final b = _myId!.compareTo(requestPeerId) <= 0 ? requestPeerId : _myId!;
      _channel = 'chat:dm:${a}_$b';
      _typingChannel = 'typing:dm:${a}_$b';

      // Feature 013 — Resolve conversationId qua endpoint peer-based để cột
      // InfoPanel ở chat_shell có data. Best-effort (lỗi không block chat).
      unawaited(_setActivePeer());
    }

    _initialHistoryFetched = false;
    final svc = _container.read(centrifugoServiceProvider);
    // Lấy state hiện tại trước, vì stateStream là broadcast không replay —
    // nếu service đã `connected` từ ConversationsScreen, listen sau sẽ không
    // nhận event nào → banner kẹt ở init `disconnected`.
    _applyConnState(svc.currentState);
    // Đổi hội thoại ở wide-layout gọi lại hàm này trên cùng State — huỷ lượt
    // nghe cũ để không tích luỹ listener.
    _stateSub?.cancel();
    _stateSub = svc.stateStream.listen(_applyConnState);

    // `connect()` đẩy `connecting` vào stateStream ngay nên banner hiển thị
    // "Đang kết nối realtime…" trong giai đoạn bootstrap. Lỗi chỉ để báo người
    // dùng: việc nghe tin bên dưới KHÔNG phụ thuộc lần kết nối này thành công —
    // service tự chờ tới khi có kết nối, còn bộ hẹn giờ nối lại của
    // centrifugoConnectionManagerProvider lo phần thử lại.
    unawaited(
      svc.connect().catchError((Object e, StackTrace _) {
        if (_isStateActiveFor(requestPeerId)) {
          final l10n = AppLocalizations.of(context)!;
          _showError(l10n.errRealtimeConnect(friendlyErrorMessage(e)));
        }
      }),
    );

    // Nghe TRƯỚC khi tải lịch sử. Kênh thường đã được danh sách hội thoại
    // subscribe sẵn và stream không phát lại tin cũ: nghe sau khi lịch sử về
    // thì tin tới trong khoảng chờ chỉ lên danh sách mà không vào khung chat.
    // Tin tới sớm được gộp với lịch sử theo id nên không bị trùng.
    _subscribeRealtime(svc, requestPeerId);

    try {
      final messageRepo = _container.read(messageRepositoryProvider);
      final roomRepo = _container.read(roomRepositoryProvider);

      // Load cached messages first for offline-first instant render if not loaded synchronously
      if (_messages.isEmpty) {
        final cached = await messageRepo.getCachedMessages(requestPeerId);
        if (cached.isNotEmpty) {
          if (_isStateActiveFor(requestPeerId)) {
            setState(() {
              _messages.clear();
              _seenIds.clear();
              for (final m in _confirmedOnly(cached, requestPeerId)) {
                if (_seenIds.add(m.id)) _messages.add(m);
              }
              _applyPendingFromOutbox(_container.read(messageOutboxProvider));
              _messages.sort(compareTimelineOrder);
              _nextBefore = cached.isEmpty ? null : cached.first.id;
              _hasMore = cached.length >= 50;
              _historyLoaded = true;
            });
          }
        }
      }
      // Hội thoại chưa có cache (mở lần đầu trên máy này) vẫn phải hiện tin đang
      // chờ gửi ngay, không đợi hàng đợi đổi trạng thái lần kế tiếp.
      if (_isStateActiveFor(requestPeerId)) {
        setState(
          () => _applyPendingFromOutbox(_container.read(messageOutboxProvider)),
        );
      }
      if (_isSelfStore) {
        // Feature 030 — Kho không có tin ghim (FR-027) nên chỉ một request.
        final items = await _container
            .read(myDocumentsRepositoryProvider)
            .fetchHistory(limit: 50);
        if (!_isStateActiveFor(requestPeerId)) return;
        setState(() {
          _mergePreservingOptimistic(items);
          _messages.sort(compareTimelineOrder);
          _nextBefore = items.isEmpty ? null : items.last.id;
          _hasMore = items.length >= 50;
          _historyLoaded = true;
        });
        _container
            .read(chatInteractionsProvider(_channel).notifier)
            .hydrateBookmarks(items);
      } else if (_isRoom) {
        // Feature 025 — Song song: lịch sử nhóm và tin ghim. Tách 2 request vì
        // history nhóm trả mảng thuần, không bọc pins như DM (xem research R4).
        final results = await Future.wait([
          roomRepo.listRoomMessages(requestPeerId, limit: 50),
          roomRepo.listPinsRoom(requestPeerId),
        ]);
        if (!_isStateActiveFor(requestPeerId)) return;
        final items = results[0] as List<ChatMessage>;
        final pins =
            results[1]
                as ({List<PinnedMessage> items, List<PinEventEntry> events});

        setState(() {
          _mergePreservingOptimistic(items);
          // Tin ghim có thể nằm ngoài 50 tin gần nhất → merge vào để banner
          // hiển thị đủ và nhảy-tới-tin hoạt động được (FR-019).
          _mergePreservingOptimistic(
            pins.items.map((p) => p.message),
            replaceExisting: false,
          );
          _messages.sort(compareTimelineOrder);
          for (final ev in pins.events) {
            if (_seenPinEventIds.add(ev.id)) _pinEvents.add(ev);
          }
          _pinEvents.sort((a, b) => a.ts.compareTo(b.ts));
          // Cursor phân trang chỉ dựa trên history, KHÔNG tính tin ghim đã merge.
          _nextBefore = items.isEmpty ? null : items.last.id;
          _hasMore = items.length >= 50;
          _historyLoaded = true;
        });
        final notifier = _container.read(
          chatInteractionsProvider(_channel).notifier,
        );
        notifier.hydrateReactions(items);
        notifier.hydrateReactions(pins.items.map((p) => p.message));
        notifier.hydratePins(pins.items);
        notifier.hydrateBookmarks(items);
      } else {
        // Song song: lịch sử DM và pins. Pins có thể trỏ tới tin nằm ngoài
        // 50 tin gần nhất → merge vào _messages để banner và scroll-to-message
        // hoạt động được.
        final results = await Future.wait([
          messageRepo.historyDm(requestPeerId, limit: 50),
          messageRepo.listPinsDm(requestPeerId),
        ]);
        if (!_isStateActiveFor(requestPeerId)) return;
        final page = results[0] as DmHistoryPage;
        final pins = results[1] as List<PinnedMessage>;

        setState(() {
          _mergePreservingOptimistic(page.items);
          // Pins có thể trỏ tới tin nằm ngoài trang vừa tải → merge vào để
          // banner hiển thị đủ và nhảy-tới-tin hoạt động được.
          _mergePreservingOptimistic(
            pins.map((p) => p.message),
            replaceExisting: false,
          );
          _messages.sort(compareTimelineOrder);
          for (final ev in page.pinEvents) {
            if (_seenPinEventIds.add(ev.id)) _pinEvents.add(ev);
          }
          _pinEvents.sort((a, b) => a.ts.compareTo(b.ts));
          _nextBefore = page.nextBefore;
          _hasMore = page.hasMore;
          _historyLoaded = true;
        });
        final notifier = _container.read(
          chatInteractionsProvider(_channel).notifier,
        );
        notifier.hydrateReactions(page.items);
        notifier.hydrateReactions(pins.map((p) => p.message));
        notifier.hydratePins(pins);
        notifier.hydrateBookmarks(page.items);
      }
      // Ghi chú đã ghim nằm cùng băng ghim với tin ghim, nhưng đến từ endpoint
      // khác — nạp sau lịch sử để không làm chậm lần render đầu.
      unawaited(_reloadPinnedNotes());
    } catch (e) {
      if (_isStateActiveFor(requestPeerId)) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errLoadHistory(friendlyErrorMessage(e)));
        setState(() => _historyLoaded = true);
      }
    }

    // Lịch sử đã nạp xong → nếu có tin chưa đọc, cuộn tới tin chưa đọc đầu tiên
    // và hiện vạch ngăn (một lần). Chờ frame kế để list đã layout.
    if (_isStateActiveFor(requestPeerId)) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _maybeScrollToFirstUnread(),
      );
    }

    // Nhảy tới tin ngay khi có lịch sử — KHÔNG chờ realtime. Trước đây việc này
    // nằm ở cuối hàm nên realtime kết nối chậm thì tin nhảy muộn, mà kết nối lỗi
    // thì hàm return sớm và yêu cầu nhảy tới tin mất hẳn.
    _applyPendingHighlight();

    if (_isStateActiveFor(requestPeerId)) _initialHistoryFetched = true;
  }

  /// Nghe tin nhắn và trạng thái "đang gõ" của hội thoại đang mở.
  void _subscribeRealtime(CentrifugoService svc, String requestPeerId) {
    _msgSub?.cancel();
    _typingSub?.cancel();
    _msgSub = svc
        .subscribeDm(_channel)
        .listen(
          _onChatEvent,
          onError: (Object e) {
            if (_isStateActiveFor(requestPeerId)) {
              final l10n = AppLocalizations.of(context)!;
              _showError(l10n.errRealtimeError(friendlyErrorMessage(e)));
            }
          },
        );

    if (_typingChannel.isNotEmpty) {
      developer.log(
        '[TYPINGDIAG] subscribe channel=$_typingChannel isRoom=$_isRoom myId=$_myId',
        name: 'chat_screen',
      );
      _typingSub = svc
          .subscribeChannel(_typingChannel)
          .listen(
            (event) {
              if (!_isStateActive) return;
              developer.log(
                '[TYPINGDIAG] recv event=${event.runtimeType} channel=$_typingChannel active=$_isStateActive',
                name: 'chat_screen',
              );
              if (event is ChatTypingEvent && event.userId != _myId) {
                // FR-005 — chính myId trên thiết bị khác không hiển thị "tôi đang gõ"
                _container
                    .read(typingNotifierProvider(_typingChannel).notifier)
                    .onTypingEvent(event.userId);
              }
            },
            onError: (Object e) {
              developer.log(
                'ChatScreen typing sub error on $_typingChannel',
                name: 'chat_screen',
                error: e,
              );
            },
          );
    }
  }

  /// Áp dụng yêu cầu nhảy tới tin đã treo lại vì lịch sử chưa nạp xong.
  void _applyPendingHighlight() {
    final messageId = _pendingHighlightId;
    if (messageId == null || !_isStateActive) return;
    _pendingHighlightId = null;
    _applyHighlight(messageId);
  }

  /// Feature 004 (DM) / Feature 014 (ROOM) — Gọi từ `MessageComposer.onTyping`
  /// mỗi keystroke. Debounce 2s ở client để giảm tải; server cũng rate-limit
  /// cùng ngưỡng. Branch theo [_isRoom] để bắn đúng endpoint.
  void _handleTyping() {
    final now = DateTime.now();
    if (_lastTypingEmitAt != null &&
        now.difference(_lastTypingEmitAt!) < _typingDebounce) {
      return;
    }
    _lastTypingEmitAt = now;
    // Fire-and-forget — repository tự nuốt lỗi (typing là cosmetic).
    developer.log(
      '[TYPINGDIAG] send isRoom=$_isRoom target=${widget.peerId}',
      name: 'chat_screen',
    );
    final typingRepo = _container.read(typingRepositoryProvider);
    if (_isRoom) {
      typingRepo.sendTypingRoom(widget.peerId);
    } else {
      typingRepo.sendTyping(widget.peerId);
    }
  }

  /// Map userId đang gõ → tên hiển thị cho [TypingIndicator]. ROOM: tra thành
  /// viên trong [_roomMembers]; DM: peer là người còn lại. Fallback userId.
  String _typingDisplayName(String userId) {
    if (_isRoom) {
      return _roomMembers[userId]?.displayName ?? userId;
    }
    return userId == widget.peerId ? _displayName : userId;
  }

  /// Map `userId → emoji` của một tin thành danh sách người thả kèm tên/avatar
  /// để bubble render tooltip và danh sách chi tiết.
  ///
  /// Người xem luôn đứng đầu (giống Zalo); các người còn lại giữ nguyên thứ tự
  /// server trả về (theo thời điểm thả). Người đã rời nhóm không còn trong
  /// [_roomMembers] → fallback userId, vẫn hơn là biến mất khỏi danh sách.
  List<ReactionUser> _reactionUsersOf(Map<String, String>? byUserId) {
    if (byUserId == null || byUserId.isEmpty) return const [];

    final users = <ReactionUser>[];
    for (final entry in byUserId.entries) {
      final userId = entry.key;
      final isMe = userId == _myId;
      final member = _isRoom ? _roomMembers[userId] : null;
      users.add(
        ReactionUser(
          userId: userId,
          displayName: isMe
              ? AppLocalizations.of(context)!.you
              : (member?.displayName ??
                    (!_isRoom && userId == widget.peerId
                        ? _displayName
                        : userId)),
          emoji: entry.value,
          avatar: isMe
              ? null
              : (member?.avatar ?? (_isRoom ? null : _peerAvatar)),
          isMe: isMe,
        ),
      );
    }
    users.sort((a, b) {
      if (a.isMe == b.isMe) return 0;
      return a.isMe ? -1 : 1;
    });
    return users;
  }

  /// Feature 026 — tra tên + ảnh đại diện cho danh sách người bỏ phiếu.
  ///
  /// **Giữ nguyên thứ tự [userIds]** vì đó chính là thứ tự bỏ phiếu do máy chủ
  /// đảm bảo (specs/026-room-poll/contracts/poll-voter-order.md); đảo ở đây là
  /// âm thầm phá FR-007a.
  ///
  /// Tra từ [_roomMembers] đã nạp sẵn trong bộ nhớ nên không phát sinh truy vấn
  /// nào — người không tra được là người đã rời nhóm (FR-015).
  List<PollVoter> _pollVotersOf(List<String> userIds) {
    return [for (final userId in userIds) _pollVoterOf(userId)];
  }

  PollVoter _pollVoterOf(String userId) {
    final isMe = userId == _myId;
    final member = _isRoom ? _roomMembers[userId] : null;
    if (isMe) {
      // displayName chỉ còn dùng làm chữ cái cho ảnh thay thế — nhãn hiển thị
      // do PollVoter.label quyết định ("Bạn").
      return PollVoter(
        userId: userId,
        displayName: AppLocalizations.of(context)!.you,
        avatar: member?.avatar,
        isMe: true,
      );
    }
    if (member != null) {
      return PollVoter(
        userId: userId,
        displayName: member.displayName,
        avatar: member.avatar,
      );
    }
    // DM: người còn lại luôn là peer đang mở hội thoại.
    if (!_isRoom && userId == widget.peerId) {
      return PollVoter(
        userId: userId,
        displayName: _displayName,
        avatar: _peerAvatar,
      );
    }
    return PollVoter(userId: userId, displayName: userId, hasLeft: true);
  }

  /// Feature 026 — snapshot bình chọn đang mở màn chi tiết. Chat screen đẩy bản
  /// mới vào đây khi nhận `poll.updated` để lớp phủ (nằm trên Navigator riêng,
  /// ngoài cây widget của danh sách tin) cập nhật theo (FR-009).
  final ValueNotifier<Poll?> _openPollDetail = ValueNotifier<Poll?>(null);

  /// Nhãn "Tạo bởi {tên} · {thời điểm}" ở đầu hộp thoại bỏ phiếu.
  String _pollCreatorLabel(ChatMessage message) {
    final creatorId = message.poll?.creatorId ?? message.from;
    final name = creatorId == _myId
        ? AppLocalizations.of(context)!.you
        : _pollVoterOf(creatorId).displayName;
    final at = DateTime.fromMillisecondsSinceEpoch(message.ts);
    final now = DateTime.now();
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    final when = sameDay
        ? AppLocalizations.of(context)!.today
        : '${at.day.toString().padLeft(2, '0')}/'
              '${at.month.toString().padLeft(2, '0')}/${at.year}';
    return AppLocalizations.of(context)!.pollCreatedBy(name, when);
  }

  /// Mở hộp thoại bình chọn ở trang [page]. Cùng một khung phục vụ cả bỏ phiếu
  /// lẫn xem chi tiết — chuyển trang bằng nút quay lại bên trong khung.
  Future<void> _openPollDialog(ChatMessage message, PollDialogPage page) async {
    final poll = message.poll;
    if (poll == null) return;
    _openPollDetail.value = poll;
    await showPollDialog(
      context,
      poll: _openPollDetail,
      myUserId: _myId ?? '',
      creatorLabel: _pollCreatorLabel(message),
      resolveVoters: _pollVotersOf,
      onSubmitVote: (optionIds) => _votePoll(poll.id, optionIds),
      initialPage: page,
      actions: _pollDialogActions(message),
    );
    _openPollDetail.value = null;
  }

  /// Cùng bộ hành động với menu ngữ cảnh của thẻ bình chọn — chỉ khác lối vào
  /// là nút bánh răng ở chân hộp thoại.
  PollDialogActions _pollDialogActions(ChatMessage message) {
    final poll = message.poll!;
    return PollDialogActions(
      isPinned: () => _container
          .read(chatInteractionsProvider(_channel))
          .isPinned(message.id),
      onTogglePin: () async => _container
          .read(chatInteractionsProvider(_channel).notifier)
          .togglePin(messageId: message.id, myUserId: _myId ?? ''),
      onShareToGroup: () async {
        if (mounted) await context.push('/forward', extra: [message]);
      },
      onClosePoll: poll.creatorId == _myId ? () => _closePoll(poll.id) : null,
    );
  }

  /// Menu ngữ cảnh của thẻ bình chọn — bốn mục như ảnh tham chiếu. Thẻ chia sẻ
  /// (tin bình chọn được chuyển tiếp) chỉ còn "Xem bình chọn" + ghim + chia sẻ.
  Future<void> _openPollMenu(ChatMessage message, Offset position) async {
    final poll = message.poll;
    if (poll == null) return;
    final isShared = message.isForwarded;
    final interactions = _container.read(chatInteractionsProvider(_channel));
    final action = await showPollContextMenu(
      context,
      globalPosition: position,
      isPinned: interactions.isPinned(message.id),
      isShared: isShared,
      canVote: !poll.closed,
      canClose: !isShared && poll.creatorId == _myId && !poll.closed,
    );
    if (!mounted || action == null) return;

    switch (action) {
      case PollMenuAction.vote:
        await _openPollDialog(message, PollDialogPage.vote);
      case PollMenuAction.viewDetail:
        await _openPollDialog(message, PollDialogPage.detail);
      case PollMenuAction.openSource:
        _openPollSource(poll);
      case PollMenuAction.togglePin:
        await _container
            .read(chatInteractionsProvider(_channel).notifier)
            .togglePin(messageId: message.id, myUserId: _myId ?? '');
      case PollMenuAction.shareInGroup:
        if (mounted) await context.push('/forward', extra: [message]);
      case PollMenuAction.closePoll:
        await _closePoll(poll.id);
    }
  }

  /// Mở hội thoại chứa bình chọn gốc từ một thẻ chia sẻ.
  ///
  /// Chỉ đi được khi bình chọn nằm trong một hội thoại của chính mình — bình
  /// chọn của nhóm mình không tham gia thì không có gì để mở, báo cho người
  /// dùng biết thay vì im lặng.
  void _openPollSource(Poll poll) {
    final conversations =
        _container.read(conversationsProvider).valueOrNull ?? const [];
    for (final conversation in conversations) {
      if (conversation.conversationId != poll.conversationId) continue;
      final target = conversation.isRoom
          ? conversation.conversationId
          : conversation.peer?.id;
      if (target == null) break;
      context.push('/chat/$target');
      return;
    }
    AppToast.show(
      context,
      AppLocalizations.of(context)!.pollNotInYourConversation,
    );
  }

  /// Feature 014 — Event quản lý nhóm cho chính nhóm đang mở: refresh info +
  /// thành viên, hoặc đẩy user ra nếu nhóm bị xoá / user bị loại.
  void _handleRoomManagementEvent(RoomManagementEvent event) {
    if (!_isRoom || event.roomId != widget.peerId) return;
    // Hàng chờ duyệt (037) do global listener lo; màn chat không có gì phải
    // nạp lại cho sự kiện này.
    if (event.isJoinRequestChange) return;
    if (event.isDeleted) {
      _handleEjectedFromRoom(AppLocalizations.of(context)!.groupDissolved);
      return;
    }
    if (event.isMemberRemoved && event.userId == _myId) {
      _handleEjectedFromRoom(AppLocalizations.of(context)!.removedFromGroup);
      return;
    }
    // Thêm/xoá thành viên khác, đổi role, đổi tên, chuyển quyền → info panel,
    // danh sách thành viên và header (đều watch roomInfoProvider) tự cập nhật.
    ref.invalidate(roomInfoProvider(widget.peerId));
    ref.invalidate(roomMembersProvider(widget.peerId));
    ref.invalidate(roomBlockedMembersProvider(widget.peerId));
    ref.invalidate(conversationInfoProvider(widget.peerId));
    ref.read(conversationsProvider.notifier).triggerBackgroundSync();

    // Thêm hoặc chặn thành viên tạo một tin hệ thống ở backend. Danh
    // sách tin là local state (không reactive với cache) nên nạp lại history
    // để tin hệ thống hiện ngay — kể cả trên màn của chính người vừa thao tác.
    if (event.isMemberAdded || event.isUserBlocked) {
      _reloadHistory();
    }
  }

  /// Đẩy user ra khỏi màn nhóm đang mở (bị kick hoặc nhóm giải tán).
  void _handleEjectedFromRoom(String message) {
    if (!mounted) return;
    AppToast.show(context, message);
    context.go('/conversations');
  }

  void _onChatEvent(ChatEvent event) {
    if (!_isStateActive) return;
    switch (event) {
      // Cấu hình nhóm do roomSettingsProvider tự nghe và áp — ở đây chỉ cần
      // liệt kê để switch còn vét cạn khi có event mới.
      case RoomSettingsUpdatedEvent():
        break;
      case ChatReadEvent():
        if (event.conversationId == _currentConversationId) {
          final existing = _membersReadPositions[event.userId];
          if (existing == null || event.lastReadMessageTs > existing.ts) {
            setState(() {
              _membersReadPositions[event.userId] = (
                messageId: event.lastReadMessageId,
                ts: event.lastReadMessageTs,
              );
            });
          }
        }
        break;
      case ChatSubscriptionRecoveredEvent():
        if (event.channel == _channel && !event.recovered) {
          _reloadHistory();
        }
        break;
      case ChatReadAllSyncEvent():
        break;
      // Feature 031 — Mục kho bị xoá hoặc được giữ dài hạn: global listener đã
      // dọn cache và bắn tín hiệu ẩn tin; màn này chỉ cần không rơi vào nhánh
      // mặc định của switch.
      case MyDocumentsItemsRemovedEvent():
      case MyDocumentsItemKeptEvent():
        break;
      case ChatHistoryClearedEvent():
      case ChatConversationDeletedEvent():
        // Đi qua kênh system:<myId>, do global listener xử lý qua
        // historyClearedSignalProvider (đã ref.listen trong build). Không đến
        // kênh chat này nên ở đây chỉ cần no-op cho đủ exhaustive switch.
        break;
      // Feature 017 — sự kiện call.* do global listener điều phối tới
      // callControllerProvider/activeCallStatusProvider; màn chat no-op.
      case CallInviteEvent():
      case CallRingStopEvent():
      case CallStatusEvent():
      case ChatJoinEvent():
      case ChatLeaveEvent():
      case ChatTypingEvent():
      case SystemTypingEvent():
      case SystemRoomTypingEvent():
      // Thông báo tin đầu tiên (kênh system) do global listener xử lý, không phải
      // màn chat đang mở.
      case SystemMessageNotifyEvent():
      // Nhắc hẹn tới giờ cũng đến trên kênh system: global listener dựng dải
      // cảnh báo (AppointmentAlertBanner tự đọc state), màn chat no-op.
      case AppointmentReminderEvent():
      // Feature 022 — poll/Q&A trong cuộc gọi đến trên kênh system, do global
      // listener điều phối tới callControllerProvider; màn chat no-op.
      case CallPollEvent():
      case CallQaEvent():
        break;
      case SystemConversationEvent():
        // Nạn nhân bị kick khỏi nhóm đang mở → đẩy ra danh sách.
        if (event.type == 'room.kicked' &&
            _isRoom &&
            event.conversationId == widget.peerId) {
          _handleEjectedFromRoom(
            AppLocalizations.of(context)!.removedFromGroup,
          );
        }
        break;
      case RoomManagementEvent():
        _handleRoomManagementEvent(event);
        break;
      case AvatarUpdatedEvent():
        // Cập nhật cục bộ trong memory thay vì lạm dụng invalidate conversationsProvider khi nhận realtime AvatarUpdatedEvent trong ChatScreen
        if (event.isRoom && event.id == widget.peerId) {
          ref.invalidate(roomInfoProvider(widget.peerId));
          ref
              .read(conversationsProvider.notifier)
              .handleAvatarUpdated(event.id, true, event.avatar);
        } else if (event.isUser) {
          if (event.id == widget.peerId) {
            ref
                .read(conversationsProvider.notifier)
                .handleAvatarUpdated(event.id, false, event.avatar);
            unawaited(_setActivePeer());
          }
          if (_isRoom) {
            ref.invalidate(roomMembersProvider(widget.peerId));
          }
        }
        break;
      case AccountStatusChangedEvent():
        // Ô soạn tin phải khoá (hoặc mở lại) ngay tại chỗ: người dùng đang gõ dở
        // cho một tài khoản vừa bị khoá thì gửi đi cũng chỉ nhận 403.
        if (!_isRoom && !_isSelfStore && event.userId == widget.peerId) {
          setState(() => _peerActive = event.active);
        }
        if (_isRoom) {
          ref.invalidate(roomMembersProvider(widget.peerId));
        }
        break;
      case ProfileUpdatedEvent():
        // Tiêu đề DM đọc từ danh sách hội thoại (đã được patch ở listener) hoặc
        // từ _peerDisplayName; setState để header vẽ lại ngay. Trong nhóm, tên
        // người gửi trên từng bubble đến từ senderProfilesProvider mà listener
        // đã nạp lại.
        if (!_isRoom && event.id == widget.peerId) {
          setState(() => _peerDisplayName = event.displayName);
        }
        break;
      case ChatMessageEvent(:final message):
        final repo = _container.read(messageRepositoryProvider);
        bool isOptimisticMatch = false;
        if (message.clientMessageId != null &&
            message.clientMessageId!.isNotEmpty) {
          final index = _messages.indexWhere(
            (m) =>
                m.id == message.clientMessageId ||
                m.clientMessageId == message.clientMessageId,
          );
          if (index != -1) {
            isOptimisticMatch = true;
            setState(() {
              _messages[index] = message.copyWith(status: MessageStatus.sent);
              _seenIds.add(message.id);
              // Bản tạm nằm trong nhóm tin chưa gửi ở cuối; đã xác nhận thì phải
              // đứng trước các tin còn chờ / gửi lỗi (FR-028).
              _messages.sort(compareTimelineOrder);
            });
            unawaited(
              repo.replaceTempMessage(
                widget.peerId,
                message.clientMessageId!,
                message.copyWith(status: MessageStatus.sent),
              ),
            );
          }
        }

        if (!isOptimisticMatch && _seenIds.add(message.id)) {
          setState(() {
            _addConfirmedMessage(message.copyWith(status: MessageStatus.sent));
            if (_showScrollToBottom && message.from != _myId) {
              _unreadCountSinceScroll++;
            }
          });
          _followNewMessage(fromMe: message.from == _myId);
          // Hội thoại bận mà người dùng đứng yên ở đáy thì không có sự kiện
          // cuộn nào để kích cửa sổ trượt — kích tại đây.
          _trimOldMessagesIfAtBottom();
        }
        // FR-004 — khi nhận tin từ peer, ẩn chỉ báo "đang gõ" của họ ngay.
        if (message.from != _myId) {
          ref
              .read(typingNotifierProvider(_typingChannel).notifier)
              .onMessageReceived(message.from);
        }
        _refreshInfoPanel(
          (conversationId) =>
              infoPanelProvidersAffectedBy(conversationId, message),
        );
      case ChatAppointmentUpdatedEvent():
        _applyAppointmentUpdate(
          event.appointmentId,
          event.title,
          event.appointmentTime,
        );
      case ChatAppointmentCancelledEvent():
        _applyAppointmentCancel(event.appointmentId);
      case ChatPollUpdatedEvent():
        _applyPollUpdate(event.poll);
      case ChatNoteEvent():
        // Feature 027 — ghi chú đã ghim hiện ở băng ghim đầu khung chat, nên
        // mọi thay đổi ghi chú (tạo / sửa / ghim / xoá) đều phải nạp lại.
        unawaited(_reloadPinnedNotes());
      case ChatReactionEvent():
        ref
            .read(chatInteractionsProvider(_channel).notifier)
            .applyServerReaction(
              messageId: event.messageId,
              userId: event.userId,
              emoji: event.emoji,
            );
      case ChatRecalledEvent():
        _applyRecall(event.messageId, event.recalledAt);
        // Không biết tin thu hồi thuộc kho nào — nạp lại cả panel (hiếm gặp).
        _refreshInfoPanel(infoPanelContentProviders);
      case ChatMessagesHiddenEvent():
        // Đến qua kênh cá nhân `system:<myId>`, không qua kênh hội thoại này —
        // xử lý tập trung ở global_chat_listener rồi phát lại bằng
        // messagesHiddenSignalProvider (đã ref.listen trong build).
        break;
      case ChatLinkPreviewUpdatedEvent():
        // Feature 017 — backend fetch OG metadata xong → swap card.
        _applyLinkPreview(event.messageId, event.preview);
      case ChatPinEvent():
        ref
            .read(chatInteractionsProvider(_channel).notifier)
            .applyServerPin(
              messageId: event.messageId,
              pinned: event.pinned,
              pinnedBy: event.pinnedBy,
              pinnedAt: event.pinnedAt,
            );
        if (_seenPinEventIds.add(event.eventId)) {
          setState(() {
            _pinEvents.add(
              PinEventEntry(
                id: event.eventId,
                action: event.action == 'unpin'
                    ? PinEventAction.unpin
                    : PinEventAction.pin,
                actorId: event.actorId,
                messageId: event.messageId,
                messagePreview: event.messagePreview,
                ts: event.ts,
              ),
            );
            _pinEvents.sort((a, b) => a.ts.compareTo(b.ts));
          });
        }
    }
  }

  /// Feature 003 — Áp dụng event `message.recalled` lên list local:
  /// (a) thay bubble tin gốc bằng version `isRecalled=true` (text rỗng, không
  ///     reactions, không forward label, quote panel ẩn);
  /// (b) cập nhật mọi reply trong list có `replyTo.messageId == messageId`
  ///     để quote panel render placeholder "Tin nhắn đã thu hồi";
  /// (c) bỏ trích đoạn trên các chip lịch sử ghim của tin đó.
  /// Đồng thời gỡ pending reply nếu đang trỏ tới tin vừa recall.
  void _applyRecall(String messageId, int recalledAt) {
    setState(() {
      for (int i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        if (m.id == messageId) {
          _messages[i] = m.copyWith(
            text: '',
            isRecalled: true,
            reactions: const [],
          );
        } else if (m.replyTo != null && m.replyTo!.messageId == messageId) {
          _messages[i] = m.copyWith(
            replyTo: m.replyTo!.copyWith(isRecalled: true, snippet: null),
          );
        }
      }
      for (int i = 0; i < _pinEvents.length; i++) {
        final event = _pinEvents[i];
        if (event.messageId == messageId && event.messagePreview.isNotEmpty) {
          _pinEvents[i] = event.withoutPreview();
        }
      }
    });
    // Gỡ pending reply nếu đang trỏ tới tin vừa recall.
    final interactions = ref.read(chatInteractionsProvider(_channel));
    if (interactions.replyToId == messageId) {
      ref.read(chatInteractionsProvider(_channel).notifier).cancelReply();
    }
    // Ảnh vừa bị thu hồi không được nằm lại trong cửa sổ xem ảnh riêng.
    if (supportsMediaViewerWindow) {
      ref.read(mediaViewerWindowHostProvider).dropItem(messageId);
    }
  }

  /// Xóa toàn bộ tin nhắn đang hiển thị khi user xóa lịch sử hội thoại này (kiểu
  /// Zalo) — kích hoạt từ danh sách trên cùng máy hoặc từ thiết bị khác qua
  /// [historyClearedSignalProvider]. Tin mới sau đó vẫn nhận realtime bình thường.
  void _applyHistoryCleared() {
    _seenDebounceTimer?.cancel();
    setState(() {
      _messages.clear();
      _seenIds.clear();
      _pinEvents.clear();
      _seenPinEventIds.clear();
      _nextBefore = null;
      _hasMore = false;
    });
  }

  /// Feature 017 — Swap rich link preview vào tin tương ứng khi backend
  /// fetch OG metadata xong. Idempotent: gọi nhiều lần cùng preview OK.
  /// Tin đã recall trong khi chờ → bỏ qua (defense in-depth).
  void _applyLinkPreview(String messageId, LinkPreview preview) {
    setState(() {
      for (int i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        if (m.id == messageId && !m.isRecalled) {
          _messages[i] = m.copyWith(linkPreview: preview);
          break;
        }
      }
    });
  }

  void _applyAppointmentUpdate(
    String appointmentId,
    String title,
    int appointmentTime,
  ) {
    setState(() {
      for (int i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        if (m.appointment != null && m.appointment!.id == appointmentId) {
          final updatedApp = Appointment(
            id: m.appointment!.id,
            title: title,
            appointmentTime: appointmentTime,
            repeatType: m.appointment!.repeatType,
            status: m.appointment!.status,
            creatorId: m.appointment!.creatorId,
            remindAll: m.appointment!.remindAll,
            assigneeIds: m.appointment!.assigneeIds,
          );
          _messages[i] = m.copyWith(appointment: updatedApp);
          break;
        }
      }
    });
  }

  void _applyAppointmentCancel(String appointmentId) {
    setState(() {
      for (int i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        if (m.appointment != null && m.appointment!.id == appointmentId) {
          final updatedApp = Appointment(
            id: m.appointment!.id,
            title: m.appointment!.title,
            appointmentTime: m.appointment!.appointmentTime,
            repeatType: m.appointment!.repeatType,
            status: 'cancelled',
            creatorId: m.appointment!.creatorId,
            remindAll: m.appointment!.remindAll,
            assigneeIds: m.appointment!.assigneeIds,
          );
          _messages[i] = m.copyWith(appointment: updatedApp);
          break;
        }
      }
    });
  }

  /// Feature Bình chọn — áp snapshot poll mới (realtime hoặc sau khi vote/đóng)
  /// vào tin nhắn poll tương ứng.
  void _applyPollUpdate(Poll poll) {
    if (!mounted) return;
    setState(() {
      for (int i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        if (m.poll != null && m.poll!.id == poll.id) {
          _messages[i] = m.copyWith(poll: poll);
          break;
        }
      }
    });
    // Feature 026 — màn chi tiết nằm ngoài cây widget của danh sách tin nên
    // setState ở trên không chạm tới nó; đẩy snapshot qua notifier (FR-009).
    if (_openPollDetail.value?.id == poll.id) {
      _openPollDetail.value = poll;
    }
  }

  /// Đưa tin vừa tạo qua REST (bình chọn, nhắc hẹn) vào khung chat ngay.
  ///
  /// Các endpoint này không đi qua optimistic UI của composer, còn bản echo
  /// realtime thì tới sau — và không tới chút nào nếu kết nối realtime đang
  /// rớt. Chờ echo nghĩa là chính người tạo không thấy gì cho tới lần mở lại
  /// hội thoại. `_seenIds` dedup nên echo tới sau không sinh tin trùng.
  void _appendCreatedMessage(ChatMessage message) {
    if (!mounted || !_seenIds.add(message.id)) return;
    setState(
      () => _addConfirmedMessage(message.copyWith(status: MessageStatus.sent)),
    );
    _followNewMessage(fromMe: true);
  }

  Future<void> _showCreatePollDialog() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const PollDialog(),
    );
    if (result == null) return;
    try {
      final repo = _container.read(pollRepositoryProvider);
      _appendCreatedMessage(
        await repo.createPoll(
          conversationId: _isRoom ? widget.peerId : null,
          peerId: _isRoom ? null : widget.peerId,
          question: result['question'] as String,
          options: (result['options'] as List).cast<String>(),
          allowMultiple: result['allowMultiple'] as bool,
        ),
      );
    } catch (e) {
      _showError(
        AppLocalizations.of(context)!.pollCreateFailed(friendlyErrorMessage(e)),
      );
    }
  }

  Future<void> _votePoll(String pollId, List<String> optionIds) async {
    try {
      final repo = _container.read(pollRepositoryProvider);
      final updated = await repo.vote(pollId, optionIds);
      _applyPollUpdate(updated);
    } catch (e) {
      _showError(
        AppLocalizations.of(context)!.pollVoteFailed(friendlyErrorMessage(e)),
      );
    }
  }

  Future<void> _closePoll(String pollId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.closePoll),
        content: Text(AppLocalizations.of(context)!.closePollConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              AppLocalizations.of(context)!.skip,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              AppLocalizations.of(context)!.close,
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final repo = _container.read(pollRepositoryProvider);
      final updated = await repo.close(pollId);
      _applyPollUpdate(updated);
    } catch (e) {
      _showError(
        AppLocalizations.of(context)!.closePollFailed(friendlyErrorMessage(e)),
      );
    }
  }

  /// Bấm avatar người gửi → popup hồ sơ kiểu Zalo (cả DM lẫn nhóm).
  void _openSenderProfile(String senderId) {
    if (senderId.isEmpty) return;
    PeerProfileDialog.show(context, peerId: senderId);
  }

  /// Feature 017 — chạm bubble lịch sử cuộc gọi để gọi lại cùng loại media.
  Future<void> _callBack(CallRef call) async {
    final controller = ref.read(callControllerProvider.notifier);
    try {
      final peerAvatar = _isRoom ? _roomAvatar : _peerAvatar;
      final started = await controller.startCall(
        conversationId: _isRoom ? widget.peerId : null,
        peerId: _isRoom ? null : widget.peerId,
        video: call.isVideo,
        peerName: _displayName,
        peerAvatarUrl: peerAvatar?.urlForSize(96),
      );
      if (started && mounted) context.push('/call');
    } on CallPermissionDeniedException {
      _showError(AppLocalizations.of(context)!.callPermissionCameraMic);
    } catch (e) {
      _showError(
        AppLocalizations.of(context)!.callFailedWith(friendlyErrorMessage(e)),
      );
    }
  }

  Future<void> _reloadHistory() async {
    final requestPeerId = widget.peerId;
    try {
      final messageRepo = _container.read(messageRepositoryProvider);
      final roomRepo = _container.read(roomRepositoryProvider);
      if (_isSelfStore) {
        final items = await _container
            .read(myDocumentsRepositoryProvider)
            .fetchHistory(limit: 50);
        if (!_isStateActiveFor(requestPeerId)) return;
        setState(() {
          _mergePreservingOptimistic(items);
          _messages.sort(compareTimelineOrder);
          _nextBefore = items.isEmpty ? null : items.last.id;
          _hasMore = items.length >= 50;
        });
        final notifier = _container.read(
          chatInteractionsProvider(_channel).notifier,
        );
        notifier.hydrateReactions(items);
        notifier.hydrateBookmarks(items);
      } else if (_isRoom) {
        // Feature 025 (FR-023) — Sau khi kết nối lại, đồng bộ luôn danh sách
        // ghim: lúc mất mạng có thể đã có người ghim/bỏ ghim mà máy này không
        // nhận được event realtime.
        final results = await Future.wait([
          roomRepo.listRoomMessages(requestPeerId, limit: 50),
          roomRepo.listPinsRoom(requestPeerId),
        ]);
        if (!_isStateActiveFor(requestPeerId)) return;
        final items = results[0] as List<ChatMessage>;
        final pins =
            results[1]
                as ({List<PinnedMessage> items, List<PinEventEntry> events});

        setState(() {
          _mergePreservingOptimistic(items);
          _mergePreservingOptimistic(
            pins.items.map((p) => p.message),
            replaceExisting: false,
          );
          _messages.sort(compareTimelineOrder);
          _pinEvents.clear();
          _seenPinEventIds.clear();
          for (final ev in pins.events) {
            if (_seenPinEventIds.add(ev.id)) _pinEvents.add(ev);
          }
          _pinEvents.sort((a, b) => a.ts.compareTo(b.ts));
          _nextBefore = items.isEmpty ? null : items.last.id;
          _hasMore = items.length >= 50;
        });
        final notifier = _container.read(
          chatInteractionsProvider(_channel).notifier,
        );
        notifier.hydrateReactions(items);
        notifier.hydrateReactions(pins.items.map((p) => p.message));
        notifier.hydratePins(pins.items);
        notifier.hydrateBookmarks(items);
      } else {
        final results = await Future.wait([
          messageRepo.historyDm(requestPeerId, limit: 50),
          messageRepo.listPinsDm(requestPeerId),
        ]);
        if (!_isStateActiveFor(requestPeerId)) return;
        final page = results[0] as DmHistoryPage;
        final pins = results[1] as List<PinnedMessage>;

        setState(() {
          _mergePreservingOptimistic(page.items);
          // Pins có thể trỏ tới tin nằm ngoài trang vừa tải → merge vào để
          // banner hiển thị đủ và nhảy-tới-tin hoạt động được.
          _mergePreservingOptimistic(
            pins.map((p) => p.message),
            replaceExisting: false,
          );
          _messages.sort(compareTimelineOrder);
          _pinEvents.clear();
          _seenPinEventIds.clear();
          for (final ev in page.pinEvents) {
            if (_seenPinEventIds.add(ev.id)) _pinEvents.add(ev);
          }
          _pinEvents.sort((a, b) => a.ts.compareTo(b.ts));
          _nextBefore = page.nextBefore;
          _hasMore = page.hasMore;
        });
        final notifier = _container.read(
          chatInteractionsProvider(_channel).notifier,
        );
        notifier.hydrateReactions(page.items);
        notifier.hydrateReactions(pins.map((p) => p.message));
        notifier.hydratePins(pins);
        notifier.hydrateBookmarks(page.items);
      }
      unawaited(_reloadPinnedNotes());
    } catch (e) {
      debugPrint('Reload history failed: $e');
    }
  }

  void _scrollToBottom() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      setState(() {
        _unreadCountSinceScroll = 0;
      });
    }
  }

  void _updateFloatingDate() {
    final viewport = _scroll.position.context.notificationContext
        ?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final label = _dateSeparators.labelAtTop(
      viewportTop: viewport.localToGlobal(Offset.zero).dy,
      labelsInOrder: _dateLabelsInOrder,
    );
    _floatingDateHideTimer?.cancel();
    _floatingDateHideTimer = Timer(_floatingDateHideDelay, () {
      if (mounted) setState(() => _floatingDateVisible = false);
    });
    final visible = label != null;
    if (label == _floatingDateLabel && visible == _floatingDateVisible) return;
    setState(() {
      if (label != null) _floatingDateLabel = label;
      _floatingDateVisible = visible;
    });
  }

  Widget _buildFloatingDate() {
    final label = _floatingDateLabel;
    if (label == null) return const SizedBox.shrink();
    return Positioned(
      top: 8,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _floatingDateVisible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Center(child: DatePill(label: label)),
        ),
      ),
    );
  }

  Widget _buildScrollToBottomButton() {
    // Viber: cách mép phải 14, đáy khung tin 8.
    return Positioned(
      bottom: 8,
      right: 14,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        offset: _showScrollToBottom ? Offset.zero : const Offset(0, 1.5),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 250),
          opacity: _showScrollToBottom ? 1.0 : 0.0,
          child: _showScrollToBottom
              ? ScrollToBottomFab(
                  unreadCount: _unreadCountSinceScroll,
                  onTap: _scrollToBottom,
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
  }

  /// Với ListView reverse=true, đáy = offset 0. Khi user đang ở đáy, tin mới
  /// tự đẩy nội dung cũ lên — không cần scroll. Nhưng nếu user đã cuộn lên đọc
  /// lịch sử và họ vừa gửi tin (forceForMe), kéo họ về đáy để thấy tin của mình.
  void _followNewMessage({required bool fromMe}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isStateActive) return;
      if (!_scroll.hasClients) return;
      final offset = _scroll.position.pixels;
      if (fromMe && offset > 0) {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showError(String msg) {
    if (!_isStateActive) return;
    AppToast.show(context, msg);
  }

  void _showInfo(String msg) {
    if (!_isStateActive) return;
    AppToast.show(context, msg);
  }

  /// Trạng thái kênh realtime chỉ còn dùng cho dòng "đang hoạt động" ở tiêu đề.
  /// Việc cảnh báo mất kết nối đã chuyển sang [ConnectionStatusBanner] — nó biết
  /// phân biệt lỗi do mạng người dùng với lỗi do máy chủ, điều mà riêng trạng
  /// thái WebSocket không nói được.
  void _applyConnState(CentrifugoState s) {
    if (!_isStateActive) return;
    final reconnected =
        s == CentrifugoState.connected &&
        _connState != CentrifugoState.connected;
    setState(() => _connState = s);
    if (reconnected) unawaited(_catchUpLatestMessages());
  }

  /// Tự vá khoảng hở realtime: nạp lại trang tin mới nhất và gộp vào khung chat.
  ///
  /// Khung chat chỉ tải lịch sử một lần lúc mở rồi trông hoàn toàn vào realtime,
  /// nên bất kỳ tin nào lọt (mất kết nối, app chạy nền, sự cố phía server) sẽ
  /// thiếu mãi tới khi mở lại hội thoại. Gọi khi app quay lại foreground và khi
  /// realtime nối lại; gộp theo id nên gọi thừa cũng không tạo tin trùng.
  Future<void> _catchUpLatestMessages() async {
    if (!_isStateActive || !_initialHistoryFetched) return;
    final now = DateTime.now();
    final lastCatchUpAt = _lastCatchUpAt;
    if (lastCatchUpAt != null &&
        now.difference(lastCatchUpAt) < _catchUpMinInterval) {
      return;
    }
    _lastCatchUpAt = now;
    await _reloadHistoryHead();
  }

  Future<void> _unpinFromBanner(
    ChatInteractionsNotifier controller,
    String messageId,
  ) async {
    if (_myId == null) return;
    try {
      await controller.togglePin(messageId: messageId, myUserId: _myId!);
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errUnpinFailed(friendlyErrorMessage(e)));
      }
    }
  }

  Future<void> _toggleReaction(
    ChatInteractionsNotifier controller,
    String messageId,
    String emoji,
  ) async {
    if (_myId == null) return;
    try {
      await controller.toggleMyReaction(
        messageId: messageId,
        myUserId: _myId!,
        emoji: emoji,
      );
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errReactionFailed(friendlyErrorMessage(e)));
      }
    }
  }

  /// Feature 008 — Chọn ≤10 ảnh/video từ thư viện, mỗi tệp gửi 1 tin riêng
  /// theo thứ tự chọn. Lỗi 1 tệp không huỷ các tệp còn lại; toast riêng cho
  /// từng lỗi.
  Future<void> _pickAndSendGalleryMedia() async {
    // Nén từng ảnh mất tới gần một giây: ghim hội thoại đích ngay từ đầu để các
    // tệp sau không rơi vào hội thoại người dùng vừa bấm sang.
    final target = _outboxTarget;
    final List<XFile> picked;
    try {
      picked = await pickGalleryMedia();
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errImageSelectFailed(friendlyErrorMessage(e)));
      }
      return;
    }
    for (final file in picked) {
      if (isPickedVideo(file)) {
        await _sendPickedVideo(file, target);
      } else {
        await _sendPickedImage(file, target);
      }
    }
  }

  /// Chọn thêm ảnh vào khung chờ gửi của ô soạn (chưa gửi). Ảnh hỏng chỉ báo
  /// lỗi cho riêng nó, các ảnh khác vẫn vào khung.
  Stream<ClipboardFile> _pickDraftImages(int limit) async* {
    final List<XFile> picked;
    try {
      picked = await pickGalleryImages(limit: limit);
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errImageSelectFailed(friendlyErrorMessage(e)));
      }
      return;
    }
    for (final file in picked) {
      final PreparedImage prepared;
      try {
        prepared = await prepareImageForSend(file);
      } catch (_) {
        if (mounted) {
          final l10n = AppLocalizations.of(context)!;
          _showError(l10n.errFileReadFailed(file.name));
        }
        continue;
      }
      yield ClipboardFile(
        bytes: prepared.bytes,
        name: prepared.name,
        mimeType: prepared.mimeType,
      );
    }
  }

  Future<void> _sendPickedImage(XFile file, OutboxTarget target) async {
    try {
      final prepared = await prepareImageForSend(file);
      await _sendChatMessage(
        '',
        file: PendingFileDraft(
          name: prepared.name,
          mime: prepared.mimeType,
          bytes: prepared.bytes,
        ),
        target: target,
      );
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errImageSendFailed(file.name, e));
      }
    }
  }

  /// Video gửi nguyên bản: hàng đợi gửi tự nén về ≤720p trước khi tải lên.
  /// Kiểm dung lượng trước khi đọc để không nạp cả tệp khổng lồ vào RAM.
  Future<void> _sendPickedVideo(XFile file, OutboxTarget target) async {
    final int size;
    try {
      size = await file.length();
    } catch (_) {
      if (mounted) {
        _showError(AppLocalizations.of(context)!.errFileReadFailed(file.name));
      }
      return;
    }
    if (size > AttachmentRepository.maxGenericFileBytes) {
      _showFileTooLarge(file.name);
      return;
    }
    await _sendFileUnmodified(file, target);
  }

  /// Feature 009 — Pick generic files (PDF/DOCX/ZIP/…), upload rồi gửi từng
  /// file trong message với attachment + contentType=file.
  ///
  /// Chỉ web mới xin `withData` (web không có path). Trên Android, `withData`
  /// khiến plugin nạp cả tệp vào heap Java trên luồng nền: tệp vài trăm MB ném
  /// OutOfMemoryError, luồng chết mà không trả kết quả → Future treo vĩnh viễn
  /// và mọi lần mở lại đều báo `already_active`.
  Future<void> _pickAndSendFile() async {
    // Plugin chỉ cho một phiên chọn tại một thời điểm, kể cả khi picker đã
    // đóng nhưng tệp còn đang sao chép về — bấm lại lúc đó chỉ nhận lỗi khó hiểu.
    if (_isPickingFile) {
      AppToast.show(context, AppLocalizations.of(context)!.filePickerStillBusy);
      return;
    }
    _isPickingFile = true;
    try {
      if (AndroidDocumentPicker.isSupported) {
        await _pickAndSendAndroidDocuments();
      } else {
        final files = await _pickFilesWithProgress();
        if (files != null) await _sendPickedFiles(files);
      }
    } finally {
      _isPickingFile = false;
      _closePickedFileLoadingDialog();
      _clearPickerCache();
    }
  }

  /// Feature 034 — Android mở màn chọn tệp trong app; chưa có quyền, người
  /// dùng chọn "Duyệt thêm…" hoặc trình chọn của máy thì rơi về trình chọn hệ
  /// thống.
  Future<void> _pickAndSendAndroidDocuments() async {
    final outcome = await showDeviceFilePickerFlow(context);
    switch (outcome) {
      case DeviceFilesSelected(:final files):
        await _sendDeviceFiles(files);
      case BrowseSystemPicker():
        await _pickAndSendWithSystemPicker();
      case DeviceFilePickerCancelled():
        return;
    }
  }

  /// Gửi lần lượt theo thứ tự đã tích (FR-022); tệp không đọc được chỉ báo lỗi
  /// riêng, không chặn các tệp sau (FR-023).
  Future<void> _sendDeviceFiles(List<DeviceFile> files) async {
    final target = _outboxTarget;
    final picker = ref.read(androidDocumentPickerProvider);
    for (final file in files) {
      final document = PickedDocument(
        uri: file.uri,
        name: file.name,
        size: file.sizeBytes,
      );
      final bytes = await _copyAndroidDocument(picker, document);
      if (bytes != null) {
        await _sendPickedFileBytes(file.name, bytes, target);
      }
    }
    debugPrint('[FILEPICKER] gửi ${files.length} tệp từ màn chọn');
  }

  /// Trình chọn hệ thống: biết dung lượng ngay khi chọn nên tệp quá lớn bị từ
  /// chối tức thì, chỉ tệp hợp lệ mới được sao chép (tải từ Drive) về máy.
  Future<void> _pickAndSendWithSystemPicker() async {
    final target = _outboxTarget;
    final picker = ref.read(androidDocumentPickerProvider);
    final List<PickedDocument>? documents;
    try {
      documents = await picker.pick();
    } catch (e) {
      if (mounted) {
        _showError(
          AppLocalizations.of(
            context,
          )!.errFileSelectFailed(friendlyErrorMessage(e)),
        );
      }
      return;
    }
    if (documents == null) return;
    for (final document in documents) {
      final size = document.size;
      if (size != null && size > AttachmentRepository.maxGenericFileBytes) {
        _showFileTooLarge(document.name);
        continue;
      }
      final bytes = await _copyAndroidDocument(picker, document);
      if (bytes != null) {
        await _sendPickedFileBytes(document.name, bytes, target);
      }
    }
  }

  /// Trả null khi không lấy được nội dung (lỗi đã được báo).
  Future<Uint8List?> _copyAndroidDocument(
    AndroidDocumentPicker picker,
    PickedDocument document,
  ) async {
    _openPickedFileLoadingDialog();
    try {
      return await picker.readBytes(
        document,
        maxBytes: AttachmentRepository.maxGenericFileBytes,
      );
    } on DocumentTooLargeException {
      _showFileTooLarge(document.name);
    } catch (_) {
      if (mounted) {
        _showError(
          AppLocalizations.of(context)!.errFileReadFailed(document.name),
        );
      }
    } finally {
      _closePickedFileLoadingDialog();
    }
    return null;
  }

  void _showFileTooLarge(String name) {
    if (!mounted) return;
    _showError(
      AppLocalizations.of(
        context,
      )!.errFileTooLarge(name, AttachmentRepository.maxGenericFileMb),
    );
  }

  /// Trả null khi người dùng huỷ hoặc picker lỗi (lỗi đã được báo).
  Future<List<PlatformFile>?> _pickFilesWithProgress() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: kIsWeb,
        allowMultiple: true,
        onFileLoading: _onPickedFileLoading,
      );
      if (result == null || result.files.isEmpty) return null;
      return result.files;
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errFileSelectFailed(friendlyErrorMessage(e)));
      }
      return null;
    }
  }

  void _onPickedFileLoading(FilePickerStatus status) {
    if (status == FilePickerStatus.picking) {
      _openPickedFileLoadingDialog();
    } else {
      _closePickedFileLoadingDialog();
    }
  }

  void _openPickedFileLoadingDialog() {
    if (!mounted || _pickedFileLoadingNavigator != null) return;
    _pickedFileLoadingNavigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (dialogContext) => PickedFileLoadingDialog(
        message: AppLocalizations.of(dialogContext)!.filePickerPreparing,
      ),
    );
  }

  void _closePickedFileLoadingDialog() {
    _pickedFileLoadingNavigator?.pop();
    _pickedFileLoadingNavigator = null;
  }

  /// file_picker trên iOS sao chép tệp đã chọn vào thư mục tạm và không tự dọn.
  /// Bytes đã đọc ra RAM trước khi tới đây nên xoá được. Android đi đường
  /// [AndroidDocumentPicker], tự dọn cache ở lần chọn sau.
  void _clearPickerCache() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    FilePicker.platform.clearTemporaryFiles().catchError((_) => false);
  }

  Future<void> _sendPickedFiles(List<PlatformFile> files) async {
    final target = _outboxTarget;
    for (final f in files) {
      if (f.size > AttachmentRepository.maxGenericFileBytes) {
        _showFileTooLarge(f.name);
        continue;
      }
      final bytes = await _readPickedFileBytes(f);
      if (bytes == null) {
        if (mounted) {
          final l10n = AppLocalizations.of(context)!;
          _showError(l10n.errFileReadFailed(f.name));
        }
        continue;
      }
      await _sendPickedFileBytes(f.name, bytes, target);
    }
  }

  /// [target] do vòng lặp gọi vào ghim từ trước khi đọc tệp đầu tiên — đọc
  /// tệp lớn mất cả giây, đủ để người dùng bấm sang hội thoại khác.
  Future<void> _sendPickedFileBytes(
    String name,
    Uint8List bytes,
    OutboxTarget target,
  ) async {
    try {
      await _sendChatMessage(
        '',
        file: _pendingFileOf(name, bytes),
        target: target,
      );
    } catch (e) {
      if (mounted) {
        _showError(AppLocalizations.of(context)!.errFileSendFailed(name, e));
      }
    }
  }

  /// Web đã có sẵn bytes; nền tảng khác đọc từ path sau khi đã qua kiểm dung
  /// lượng. Trả null khi không đọc được.
  Future<Uint8List?> _readPickedFileBytes(PlatformFile file) async {
    if (file.bytes != null) return file.bytes;
    final path = file.path;
    if (path == null) return null;
    try {
      return await XFile(path).readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> _sendFileUnmodified(XFile file, OutboxTarget target) async {
    try {
      final bytes = await file.readAsBytes();
      await _sendChatMessage(
        '',
        file: _pendingFileOf(file.name, bytes),
        target: target,
      );
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errFileSendFailed(file.name, e));
      }
    }
  }

  PendingFileDraft _pendingFileOf(String name, Uint8List bytes) =>
      PendingFileDraft(
        name: name,
        mime: AttachmentRepository.mimeTypeFor(name),
        bytes: bytes,
      );

  /// Feature 012 — Mở `MoreActionsMenu` (Tuỳ chọn khác) — gom Bình chọn, Tạo
  /// nhắc hẹn, Gửi danh thiếp, Tin nhắn thoại, Vị trí. Menu neo ngay trên nút
  /// "..." của composer.
  Future<void> _openMoreActions() async {
    await MoreActionsMenu.open(
      context: context,
      anchor: _composerKey.currentState?.moreButtonAnchor,
      onPickContact: _pickAndSendContact,
      onCreateAppointment: _mayUse(_roomSettings.allowMemberCreateNote)
          ? _showCreateAppointmentDialog
          : null,
      onCreateNote: _mayUse(_roomSettings.allowMemberCreateNote)
          ? _showCreateNoteDialog
          : null,
      // Feature 030 — Kho cá nhân: ẩn hẳn bình chọn / nhắc hẹn / ghi chú.
      isSelfStore: _isSelfStore,
      onStartVoiceRecord: () {
        _composerKey.currentState?.startVoiceRecording();
      },
      onShareLocation: _shareLocation,
      onCreatePoll: _mayUse(_roomSettings.allowMemberCreatePoll)
          ? _showCreatePollDialog
          : null,
    );
  }

  /// Mở picker "Gửi từ My Documents" — ô "My Documents" của lưới tiện ích
  /// mobile. Người nhận là chính hội thoại đang mở, phân biệt DM/nhóm theo
  /// [_isRoom] giống mọi nơi khác build recipient trong màn này.
  Future<void> _openMyDocumentsSendSheet() async {
    await showSendFromMyDocumentsSheet(
      context,
      recipientRoomId: _isRoom ? widget.peerId : null,
      recipientUserId: _isRoom ? null : widget.peerId,
    );
  }

  /// Feature Vị trí — lấy GPS hiện tại rồi gửi tin location. Xin quyền định vị
  /// nếu chưa cấp; báo lỗi rõ ràng khi bị từ chối hoặc không lấy được toạ độ.
  Future<void> _shareLocation() async {
    try {
      // GPS tắt thì getCurrentPosition ném LocationServiceDisabledException —
      // báo rõ thay vì hiện nguyên chuỗi exception cho người dùng.
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted)
          _showError(AppLocalizations.of(context)!.locationServiceOff);
        return;
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted)
          _showError(AppLocalizations.of(context)!.locationPermissionNeeded);
        return;
      }
      if (!mounted) return;
      final pos = await showLocationFetchProgress(
        context,
        _resolveCurrentPosition(),
      );
      if (pos == null || !mounted) return; // người dùng bấm Huỷ
      await _sendChatMessage(
        '',
        location: LocationRef(
          latitude: pos.latitude,
          longitude: pos.longitude,
          label: AppLocalizations.of(context)!.currentLocation,
        ),
      );
    } on TimeoutException {
      if (mounted) {
        _showError(AppLocalizations.of(context)!.locationUnavailable);
      }
    } catch (e) {
      if (mounted)
        _showError(
          AppLocalizations.of(context)!.locationFailed(friendlyErrorMessage(e)),
        );
    }
  }

  /// Toạ độ máy vừa có trong khoảng này coi như "vị trí hiện tại" — gửi ngay
  /// thay vì bắt người dùng chờ dò GPS lại từ đầu.
  static const _freshLastKnownPositionAge = Duration(minutes: 1);

  /// Trần chờ GPS: trong nhà có thể không bao giờ bắt được tín hiệu, không đặt
  /// trần thì hộp thoại chờ quay mãi.
  static const _currentPositionTimeout = Duration(seconds: 20);

  Future<Position> _resolveCurrentPosition() async {
    final lastKnown = await _tryGetLastKnownPosition();
    final lastKnownAge = lastKnown == null
        ? null
        : DateTime.now().difference(lastKnown.timestamp);
    if (lastKnownAge != null && lastKnownAge < _freshLastKnownPositionAge) {
      return lastKnown!;
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: _currentPositionTimeout,
      ),
    );
  }

  /// Web không hỗ trợ last-known position (plugin ném lỗi) — coi như không có.
  Future<Position?> _tryGetLastKnownPosition() async {
    if (kIsWeb) return null;
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (_) {
      return null;
    }
  }

  /// Callback gửi tin thoại gắn sẵn hội thoại [target] cho khung soạn của hội
  /// thoại đó. Khung soạn tải bản ghi lên xong mới gọi; trong vài giây ấy người
  /// dùng có thể đã bấm sang hội thoại khác, mà tin thoại phải về đúng nơi nó
  /// được ghi.
  Future<void> Function(Attachment attachment) _voiceSenderTo(
    OutboxTarget target,
  ) =>
      (attachment) => _sendVoiceMessage(attachment, target);

  Future<void> _sendVoiceMessage(
    Attachment attachment,
    OutboxTarget target,
  ) async {
    try {
      await _sendChatMessage('', attachment: attachment, target: target);
    } catch (e) {
      if (mounted) {
        _showError(
          AppLocalizations.of(
            context,
          )!.voiceSendFailed(friendlyErrorMessage(e)),
        );
      }
    }
  }

  Future<void> _showCreateAppointmentDialog() async {
    final myId = _myId;
    if (myId == null) return;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AppointmentDialog(myUserId: myId, isGroup: _isRoom),
    );

    if (result == null) return;

    try {
      final repo = _container.read(appointmentRepositoryProvider);
      // Endpoint trả về đúng thẻ nhắc hẹn vừa tạo — hiện ngay thay vì chờ echo
      // realtime (xem [_appendCreatedMessage]).
      _appendCreatedMessage(
        await repo.createAppointment(
          conversationId: (_isRoom || _isSelfStore) ? widget.peerId : null,
          peerId: (_isRoom || _isSelfStore) ? null : widget.peerId,
          title: result['title'] as String,
          appointmentTime: result['appointmentTime'] as int,
          repeatType: result['repeatType'] as String,
          remindAll: result['remindAll'] as bool,
          assigneeIds: (result['assigneeIds'] as List).cast<String>(),
        ),
      );
    } catch (e) {
      _showError(
        AppLocalizations.of(
          context,
        )!.appointmentCreateFailed(friendlyErrorMessage(e)),
      );
    }
  }

  /// Thẻ nhắc hẹn trong khung chat chỉ có nút "Xem chi tiết"; sửa và huỷ hẹn
  /// nằm trong hộp thoại chi tiết này.
  Future<void> _showAppointmentDetailDialog(Appointment app) async {
    final myId = _myId;
    if (myId == null) return;

    final action = await AppointmentDetailDialog.show(
      context,
      appointment: app,
      myUserId: myId,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case AppointmentDetailAction.edit:
        await _showEditAppointmentDialog(app);
      case AppointmentDetailAction.cancel:
        await _cancelAppointment(app.id);
    }
  }

  Future<void> _showEditAppointmentDialog(Appointment app) async {
    final myId = _myId;
    if (myId == null) return;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AppointmentDialog(
        existingAppointment: app,
        myUserId: myId,
        isGroup: _isRoom,
      ),
    );

    if (result == null) return;

    try {
      final repo = _container.read(appointmentRepositoryProvider);
      await repo.updateAppointment(
        app.id,
        title: result['title'] as String,
        appointmentTime: result['appointmentTime'] as int,
        repeatType: result['repeatType'] as String,
        remindAll: result['remindAll'] as bool,
        assigneeIds: (result['assigneeIds'] as List).cast<String>(),
      );
      _showInfo(AppLocalizations.of(context)!.appointmentUpdated);
    } catch (e) {
      _showError(
        AppLocalizations.of(
          context,
        )!.appointmentUpdateFailed(friendlyErrorMessage(e)),
      );
    }
  }

  Future<void> _cancelAppointment(String appointmentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.cancelAppointment),
        content: Text(AppLocalizations.of(context)!.cancelAppointmentConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              AppLocalizations.of(context)!.skip,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              AppLocalizations.of(context)!.cancelAppointmentShort,
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final repo = _container.read(appointmentRepositoryProvider);
      await repo.cancelAppointment(appointmentId);
      _showInfo(AppLocalizations.of(context)!.appointmentCancelled);
    } catch (e) {
      _showError(
        AppLocalizations.of(
          context,
        )!.appointmentCancelFailed(friendlyErrorMessage(e)),
      );
    }
  }

  /// Thu hồi hàng loạt các tin đang chọn (chỉ tin của mình, DM). Xác nhận trước
  /// vì không thể hoàn tác — tin bị thu hồi với mọi người trong hội thoại. Server
  /// atomic: fail thì giữ nguyên selection cho user thử lại.
  Future<void> _recallSelectedMessages(
    ChatInteractionsNotifier controller,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final selectedIds = ref
        .read(chatInteractionsProvider(_channel))
        .selectedIds;
    final count = selectedIds.length;
    if (count == 0) return;

    final selectedMsgs = _messages
        .where((m) => selectedIds.contains(m.id))
        .toList();
    if (selectedMsgs.any((m) => m.isOlderThan24Hours)) {
      AppToast.show(context, AppLocalizations.of(context)!.recallTooOld);
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.recallSelectedConfirmTitle),
        content: Text(l10n.recallSelectedConfirmBody(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              l10n.cancel,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              l10n.recallSelectedConfirmAction,
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final recalledCount = await controller.recallSelected();
      if (mounted) _showInfo(l10n.recalledMessagesCount(recalledCount));
    } catch (e) {
      if (mounted) _showError(l10n.errRecallFailed(friendlyErrorMessage(e)));
    }
  }

  /// Thu hồi (DM lẫn nhóm) chỉ bật khi MỌI tin đã chọn là của mình và thuộc
  /// loại thu hồi được (giống Zalo — nút mờ khi lẫn tin của người khác, tin đã
  /// thu hồi, hay tin hệ thống / bình chọn / nhắc hẹn / lịch sử cuộc gọi).
  bool _canRecallSelected(ChatInteractionsState interactions) {
    if (interactions.selectedIds.isEmpty) return false;
    final selected = _messages
        .where((m) => interactions.selectedIds.contains(m.id))
        .toList(growable: false);
    return selected.length == interactions.selectedIds.length &&
        selected.every((m) => m.from == _myId && m.isRecallable);
  }

  /// Thanh hành động multi-select — hiển thị ở ĐÁY (chỗ composer) khi ở chế độ
  /// chọn nhiều tin, giống Zalo: Copy · Chia sẻ · Thu hồi · Xoá + nút thoát.
  Widget _buildSelectionActionBar(
    ChatInteractionsState interactions,
    ChatInteractionsNotifier controller,
  ) {
    return SelectionActionBar(
      selectedCount: interactions.selectedIds.length,
      onExit: controller.exitSelection,
      onCopy: () async {
        return _messages
            .where((m) => interactions.selectedIds.contains(m.id))
            .map((m) => m.text)
            .join('\n');
      },
      onForward: () async {
        // Lấy đúng thứ tự ts gốc của tin được chọn → server vẫn tự sort,
        // nhưng truyền ordered để UX preview footer cũng đúng.
        final selected = _messages
            .where((m) => interactions.selectedIds.contains(m.id))
            .toList(growable: false);
        // Backend từ chối CẢ batch nếu lẫn tin không chuyển tiếp được (nhắc
        // hẹn) — lọc trước và nói rõ, thay vì để cả lượt chia sẻ hỏng.
        final forwardable = selected
            .where((m) => m.isForwardable)
            .toList(growable: false);
        if (forwardable.length < selected.length) {
          AppToast.show(
            context,
            AppLocalizations.of(context)!.appointmentCannotForward,
          );
        }
        if (forwardable.isEmpty) return;
        await context.push('/forward', extra: forwardable);
        if (mounted) controller.exitSelection();
      },
      canRecall: _canRecallSelected(interactions),
      onRecall: () => _recallSelectedMessages(controller),
      onDeleteForMe: () async {
        // Chốt danh sách TRƯỚC khi xoá — selection bị dọn ngay sau đó, nhưng
        // nút Hoàn tác vẫn cần đúng những id vừa ẩn.
        final deletedIds = Set<String>.of(interactions.selectedIds);
        try {
          await controller.deleteSelectedForMe();
          if (!mounted) return;
          AppToast.show(
            context,
            AppLocalizations.of(context)!.deletedCountForYou(deletedIds.length),
            actionLabel: AppLocalizations.of(context)!.undo,
            onAction: () async {
              try {
                await controller.undoDeleteForMe(deletedIds);
              } catch (e) {
                if (mounted)
                  _showError(
                    AppLocalizations.of(
                      context,
                    )!.undoFailedWith(friendlyErrorMessage(e)),
                  );
              }
            },
          );
        } catch (e) {
          if (mounted)
            _showError(
              AppLocalizations.of(
                context,
              )!.deleteFailedWith(friendlyErrorMessage(e)),
            );
        }
      },
    );
  }

  /// Feature 012 — Mở `ShareNameCardModal` → chọn 1 liên hệ → snapshot info →
  /// gửi tin contact qua sendDm. Lỗi → snackbar.
  Future<void> _pickAndSendContact() async {
    final UserSummary? picked = await ShareNameCardModal.show(context);
    if (picked == null) return;
    final contact = ContactRef(
      userId: picked.id,
      username: picked.username,
      displayName: picked.displayName,
    );
    try {
      await _sendChatMessage('', contact: contact);
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errCardSendFailed(friendlyErrorMessage(e)));
      }
    }
  }

  /// Feature 011 — Mở `StickerPickerSheet`, on pick gửi tin sticker. Reuse
  /// `sendDm` với `stickerId` (text rỗng, attachment null). Lỗi mạng / 400 →
  /// snackbar. Sau khi send thành công → recordSend vào recent (US3).
  /// Feature 011 — Nhận Sticker trực tiếp từ Unified Picker và gửi đi.
  /// Reuse `sendDm` với `stickerId` (text rỗng, attachment null). Lỗi mạng / 400 →
  /// snackbar. Sau khi send thành công → recordSend vào recent (US3).
  Future<void> _sendStickerDirectly(Sticker sticker) async {
    final myId = _myId;
    if (myId == null) return;
    try {
      await _sendChatMessage('', sticker: sticker);
      await _container
          .read(recentStickerRepositoryProvider)
          .recordSend(myId, sticker.id);
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        _showError(l10n.errStickerSendFailed(friendlyErrorMessage(e)));
      }
    }
  }

  /// Gửi GIF chọn từ tab GIF. Backend tải GIF về kho lưu trữ của hệ thống rồi
  /// trả attachment, nên từ đây trở đi nó đi đúng đường của một tin nhắn ảnh —
  /// xem trước, chuyển tiếp, tải về đều dùng lại cơ chế sẵn có.
  Future<void> _sendGifDirectly(GifItem gif) async {
    try {
      // Server tải GIF về trong vòng gửi của hàng đợi — mất mạng lúc bấm vẫn
      // hiện bong bóng và tự gửi khi có mạng lại.
      await _sendChatMessage('', gifSlug: gif.slug);
    } catch (e) {
      if (mounted) {
        _showError(
          AppLocalizations.of(context)!.gifSendFailed(friendlyErrorMessage(e)),
        );
      }
    }
  }

  Future<void> _send(
    String text, [
    List<ClipboardFile>? pastedFiles,
    // @mention — chỉ áp cho tin text (không kèm file). Composer suy ra từ
    // roomMembers; DM/quick-like để mặc định rỗng.
    List<String> mentionedUserIds = const [],
    bool mentionsAll = false,
    // Feature 040 — định dạng chữ; tệp đầu tiên mang nó cùng chú thích.
    MessageTextFormat? format,
  ]) async {
    final controller = _container.read(
      chatInteractionsProvider(_channel).notifier,
    );
    final replyToId = _container
        .read(chatInteractionsProvider(_channel))
        .replyToId;
    // Nhiều tệp dán được xếp hàng lần lượt: ghim hội thoại đích để cả lô về
    // cùng một nơi.
    final target = _outboxTarget;

    try {
      if (pastedFiles != null && pastedFiles.isNotEmpty) {
        for (int i = 0; i < pastedFiles.length; i++) {
          final file = pastedFiles[i];
          // Tệp đầu mang caption (text) và trích dẫn trả lời, các tệp sau để trống.
          await _sendChatMessage(
            i == 0 ? text : '',
            replyToMessageId: i == 0 ? replyToId : null,
            format: i == 0 ? format : null,
            file: PendingFileDraft(
              name: file.name,
              mime: file.mimeType,
              bytes: file.bytes,
            ),
            target: target,
          );
        }
      } else {
        await _sendChatMessage(
          text,
          replyToMessageId: replyToId,
          mentionedUserIds: mentionedUserIds,
          mentionsAll: mentionsAll,
          format: format,
          target: target,
        );
      }
      controller.cancelReply();
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        // Chỉ còn lỗi cục bộ (chưa có tài khoản, không lưu được hàng đợi): lỗi
        // gửi tới server hiện ngay trên bong bóng tin.
        _showError(l10n.errSendFailed(friendlyErrorMessage(e)));
      }
    }
  }

  /// Feature 033 — Mọi tin soạn trong khung chat đi qua hàng đợi gửi: lưu bền
  /// rồi trả về ngay, bong bóng "Đang gửi" hiện qua [_applyPendingFromOutbox].
  /// Hàng đợi tự tải tệp, tự gửi lại lỗi tạm thời và báo lỗi vĩnh viễn trên
  /// bong bóng (Gửi lại / Xoá) — màn chat không gọi API gửi tin trực tiếp nữa.
  Future<void> _sendChatMessage(
    String text, {
    String? replyToMessageId,
    Attachment? attachment,
    Sticker? sticker,
    ContactRef? contact,
    LocationRef? location,
    List<String> mentionedUserIds = const [],
    bool mentionsAll = false,
    MessageTextFormat? format,
    PendingFileDraft? file,
    String? gifSlug,
    // Hội thoại đích đã ghim từ lúc người dùng thao tác; bỏ trống = hội thoại
    // đang mở. Luồng nào còn bước chờ trước khi tới đây (đọc/nén tệp, tải lên)
    // PHẢI ghim: ở bố cục rộng màn chat này được dùng lại cho hội thoại khác,
    // nên "đang mở" lúc gửi có thể đã là người khác.
    OutboxTarget? target,
  }) async {
    if (_myId == null) return;
    final destination = target ?? _outboxTarget;
    await _container
        .read(messageOutboxProvider.notifier)
        .enqueue(
          OutboxDraft(
            target: destination,
            chatId: destination.conversationId,
            file: file,
            payload: OutboxPayload(
              text: text,
              replyToMessageId: replyToMessageId,
              attachment: attachment,
              sticker: sticker,
              contact: contact,
              location: location,
              mentionedUserIds: mentionedUserIds,
              mentionsAll: mentionsAll,
              format: format,
              gifSlug: gifSlug,
            ),
          ),
        );
    // Tin về hội thoại đã rời đi thì không cuộn khung chat đang hiển thị.
    if (mounted && destination == _outboxTarget) {
      _followNewMessage(fromMe: true);
    }
  }

  OutboxTarget get _outboxTarget {
    final kind = _isSelfStore
        ? OutboxTargetKind.self
        : (_isRoom ? OutboxTargetKind.room : OutboxTargetKind.dm);
    return OutboxTarget(kind, widget.peerId);
  }

  /// Tin chưa gửi còn trong cache là dấu vết của bản trước feature 033 (hàng
  /// đợi mới không ghi tin tạm vào cache): bỏ khỏi hiển thị, nhận vào hàng đợi ở
  /// trạng thái lỗi để người dùng vẫn Gửi lại được, và dọn khỏi cache.
  List<ChatMessage> _confirmedOnly(List<ChatMessage> cached, String chatId) {
    final unsent = cached.where((m) => m.status != MessageStatus.sent).toList();
    if (unsent.isEmpty) return cached;
    unawaited(_adoptLegacyUnsent(unsent, chatId));
    return cached.where((m) => m.status == MessageStatus.sent).toList();
  }

  Future<void> _adoptLegacyUnsent(
    List<ChatMessage> unsent,
    String chatId,
  ) async {
    final outbox = _container.read(messageOutboxProvider.notifier);
    final target = _outboxTarget;
    for (final message in unsent) {
      await outbox.adoptLegacyUnsent(target, chatId, message);
    }
    await _container
        .read(messageRepositoryProvider)
        .dropCachedMessages(chatId, unsent.map((m) => m.id).toSet());
  }

  /// Đồng bộ bong bóng tin chưa gửi của hội thoại đang mở với hàng đợi. Gọi
  /// trong `setState` hoặc trước frame đầu.
  void _applyPendingFromOutbox(OutboxSnapshot snapshot) {
    final myId = _myId;
    if (myId == null) return;
    final entries = snapshot.entriesFor(_outboxTarget);
    final queuedIds = {for (final entry in entries) entry.clientMessageId};
    // Bong bóng tạm không còn trong hàng đợi = đã bị Xoá (tin gửi xong thì
    // _onOutboxDelivered đã thay bằng tin thật trước đó).
    _messages.removeWhere(
      (m) =>
          m.status != MessageStatus.sent &&
          !queuedIds.contains(m.clientMessageId ?? m.id),
    );
    for (final entry in entries) {
      final index = _messages.indexWhere(
        (m) =>
            m.id == entry.clientMessageId ||
            m.clientMessageId == entry.clientMessageId,
      );
      // Tin realtime tới trước phản hồi HTTP: bản đã xác nhận thắng.
      if (index != -1 && _messages[index].status == MessageStatus.sent) {
        continue;
      }
      final bubble = toPendingChatMessage(entry, myId);
      if (index == -1) {
        _seenIds.add(bubble.id);
        _messages.add(bubble);
      } else {
        _messages[index] = bubble;
      }
    }
    _messages.sort(compareTimelineOrder);
  }

  void _onOutboxDelivered(OutboxDelivery delivery) {
    if (!mounted || delivery.target != _outboxTarget) return;
    final message = delivery.message;
    setState(() {
      final index = _messages.indexWhere(
        (m) =>
            m.id == delivery.clientMessageId ||
            m.clientMessageId == delivery.clientMessageId,
      );
      _seenIds.add(message.id);
      if (index == -1) {
        _messages.add(message);
      } else {
        _messages[index] = message;
      }
      _messages.sort(compareTimelineOrder);
    });
  }

  /// Thêm tin đã xác nhận mà vẫn giữ tin chưa gửi ở cuối (FR-028).
  void _addConfirmedMessage(ChatMessage message) {
    var insertAt = _messages.length;
    while (insertAt > 0 &&
        _messages[insertAt - 1].status != MessageStatus.sent) {
      insertAt--;
    }
    _messages.insert(insertAt, message);
  }

  /// Chạm vào tin chưa gửi: Gửi lại / Xoá (FR-014, FR-017).
  Future<void> _openUnsentActions(ChatMessage message) {
    final outbox = _container.read(messageOutboxProvider.notifier);
    final clientMessageId = message.clientMessageId ?? message.id;
    final entry = _container
        .read(messageOutboxProvider)
        .entryOf(clientMessageId);
    return showUnsentMessageActions(
      context,
      message: message,
      reason: entry?.failureMessage,
      onRetry: () => outbox.retry(clientMessageId),
      onDiscard: () => outbox.discard(clientMessageId),
    );
  }

  /// Pre-compute list các "item" trộn — date separator, bubble, pin event chip.
  /// Tách ra để khi build() rebuild vì lý do khác (vd banner realtime đổi)
  /// vẫn rẻ. `hiddenIds` được lọc ngay đầu vào nên cluster/date-separator tính
  /// đúng trên các tin còn lại sau khi xoá-chỉ-mình.
  ///
  /// Cluster head/tail tính dựa vào prev/next **message** trong merged list:
  /// nếu giữa 2 tin cùng người có pin event chen vào → cluster vẫn không break
  /// vì pin event là system message độc lập (không thuộc về ai trong cluster).
  Key _keyForChatItem(ChatItem item) {
    if (item.isDateSep) {
      return ValueKey('date_sep_${item.dateLabel}');
    }
    if (item.isUnreadDivider) {
      return ValueKey('unread_divider_${item.unreadDividerCount}');
    }
    if (item.isPinEvent) {
      return ValueKey('pin_event_${item.pinEvent!.id}');
    }
    if (item.isAlbum) {
      // Cụm ảnh KHÔNG mượn GlobalKey của tin nào: mỗi ô trong lưới đã giữ key
      // của tin nó đại diện (để nhảy tới đúng ảnh), một GlobalKey không thể
      // gắn ở hai chỗ.
      return ValueKey('album_${item.albumMessages!.first.id}');
    }
    if (item.isAlbumHeader) {
      return ValueKey('album_header_${item.message!.id}');
    }
    final m = item.message!;
    if (m.contentType == 'system') {
      return ValueKey('system_msg_${m.id}');
    }
    return _messageKeys.putIfAbsent(m.id, () => GlobalKey());
  }

  List<ChatItem> _buildItems(Set<String> hiddenIds) {
    final cached = _itemsCache;
    if (cached != null &&
        _itemsCacheMessagesRevision == _messages.revision &&
        _itemsCachePinEventsRevision == _pinEvents.revision &&
        _itemsCacheMyId == _myId &&
        _itemsCacheUnreadAnchorId == _firstUnreadAnchorId &&
        setEquals(_itemsCacheHiddenIds, hiddenIds)) {
      return cached;
    }
    final items = _computeItems(hiddenIds);
    _itemsCache = items;
    _itemsCacheMessagesRevision = _messages.revision;
    _itemsCachePinEventsRevision = _pinEvents.revision;
    _itemsCacheMyId = _myId;
    _itemsCacheUnreadAnchorId = _firstUnreadAnchorId;
    _itemsCacheHiddenIds = Set.of(hiddenIds);
    return items;
  }

  List<ChatItem> _computeItems(Set<String> hiddenIds) {
    // Feature 014 — Trong ROOM, nếu lịch sử CHỈ có duy nhất tin SYSTEM
    // "Nhóm đã được tạo" (welcome) → coi như empty để render welcome card
    // hướng dẫn (giống Zalo). Khi có tin user thực sự → vẫn render tin
    // SYSTEM dạng pill bình thường.
    final nonHidden = _messages.where((m) => !hiddenIds.contains(m.id));
    final hasOnlyWelcomeSystem =
        _isRoom &&
        _messages.length == 1 &&
        _messages.first.contentType == 'system';
    final visible = (hasOnlyWelcomeSystem ? <ChatMessage>[] : nonHidden).toList(
      growable: false,
    );

    // Merge messages + pin events theo ts asc. Pin event tie với message
    // cùng ts → đặt sau (để chip hiện sau khi tin gốc đã xuất hiện).
    // Không dùng sentinel max-int vì Flutter web compile bitwise sang JS
    // 32-bit (1 << 62 không phải Long.MAX_VALUE) — branch theo biên trực tiếp.
    final merged = <_MergedEntry>[];
    int mi = 0, pi = 0;
    while (mi < visible.length || pi < _pinEvents.length) {
      final takeMessage =
          mi < visible.length &&
          (pi >= _pinEvents.length || visible[mi].ts <= _pinEvents[pi].ts);
      if (takeMessage) {
        merged.add(_MergedEntry.message(visible[mi]));
        mi++;
      } else {
        merged.add(_MergedEntry.pinEvent(_pinEvents[pi]));
        pi++;
      }
    }

    // Tin cuối cùng do mình gửi → đánh dấu để hiện "Đã gửi" (mock).
    int? lastMyMergedIndex;
    for (int i = merged.length - 1; i >= 0; i--) {
      final m = merged[i].message;
      if (m != null && m.from == _myId) {
        lastMyMergedIndex = i;
        break;
      }
    }

    final out = <ChatItem>[];
    DateTime? prevDayKey;
    for (int i = 0; i < merged.length; i++) {
      final entry = merged[i];
      final dt = entry.dateTime;
      final dayKey = DateTime(dt.year, dt.month, dt.day);
      if (prevDayKey == null || prevDayKey != dayKey) {
        out.add(ChatItem.dateSep(formatDateSeparator(dt)));
        prevDayKey = dayKey;
      }

      if (entry.pinEvent != null) {
        out.add(ChatItem.pinEvent(entry.pinEvent!));
        continue;
      }

      final m = entry.message!;

      // Nhiều ảnh gửi liền nhau → một khối lưới thay vì từng bong bóng rời
      // (kiểu Zalo). Cụm luôn nằm gọn trong một ngày nên không cắt ngang date
      // separator.
      final album = _collectAlbum(merged, i);
      final lastIndex = album == null ? i : i + album.length - 1;

      // Vạch ngăn "Tin nhắn chưa đọc" chèn ngay TRÊN tin chưa đọc đầu tiên khi
      // mở hội thoại. Chỉ khớp một lần (anchor id là duy nhất). Album: vạch
      // nằm trên cả cụm dù tin chưa đọc đầu tiên là ảnh thứ mấy trong đó —
      // không chẻ lưới ra được.
      final anchorId = _firstUnreadAnchorId;
      final hitsUnreadAnchor =
          anchorId != null &&
          (album == null
              ? m.id == anchorId
              : album.any((image) => image.id == anchorId));
      if (hitsUnreadAnchor) {
        out.add(ChatItem.unreadDivider(_pendingUnreadCount));
      }

      final last = album?.last ?? m;
      final prevMsg = _prevMessageIn(merged, i);
      final nextMsg = _nextMessageIn(merged, lastIndex);
      final isClusterHead =
          prevMsg == null || !belongsToSameCluster(prevMsg, m, _clusterGap);
      final isClusterTail =
          nextMsg == null || !belongsToSameCluster(last, nextMsg, _clusterGap);
      final isLastFromMe =
          lastMyMergedIndex != null &&
          lastMyMergedIndex >= i &&
          lastMyMergedIndex <= lastIndex;

      final hasAlbumHeader = album != null && albumNeedsHeader(album.first);
      if (hasAlbumHeader) {
        out.add(
          ChatItem.albumHeader(album.first, isClusterHead: isClusterHead),
        );
      }

      out.add(
        album == null
            ? ChatItem.bubble(
                m,
                isClusterHead: isClusterHead,
                isClusterTail: isClusterTail,
                isLastFromMe: isLastFromMe,
              )
            : ChatItem.album(
                album,
                // Tên và avatar đầu cụm đã nằm ở bong bóng lời nhắn phía trên.
                isClusterHead: isClusterHead && !hasAlbumHeader,
                isClusterTail: isClusterTail,
                isLastFromMe: isLastFromMe,
              ),
      );
      i = lastIndex;
    }
    return out;
  }

  /// Chuỗi tin ảnh gộp được thành album, bắt đầu tại [start]. Trả `null` khi
  /// tin ở đó không mở đầu được một cụm (ảnh lẻ, tin thường…).
  ///
  /// Chỉ gộp các entry tin nhắn **liền kề nhau**: một pin event chen vào giữa
  /// là một dòng riêng trong khung chat, nuốt nó vào lưới sẽ làm mốc ghim nhảy
  /// sai chỗ.
  static List<ChatMessage>? _collectAlbum(
    List<_MergedEntry> merged,
    int start,
  ) {
    final first = merged[start].message;
    if (first == null || !canStartAlbum(first)) return null;

    final album = <ChatMessage>[first];
    for (int j = start + 1; j < merged.length; j++) {
      final next = merged[j].message;
      if (next == null || !canJoinAlbum(album.last, next)) break;
      album.add(next);
    }
    return album.length >= kAlbumMinImages ? album : null;
  }

  static ChatMessage? _prevMessageIn(List<_MergedEntry> merged, int from) {
    for (int j = from - 1; j >= 0; j--) {
      final m = merged[j].message;
      if (m != null) return m;
    }
    return null;
  }

  static ChatMessage? _nextMessageIn(List<_MergedEntry> merged, int from) {
    for (int j = from + 1; j < merged.length; j++) {
      final m = merged[j].message;
      if (m != null) return m;
    }
    return null;
  }

  String get _displayName {
    final l10n = AppLocalizations.of(context)!;
    // Feature 030 — Nhãn kho do client giữ (server trả name = null).
    if (_isSelfStore) return MyDocumentsIdentity.title;
    if (_isRoom) {
      final r = _roomName;
      if (r != null && r.isNotEmpty) return r;
      return l10n.groupChat;
    }
    // Check conversations list first to use the latest nickname/display name immediately.
    final conversations = ref.read(conversationsProvider).valueOrNull;
    if (conversations != null) {
      for (final c in conversations) {
        if (c.peer?.id == widget.peerId) {
          final name = c.peer?.displayName;
          if (name != null && name.trim().isNotEmpty) {
            return name;
          }
        }
      }
    }
    if (_peerDisplayName != null && _peerDisplayName!.trim().isNotEmpty) {
      return _peerDisplayName!;
    }
    return widget.peerDisplayName?.trim().isNotEmpty == true
        ? widget.peerDisplayName!
        : widget.peerId;
  }

  String get _presenceText {
    final l10n = AppLocalizations.of(context)!;
    if (_isRoom) {
      return _roomMemberCount > 0
          ? l10n.membersCount(_roomMemberCount)
          : l10n.group;
    }
    if (_connState == CentrifugoState.connecting) {
      return l10n.connectingWithDots;
    } else if (_connState == CentrifugoState.failed) {
      return l10n.disconnected;
    } else if (_connState == CentrifugoState.disconnected) {
      return l10n.inactive;
    }

    // select() để presence của user khác không rebuild cả ChatScreen.
    final peerPresence = ref.watch(
      userPresenceProvider.select(
        (presence) => presence.presenceOf(widget.peerId),
      ),
    );
    return presenceLabel(
      peerPresence,
      l10n,
      serverNow: ref.read(userPresenceProvider.notifier).serverNow,
    );
  }

  /// Mở MediaViewer ở chế độ gallery. `messageId` = ảnh đang được tap.
  ///
  /// Danh sách khởi tạo lấy từ phần lịch sử khung chat đang giữ nên hiện được
  /// ngay, và có cả ảnh vừa gửi chưa kịp vào kho. Nhưng lịch sử chỉ là một lát
  /// cắt gần đây: nếu dừng ở đó thì danh sách bên trái viewer khuyết ảnh cũ
  /// một cách khó hiểu (người xem tưởng viewer lọc theo loại tin). Vì vậy
  /// viewer được cấp thêm [_loadConversationMediaPage] để tự bồi cho đủ TOÀN
  /// BỘ ảnh/video của hội thoại.
  void _openImageGallery(ChatMessage tapped) {
    final youLabel = AppLocalizations.of(context)!.you;
    final hiddenIds = _container
        .read(chatInteractionsProvider(_channel))
        .locallyDeletedIds;
    final items = <MediaGalleryItem>[];
    for (final m in _messages) {
      if ((m.contentType != 'image' && m.contentType != 'video') ||
          m.attachment == null ||
          // Tệp còn đang tải lên thì chưa có gì để mở.
          m.attachment!.url.isEmpty ||
          m.isRecalled ||
          // Ảnh đã "xoá ở phía tôi" không còn trong khung chat thì cũng không
          // được nằm trong danh sách ảnh của khung chat đó.
          hiddenIds.contains(m.id)) {
        continue;
      }
      items.add(
        _galleryItemOf(
          messageId: m.id,
          senderId: m.from,
          attachment: m.attachment!,
          ts: m.dateTime,
          youLabel: youLabel,
        ),
      );
    }
    items.sort((a, b) => b.ts.compareTo(a.ts));
    final idx = items.indexWhere((e) => e.messageId == tapped.id);
    if (idx < 0) return;
    final myId = _myId;
    openMediaViewer(
      context,
      MediaViewerOpenRequest(
        items: items,
        initialIndex: idx,
        headerTitle: _displayName,
        peerId: widget.peerId,
        loadPage: (before) => _loadConversationMediaPage(before, youLabel),
        // Cùng đường "nhảy tới tin" với tìm kiếm / thanh ghim: viewer đã tự
        // đóng, ở đây chỉ cần cuộn tới tin và phủ dải sáng.
        onViewOriginalMessage: _applyHighlight,
        // Kho lưu trữ mở cùng viewer này nhưng không có ngữ cảnh hội thoại nên
        // không truyền phần cảm xúc — ở đó viewer chỉ để xem.
        reactions: myId == null
            ? null
            : MediaViewerReactions(
                channel: _channel,
                myUserId: myId,
                usersOf: (messageId) => _reactionUsersOf(
                  _container
                      .read(chatInteractionsProvider(_channel))
                      .messageReactions[messageId],
                ),
              ),
      ),
    );
  }

  /// Số ảnh xin mỗi lần bồi cho trình xem — bằng trần một trang của
  /// `GET /api/conversations/{id}/media`.
  static const int _galleryPageSize = 50;

  /// Một mục ảnh/video cho trình xem, đã gắn danh tính người gửi.
  ///
  /// [youLabel] truyền vào thay vì đọc `AppLocalizations` tại chỗ: hàm này còn
  /// chạy trong lúc trình xem đang mở (nạp trang kho), khi đó dùng `context`
  /// của khung chat là không chắc chắn.
  MediaGalleryItem _galleryItemOf({
    required String messageId,
    required String senderId,
    required Attachment attachment,
    required DateTime ts,
    required String youLabel,
  }) {
    final isMe = senderId == _myId;
    final member = _isRoom ? _roomMembers[senderId] : null;
    return MediaGalleryItem(
      messageId: messageId,
      senderId: senderId,
      // Trong nhóm, mỗi ảnh có thể của một người khác — lấy tên/ảnh của chính
      // người gửi, không phải tên hội thoại.
      senderName: isMe ? youLabel : (member?.displayName ?? _displayName),
      senderAvatar: isMe
          ? ref.read(meProvider).valueOrNull?.avatar
          : (member?.avatar ?? (_isRoom ? null : _peerAvatar)),
      attachment: attachment,
      ts: ts,
    );
  }

  /// Một trang kho ảnh/video của hội thoại, mới → cũ, cho trình xem ảnh.
  ///
  /// Kho là nguồn đầy đủ và đã loại sẵn tin thu hồi / đã xoá / ẩn với người
  /// xem. Không lấy được conversationId (info chưa về, mạng lỗi) thì trả trang
  /// rỗng: trình xem vẫn chạy với những ảnh lấy từ lịch sử.
  Future<MediaGalleryPage> _loadConversationMediaPage(
    DateTime? before,
    String youLabel,
  ) async {
    final active = _container.read(activePeerStateProvider);
    final conversationId = active?.conversationId ?? '';
    if (active?.peerId != widget.peerId || conversationId.isEmpty) {
      return const MediaGalleryPage(items: []);
    }
    final page = await _container
        .read(mediaRepositoryProvider)
        .listConversationMedia(
          conversationId,
          limit: _galleryPageSize,
          before: before,
        );
    return MediaGalleryPage(
      items: [
        for (final media in page.items)
          _galleryItemOf(
            messageId: media.messageId,
            senderId: media.senderId,
            attachment: Attachment(
              url: media.url,
              mime: media.mime ?? (media.isVideo ? 'video/*' : 'image/*'),
              size: 0,
              width: media.width,
              height: media.height,
              durationMs: media.durationMs,
            ),
            ts: media.createdAt,
            youLabel: youLabel,
          ),
      ],
      nextBefore: page.nextBefore,
    );
  }

  ChatMessage? _findMessage(String id) {
    for (final m in _messages) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Tham chiếu trích dẫn để vẽ panel quote trong bubble trả lời.
  ///
  /// Snippet là ảnh chụp do server lưu tại lúc gửi. Tin gửi trước khi server
  /// biết mô tả tin không-có-text có snippet rỗng — panel khi đó chỉ là một khối
  /// xám câm. Vá tại chỗ hiển thị: tra tin gốc trong lịch sử đã nạp để lấy nhãn
  /// loại; không tra được thì ít nhất cũng nói đây là một tin phương tiện.
  ReplyToRef? _quoteRefOf(ChatMessage message) {
    final ref = message.replyTo;
    if (ref == null || ref.isRecalled) return ref;
    if ((ref.snippet ?? '').trim().isNotEmpty) return ref;
    final quoted = _findMessage(ref.messageId);
    return ref.copyWith(
      snippet: quoted?.previewSnippet ?? contentTypeSnippet(''),
    );
  }

  /// Trích đoạn một dòng cho khung "đang trả lời". Tin không có text (ảnh, file,
  /// sticker…) vẫn phải mô tả được, nếu không khung chỉ hiện tên người gửi trên
  /// một dòng trống.
  ///
  /// Nội dung tin lưu lượt nhắc dạng `<@userId>`; khung này là `Text` thuần nên
  /// phải tự dịch sang `@Tên` — không dịch thì người dùng thấy nguyên id thô.
  /// Cắt SAU khi dịch để độ dài đo trên đúng phần chữ hiển thị.
  String _previewOf(ChatMessage m) {
    final preview = resolveMentionsToPlainText(
      m.previewSnippet,
      _roomMemberList,
    );
    return preview.length > 80 ? '${preview.substring(0, 80)}…' : preview;
  }

  /// Merge tin từ server vào [_messages] mà KHÔNG xoá tin optimistic đang chờ
  /// gửi: tin nào khớp `clientMessageId` thì thay tại chỗ (giữ đúng vị trí đã
  /// hiển thị), còn lại thì thêm mới nếu chưa có.
  ///
  /// Gọi bên trong `setState`. Trước đây logic này được chép ở 4 chỗ (bootstrap
  /// và reconnect, mỗi chỗ một lần cho history và một lần cho pins).
  void _mergePreservingOptimistic(
    Iterable<ChatMessage> incoming, {
    bool replaceExisting = true,
  }) {
    mergeIncomingMessages(
      current: _messages,
      seenIds: _seenIds,
      incoming: incoming,
      replaceExisting: replaceExisting,
    );
  }

  /// Tên hiển thị của một người trong hội thoại đang mở.
  ///
  /// Điểm dễ sai: `_displayName` là tên ĐỐI PHƯƠNG với DM nhưng là tên NHÓM với
  /// nhóm — dùng thẳng nó cho nhóm sẽ ra "Nhóm ABC đã ghim một tin nhắn".
  /// [senderNameFromServer] là `senderName` server gắn kèm tin nhắn nhóm, ưu
  /// tiên dùng vì người gửi có thể đã rời nhóm nên không còn trong [_roomMembers].
  String _participantLabel(String userId, {String? senderNameFromServer}) {
    if (userId == _myId) return AppLocalizations.of(context)!.you;
    if (_isRoom) {
      return senderNameFromServer ??
          _roomMembers[userId]?.displayName ??
          userId;
    }
    return _displayName;
  }

  /// Băng ghim đầu khung chat = ghi chú đã ghim (feature 027) + tin nhắn đã
  /// ghim (feature 025).
  ///
  /// Ghi chú đứng trước vì nó là nội dung "chốt" của hội thoại, không trôi theo
  /// dòng tin như tin ghim. Tin ghim giữ nguyên thứ tự `pinnedAt` giảm dần; tin
  /// chưa có trong `_messages` (chưa load thêm) bị bỏ qua để banner không có
  /// hàng trống — thực tế ít gặp vì bootstrap đã merge pins vào.
  List<PinnedItem> _buildPinnedItems(ChatInteractionsState interactions) {
    final out = <PinnedItem>[];
    for (final note in _pinnedNotes) {
      out.add(PinnedItem.note(id: note.id, text: note.content));
    }
    if (interactions.pins.isEmpty) return out;
    final byId = {for (final m in _messages) m.id: m};
    for (final id in interactions.pinnedIdsByRecency()) {
      final msg = byId[id];
      if (msg == null) continue;
      // Tin ghim mang bình chọn / nhắc hẹn hiện như mục riêng của loại đó, lấy
      // câu hỏi hoặc tiêu đề làm nội dung — `msg.text` của hai loại này vốn rỗng.
      final poll = msg.poll;
      final appointment = msg.appointment;
      out.add(switch ((poll, appointment)) {
        (final p?, _) => PinnedItem.poll(id: msg.id, text: p.question),
        (_, final a?) => PinnedItem.appointment(id: msg.id, text: a.title),
        _ => PinnedItem.message(
          id: msg.id,
          senderLabel: _participantLabel(
            msg.from,
            senderNameFromServer: msg.senderName,
          ),
          text: msg.text,
        ),
      });
    }
    return out;
  }

  /// Ghi chú đang ghim của hội thoại — nguồn cho băng ghim. Nạp riêng vì ghi
  /// chú không đi qua `chatInteractionsProvider` (không phải tin nhắn).
  List<Note> _pinnedNotes = const [];

  Future<void> _reloadPinnedNotes() async {
    try {
      final notes = await _container
          .read(noteRepositoryProvider)
          .list(
            conversationId: _isRoom ? widget.peerId : null,
            peerId: _isRoom ? null : widget.peerId,
          );
      if (!_isStateActive) return;
      setState(() {
        _pinnedNotes = notes.where((note) => note.pinned).toList();
      });
    } catch (_) {
      // Băng ghim thiếu ghi chú không đáng chặn khung chat — lần mở bảng tin
      // hoặc sự kiện `note.*` kế tiếp sẽ thử lại.
    }
  }

  /// Feature 027 — tạo ghi chú thẳng từ menu "..." của composer, không phải mở
  /// bảng tin hội thoại.
  ///
  /// Backend lưu tin hệ thống "đã tạo ghi chú" rồi mới phát realtime, nên nạp
  /// lại lịch sử là cách duy nhất thấy nó ngay mà không phụ thuộc echo realtime
  /// (endpoint tạo ghi chú trả `Note`, không trả tin nhắn để chèn tại chỗ như
  /// bình chọn / nhắc hẹn). `_reloadHistory` merge nên không mất tin đang gửi
  /// dở, và tiện thể nạp lại băng ghim.
  Future<void> _showCreateNoteDialog() async {
    final draft = await showNoteEditor(context);
    if (draft == null || !mounted) return;
    try {
      await _container
          .read(noteRepositoryProvider)
          .create(
            conversationId: _isRoom ? widget.peerId : null,
            peerId: _isRoom ? null : widget.peerId,
            content: draft.content,
            pinned: draft.pinned,
          );
      await _reloadHistory();
    } catch (e) {
      if (mounted)
        _showError(
          AppLocalizations.of(
            context,
          )!.noteCreateFailed(friendlyErrorMessage(e)),
        );
    }
  }

  /// Bỏ ghim ghi chú ngay từ băng ghim. Danh sách tự nạp lại qua `note.updated`,
  /// nhưng gọi thẳng cho phản hồi tức thì khi realtime chậm.
  Future<void> _unpinNoteFromBanner(String noteId) async {
    try {
      await _container.read(noteRepositoryProvider).setPinned(noteId, false);
      await _reloadPinnedNotes();
    } catch (e) {
      if (mounted)
        _showError(
          AppLocalizations.of(
            context,
          )!.noteUnpinFailed(friendlyErrorMessage(e)),
        );
    }
  }

  /// Chạm vào ghi chú trong băng ghim → mở hộp thoại xem ghi chú (chỉ đọc,
  /// kèm sao chép). Bấm "Sửa" trong đó thì mở tiếp trình soạn thảo.
  Future<void> _openNoteFromBanner(String noteId) async {
    Note? note;
    for (final candidate in _pinnedNotes) {
      if (candidate.id == noteId) {
        note = candidate;
        break;
      }
    }
    if (note == null) return;

    final action = await showNoteViewer(
      context,
      note: note,
      canEdit: note.creatorId == _myId,
    );
    if (action != NoteViewAction.edit || !mounted) return;

    final draft = await showNoteEditor(
      context,
      initialContent: note.content,
      initialPinned: note.pinned,
    );
    if (draft == null) return;
    try {
      await _container
          .read(noteRepositoryProvider)
          .applyDraft(note, content: draft.content, pinned: draft.pinned);
      await _reloadPinnedNotes();
    } catch (e) {
      if (mounted)
        _showError(
          AppLocalizations.of(context)!.noteEditFailed(friendlyErrorMessage(e)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ActivePeer?>(
      activePeerStateProvider,
      _restoreActivePeerIfCleared,
    );
    // Khi cửa sổ được focus trở lại: flush read receipt cho tin đã đến lúc chạy
    // nền (đã bị chặn trong _sendReadReceipt). Cần cho desktop — đặc biệt Windows
    // nơi AppLifecycleState không đổi theo focus nên didChangeAppLifecycleState
    // không kích hoạt markRead.
    ref.listen<AppLifecycleState>(focusTrackerProvider, (previous, next) {
      if (next == AppLifecycleState.resumed) {
        _sendReadReceipt();
        unawaited(_catchUpLatestMessages());
      }
    });
    ref.listen<OutboxSnapshot>(messageOutboxProvider, (previous, next) {
      if (!mounted) return;
      setState(() => _applyPendingFromOutbox(next));
    });

    if (_myId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // Tên đối phương ở tiêu đề đọc từ danh sách hội thoại bằng `read`, nên đổi
    // tên gợi nhớ không tự kéo khung chat vẽ lại. Theo dõi số thế hệ ở đây là
    // cách rẻ nhất để tiêu đề đổi ngay, thay vì watch cả danh sách hội thoại
    // (mỗi tin nhắn mới bất kỳ cũng sẽ làm khung chat dựng lại).
    ref.watch(nicknameRevisionProvider);

    final roomInfo = _isRoom
        ? ref.watch(roomInfoProvider(widget.peerId)).valueOrNull
        : null;
    final roomMembers = _isRoom
        ? ref.watch(roomMembersProvider(widget.peerId)).valueOrNull
        : null;
    // Avatar của chính mình — dùng cho card "Trạng thái tin nhắn" khi tin là
    // của mình (bong bóng thường không hiển thị avatar self nên không có sẵn).
    final myAvatar = ref.watch(meProvider).valueOrNull?.avatar;

    if (roomInfo != null) {
      _roomName = roomInfo.name;
      _roomMemberCount = roomInfo.memberCount;
      _roomAvatar = roomInfo.avatar;
      _roomCreatedBy = roomInfo.createdBy;
    }
    if (roomMembers != null && roomMembers.isNotEmpty) {
      _roomMemberCount = roomMembers.length;
      _roomMembers
        ..clear()
        ..addEntries(roomMembers.map((m) => MapEntry(m.userId, m)));
      _roomMemberList = roomMembers;

      for (final m in roomMembers) {
        if (m.lastReadMessageId != null && m.lastReadMessageTs != null) {
          final existing = _membersReadPositions[m.userId];
          if (existing == null || m.lastReadMessageTs! > existing.ts) {
            _membersReadPositions[m.userId] = (
              messageId: m.lastReadMessageId!,
              ts: m.lastReadMessageTs!,
            );
          }
        }
      }
    }

    // select() chỉ lấy avatar/tên/số thành viên của HỘI THOẠI ĐANG MỞ —
    // tin nhắn đến ở hội thoại khác (đổi lastMessage/unread của conversation
    // khác) không rebuild ChatScreen. Record so sánh cấu trúc, Avatar có `==`.
    final currentSummary = ref.watch(
      conversationsProvider.select((asyncList) {
        final list = asyncList.valueOrNull;
        if (list == null) return null;
        for (final c in list) {
          if (c.chatKey == widget.peerId) {
            return (
              avatar: c.avatar,
              peerDisplayName: c.peer?.displayName,
              roomName: c.name,
              memberCount: c.memberCount,
            );
          }
        }
        return null;
      }),
    );
    Avatar? dmAvatar;
    if (currentSummary != null) {
      if (_isRoom) {
        // Nhóm: roomInfoProvider luôn phải đợi mạng nên ở frame đầu
        // _roomAvatar/_roomName có thể chưa có → header hiện chữ cái trong khi
        // nội dung đã render từ cache. Danh sách hội thoại đã có sẵn (cache
        // đồng bộ, đã hiển thị) → dùng ngay để avatar/tên nhóm xuất hiện CÙNG
        // LÚC với nội dung. roomInfo khi về sẽ ghi đè bằng dữ liệu mới nhất.
        _roomAvatar ??= currentSummary.avatar;
        final roomName = currentSummary.roomName;
        if ((_roomName == null || _roomName!.isEmpty) &&
            roomName != null &&
            roomName.trim().isNotEmpty) {
          _roomName = roomName;
        }
        if (_roomMemberCount == 0 && currentSummary.memberCount != null) {
          _roomMemberCount = currentSummary.memberCount!;
        }
      } else {
        dmAvatar = currentSummary.avatar;
        final peerName = currentSummary.peerDisplayName;
        if (peerName != null && peerName.trim().isNotEmpty) {
          _peerDisplayName = peerName;
        }
        if (currentSummary.avatar != null) {
          _peerAvatar = currentSummary.avatar;
        }
      }
    }

    // Xóa lịch sử trò chuyện (kiểu Zalo): khi user xóa lịch sử hội thoại này —
    // từ danh sách trên cùng máy hoặc từ thiết bị khác — signal khớp peerId →
    // xóa sạch tin đang hiển thị. Tin mới sau đó vẫn nhận realtime bình thường.
    ref.listen<({String cacheId, int at})?>(historyClearedSignalProvider, (
      prev,
      next,
    ) {
      if (next != null && next != prev && next.cacheId == widget.peerId) {
        _applyHistoryCleared();
      }
    });

    ref.listen<({String cacheId, int at})?>(conversationDeletedSignalProvider, (
      prev,
      next,
    ) {
      if (next != null && next != prev && next.cacheId == widget.peerId) {
        if (mounted) {
          context.go('/conversations');
        }
      }
    });

    // "Xoá ở phía tôi" / hoàn tác từ thiết bị khác của chính mình → đồng bộ
    // danh sách đang hiển thị. Máy vừa thao tác cũng nhận event này, nhưng
    // state đã đúng sẵn nên áp lại là no-op.
    ref.listen<
      ({String cacheId, Set<String> messageIds, bool hidden, int at})?
    >(messagesHiddenSignalProvider, (prev, next) {
      if (next == null || next == prev || next.cacheId != widget.peerId) {
        return;
      }
      _container
          .read(chatInteractionsProvider(_channel).notifier)
          .applyServerHidden(next.messageIds, hidden: next.hidden);
      // Hoàn tác: tin có thể đã rời `_messages` (vd đồng bộ ở máy khác) nên
      // nạp lại trang đầu để chắc chắn nó quay về đúng vị trí.
      if (!next.hidden) unawaited(_reloadHistoryHead());
    });

    // Style Zalo — bắt đầu trả lời tin của người khác trong NHÓM → tự chèn
    // `@Tên ` vào ô soạn (tắt được trong Cài đặt). Listen ở đây để phủ mọi
    // điểm vào của reply (nút hover lẫn context menu).
    ref.listen<ChatInteractionsState>(chatInteractionsProvider(_channel), (
      prev,
      next,
    ) {
      final replyToId = next.replyToId;
      if (replyToId == null || replyToId == prev?.replyToId) return;
      if (!_isRoom) return;
      if (!ref.read(appSettingsProvider).autoMentionOnReply) return;
      final replied = _findMessage(replyToId);
      if (replied == null || replied.from == _myId) return;
      final senderName = _roomMembers[replied.from]?.displayName;
      if (senderName == null) return;
      _composerKey.currentState?.insertReplyMention(
        userId: replied.from,
        displayName: senderName,
      );
    });

    // Feature 018 — Lắng nghe search-jump: khi có result được click ở
    // ChatSearchPane, provider sẽ set messageId → ChatScreen scroll tới.
    ref.listen<MessageHighlight?>(highlightedMessageIdProvider, (prev, next) {
      if (next != null && next != prev && next.peerId == widget.peerId) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_isStateActive) {
            _applyHighlight(next.messageId);
          }
        });
      }
    });

    // Clean up search state when search is closed or request focus when search is opened
    ref.listen<bool>(chatSearchOpenProvider, (prev, next) {
      if (prev == true && next == false) {
        ref.read(chatSearchProvider(widget.peerId).notifier).clearAll();
        ref.read(activeSearchIndexProvider(widget.peerId).notifier).state = -1;
        _searchController.clear();
      } else if (prev != true && next == true) {
        // Feature 030 — Tìm kiếm chạy trên dòng thời gian, không trên lưới nội
        // dung: mở tìm kiếm khi đang ở tab "Ảnh" mà giữ nguyên tab thì gõ xong
        // không có chỗ nào hiện kết quả.
        if (_selfStoreTab != MyDocumentsTab.all) {
          setState(() => _selfStoreTab = MyDocumentsTab.all);
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_isStateActive) {
            _searchFocusNode.requestFocus();
          }
        });
      }
    });

    // Auto-jump to the first result on mobile search results change
    ref.listen<AsyncValue<ChatSearchState>>(chatSearchProvider(widget.peerId), (
      prev,
      next,
    ) {
      final state = next.valueOrNull;
      if (state != null &&
          state.query.trim().isNotEmpty &&
          state.results.isNotEmpty) {
        final activeIndex = ref.read(activeSearchIndexProvider(widget.peerId));
        final prevQuery = prev?.valueOrNull?.query;
        if (prevQuery != state.query ||
            activeIndex == -1 ||
            activeIndex >= state.results.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_isStateActive) {
              ref
                      .read(activeSearchIndexProvider(widget.peerId).notifier)
                      .state =
                  0;
              _applyHighlight(state.results[0].messageId);
            }
          });
        }
      }
    });
    final bgKey = ref.watch(chatBackgroundProvider(widget.peerId));
    final interactions = ref.watch(chatInteractionsProvider(_channel));
    final controller = ref.read(chatInteractionsProvider(_channel).notifier);
    final items = _buildItems(interactions.locallyDeletedIds);
    _dateLabelsInOrder = [
      for (final item in items)
        if (item.isDateSep) item.dateLabel!,
    ];
    final pinnedItems = _buildPinnedItems(interactions);
    // Tự thu gọn khi không còn lý do mở rộng (chỉ còn 0–1 tin).
    final bannerExpanded = _pinnedListExpanded && pinnedItems.length > 1;

    final Map<String, List<RoomMember>> messageReaders = {};
    // Mốc xa nhất mà người khác đã xem tới: mọi tin của mình tới mốc này hiện
    // ✓✓ (kiểu Viber), không chỉ tin cuối cùng được xem.
    final seenUpToTs = _membersReadPositions.entries
        .where((entry) => entry.key != _myId)
        .map((entry) => entry.value.ts)
        .fold<int?>(null, (max, ts) => max == null || ts > max ? ts : max);
    if (_isRoom) {
      if (roomMembers != null) {
        for (final member in roomMembers) {
          if (member.userId == _myId) continue;
          final pos = _membersReadPositions[member.userId];
          if (pos == null) continue;

          ChatMessage? lastReadMsg;
          for (int i = _messages.length - 1; i >= 0; i--) {
            final m = _messages[i];
            if (m.ts <= pos.ts) {
              lastReadMsg = m;
              break;
            }
          }

          if (lastReadMsg != null) {
            messageReaders.putIfAbsent(lastReadMsg.id, () => []).add(member);
          }
        }
      }
    } else {
      final pos = _membersReadPositions[widget.peerId];
      if (pos != null) {
        ChatMessage? lastReadMsg;
        for (int i = _messages.length - 1; i >= 0; i--) {
          final m = _messages[i];
          if (m.ts <= pos.ts) {
            lastReadMsg = m;
            break;
          }
        }

        if (lastReadMsg != null && lastReadMsg.from == _myId) {
          final peerMember = RoomMember(
            userId: widget.peerId,
            username: '',
            displayName: _displayName,
            avatar: dmAvatar ?? _peerAvatar,
            role: 'member',
            joinedAt: DateTime.now(),
          );
          messageReaders.putIfAbsent(lastReadMsg.id, () => []).add(peerMember);
        }
      }
    }

    // Menu tương tác của một tin — mở từ bong bóng thường lẫn từ một ô ảnh
    // trong cụm album, nên gói lại một chỗ thay vì dựng hai lần cùng bộ tham số.
    Future<void> openMessageMenu(ChatMessage message, BubbleAnchor anchor) {
      // Tin chưa lên server không thu hồi / chuyển tiếp / ghim được.
      if (message.status != MessageStatus.sent) {
        return _openUnsentActions(message);
      }
      final isMine = message.from == _myId;
      return showMessageContextMenu(
        context,
        anchor: anchor,
        message: message,
        isMe: isMine,
        myUserId: _myId!,
        interactions: interactions,
        controller: controller,
        isSelfStore: _isSelfStore,
        senderName: isMine
            ? AppLocalizations.of(context)!.you
            : (_isRoom
                  ? (_roomMembers[message.from]?.displayName ??
                        message.senderName ??
                        _displayName)
                  : _displayName),
        senderSeed: isMine ? (_myId ?? '') : message.from,
        senderAvatar: isMine
            ? myAvatar
            : (_isRoom
                  ? _roomMembers[message.from]?.avatar
                  : (dmAvatar ?? _peerAvatar)),
        seenBy: _seenEntriesFor(message, dmAvatar: dmAvatar),
      );
    }

    final isMobileLayout = usesMobileUi(context);

    // Feature 030 — Khác null nghĩa là thanh tab của kho đang chọn một loại nội
    // dung: dòng thời gian, banner và khung soạn tin nhường chỗ cho lưới nội
    // dung đó.
    final selfStoreSection = isMobileLayout ? _selfStoreSection : null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Đầu khung chat nền trắng (kiểu Viber) nên biểu tượng thanh trạng thái
      // luôn tối.
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
              _openSearchFromShortcut,
          const SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _openSearchFromShortcut,
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (ref.read(chatSearchOpenProvider)) _closeInlineSearch();
            // Ngăn kéo phủ lên khung chat nên Esc phải đóng được nó; panel nằm
            // cạnh thì giữ nguyên như trước (người dùng đóng bằng nút).
            if (sidePanelPresentationOf(context) ==
                SidePanelPresentation.drawer) {
              closeSidePanels(ref);
            }
            final interactions = ref.read(chatInteractionsProvider(_channel));
            if (interactions.replyToId != null) {
              ref
                  .read(chatInteractionsProvider(_channel).notifier)
                  .cancelReply();
            }
            if (interactions.selectionMode) {
              ref
                  .read(chatInteractionsProvider(_channel).notifier)
                  .exitSelection();
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: DropTarget(
            onDragEntered: (details) {
              setState(() {
                _isDraggingFile = true;
              });
            },
            onDragExited: (details) {
              setState(() {
                _isDraggingFile = false;
              });
            },
            onDragDone: (details) async {
              setState(() {
                _isDraggingFile = false;
              });
              // Tệp thả vào hội thoại nào thì gửi hết vào hội thoại đó, kể cả
              // khi người dùng bấm sang hội thoại khác lúc các tệp còn đang đọc.
              final target = _outboxTarget;
              for (final file in details.files) {
                await _sendFileUnmodified(file, target);
              }
            },
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: Container(
                decoration: ChatBackgroundStyle.getDecoration(
                  bgKey,
                  isWide: !usesMobileUi(context),
                ),
                child: Stack(
                  children: [
                    Column(
                      children: [
                        Builder(
                          builder: (context) {
                            // Ở chế độ chọn nhiều tin, thanh hành động nằm ở ĐÁY
                            // (giống Zalo) — header trên vẫn hiển thị bình thường.
                            final header =
                                (isMobileLayout &&
                                    ref.watch(chatSearchOpenProvider))
                                ? _buildSearchHeader(context)
                                : ChatHeader(
                                    peerId: widget.peerId,
                                    displayName: _displayName,
                                    presenceText: _presenceText,
                                    isOnline:
                                        _connState ==
                                            CentrifugoState.connected &&
                                        ref.watch(
                                          userPresenceProvider.select(
                                            (presence) => presence.isOnline(
                                              widget.peerId,
                                            ),
                                          ),
                                        ),
                                    // Feature 014 — ẩn icon info panel trong ROOM context cho đến
                                    // khi US3 (room info panel) ready.
                                    isRoom: _isRoom,
                                    isSelfStore: _isSelfStore,
                                    avatar: _isRoom
                                        ? _roomAvatar
                                        : (dmAvatar ?? _peerAvatar),
                                  );

                            if (isMobileLayout) {
                              final searchOpen = ref.watch(
                                chatSearchOpenProvider,
                              );
                              return Container(
                                color: searchOpen
                                    ? Colors.white
                                    : AppColors.brandBlue,
                                child: SafeArea(bottom: false, child: header),
                              );
                            }
                            return header;
                          },
                        ),
                        // Viber desktop: tìm trong chat là một thanh 52px ngay
                        // dưới đầu khung, kèm ‹ n/tổng ›.
                        if (!isMobileLayout &&
                            ref.watch(chatSearchOpenProvider))
                          _buildInlineSearchBar(context),
                        // Feature 030 — Thanh lọc theo loại nội dung của kho (chỉ trên mobile).
                        if (_isSelfStore && isMobileLayout)
                          MyDocumentsTabBar(
                            selected: _selfStoreTab,
                            onSelected: (tab) =>
                                setState(() => _selfStoreTab = tab),
                          ),
                        // Feature 017 — banner cuộc gọi đang diễn ra (FR-013).
                        if (selfStoreSection == null)
                          CallBanner(channel: _channel),
                        // Nhắc hẹn tới giờ — dải dính, đứng trên băng ghim vì
                        // đây là việc tới hạn, cần mắt chạm trước.
                        if (selfStoreSection == null)
                          AppointmentAlertBanner(chatId: widget.peerId),
                        // Feature 037 — hàng chờ duyệt, tự ẩn với thành viên
                        // thường và khi không có yêu cầu nào.
                        if (_isRoom)
                          RoomJoinRequestBanner(roomId: widget.peerId),
                        if (selfStoreSection == null)
                          const ConnectionStatusBanner(),
                        Expanded(
                          // Băng ghim nằm chung vùng co giãn với danh sách tin
                          // để bị chặn chiều cao theo chỗ còn lại: đặt ngoài
                          // vùng này, danh sách ghim mở rộng + bàn phím bật sẽ
                          // đẩy tràn cả khung chat.
                          child: PinnedBannerLayout(
                            banner:
                                selfStoreSection == null &&
                                    pinnedItems.isNotEmpty
                                ? PinnedMessageBanner(
                                    items: pinnedItems,
                                    expanded: bannerExpanded,
                                    onToggleExpanded: () => setState(
                                      () =>
                                          _pinnedListExpanded = !bannerExpanded,
                                    ),
                                    onTapItem: (item) =>
                                        item.kind == PinnedItemKind.note
                                        ? _openNoteFromBanner(item.id)
                                        : _openPinnedMessage(items, item.id),
                                    onUnpin: (item) =>
                                        item.kind == PinnedItemKind.note
                                        ? _unpinNoteFromBanner(item.id)
                                        : _unpinFromBanner(controller, item.id),
                                  )
                                : null,
                            // Chạm hoặc kéo dài vùng tin nhắn → ẩn bàn phím
                            // (giống Zalo).
                            child: selfStoreSection != null
                                // Tab nội dung nằm trong chính màn này chứ không
                                // phải một route riêng, nên nút back của hệ thống
                                // phải tự đưa về "Tất cả" — nếu không, back từ
                                // tab "Ảnh" sẽ văng thẳng ra khỏi kho.
                                ? PopScope(
                                    canPop: false,
                                    onPopInvokedWithResult: (didPop, _) {
                                      if (didPop) return;
                                      setState(
                                        () =>
                                            _selfStoreTab = MyDocumentsTab.all,
                                      );
                                    },
                                    child: MobileStoragePanel(
                                      conversationId:
                                          _currentConversationId ??
                                          widget.peerId,
                                      peerId: widget.peerId,
                                      initialTab: selfStoreSection,
                                      embedded: true,
                                      // Kho chỉ có một người nên lọc theo người
                                      // gửi không lọc được gì.
                                      showSenderFilter: false,
                                      // "Xem tin nhắn" từ trong lưới: về lại dòng
                                      // thời gian ngay tại màn này, không đẩy route.
                                      onBack: () => setState(
                                        () =>
                                            _selfStoreTab = MyDocumentsTab.all,
                                      ),
                                    ),
                                  )
                                : DismissKeyboardArea(
                                    openPanelHeight: () =>
                                        _composerKey
                                            .currentState
                                            ?.openPanelHeight ??
                                        0,
                                    onDismissPanel: () => _composerKey
                                        .currentState
                                        ?.closeOpenPanel(),
                                    child: !_historyLoaded
                                        // Bọc trong vùng luôn kéo được: màn chưa
                                        // có danh sách nào thì cú vuốt xuống
                                        // không sinh ScrollNotification, và bàn
                                        // phím không ẩn được.
                                        ? const AlwaysDraggableFill(
                                            child: Center(
                                              child:
                                                  CircularProgressIndicator(),
                                            ),
                                          )
                                        : items.isEmpty
                                        ? (_isRoom
                                              // RoomWelcomeCard tự lấp đầy khung
                                              // theo cách trên.
                                              ? RoomWelcomeCard(
                                                  roomName: _displayName,
                                                  memberAvatarsBuilder: (_) =>
                                                      RoomMembersStrip(
                                                        members:
                                                            _roomMembersForAvatar(),
                                                      ),
                                                  onInviteTap:
                                                      null, // US2 add member chưa làm
                                                )
                                              : const AlwaysDraggableFill(
                                                  child: EmptyChatState(),
                                                ))
                                        : Stack(
                                            children: [
                                              ListView.builder(
                                                controller: _scroll,
                                                // reverse=true để tin mới nhất luôn ở đáy mà không
                                                // cần animateTo thủ công sau mỗi tin. ListView render
                                                // từ dưới lên theo index, nên ta reverse items
                                                // (index 0 = tin mới nhất = visual bottom).
                                                reverse: true,
                                                // Luôn cho kéo kể cả khi hội thoại
                                                // mới có vài tin và nội dung chưa
                                                // đầy màn: không có physics này thì
                                                // danh sách ngắn không phát
                                                // ScrollNotification, nên vuốt
                                                // xuống không ẩn được bàn phím.
                                                physics:
                                                    const AlwaysScrollableScrollPhysics(),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 8,
                                                    ),
                                                // Feature 030 — Thẻ giới thiệu kho chiếm
                                                // một item ảo ở ĐẦU dòng thời gian; với
                                                // reverse=true thì đó là index cuối cùng.
                                                itemCount:
                                                    items.length +
                                                    (_isSelfStore ? 1 : 0),
                                                findChildIndexCallback: (Key key) {
                                                  if (_isSelfStore &&
                                                      key ==
                                                          const ValueKey(
                                                            'self_store_header',
                                                          )) {
                                                    return items.length;
                                                  }
                                                  for (
                                                    int j = 0;
                                                    j < items.length;
                                                    j++
                                                  ) {
                                                    if (_keyForChatItem(
                                                          items[j],
                                                        ) ==
                                                        key) {
                                                      return items.length -
                                                          1 -
                                                          j;
                                                    }
                                                  }
                                                  return null;
                                                },
                                                itemBuilder: (context, i) {
                                                  if (_isSelfStore &&
                                                      i == items.length) {
                                                    // Feature 031 (FR-006) — Thẻ dung
                                                    // lượng ngay dưới thẻ giới thiệu:
                                                    // mở kho là thấy, không cần thao
                                                    // tác nào.
                                                    return KeyedSubtree(
                                                      key: const ValueKey(
                                                        'self_store_header',
                                                      ),
                                                      child: Column(
                                                        children: [
                                                          MyDocumentsIntroCard(
                                                            conversationId:
                                                                widget.peerId,
                                                          ),
                                                          const StorageUsageCard(),
                                                        ],
                                                      ),
                                                    );
                                                  }
                                                  final item =
                                                      items[items.length -
                                                          1 -
                                                          i];
                                                  if (item.isDateSep) {
                                                    return DateSeparator(
                                                      key: ValueKey(
                                                        'date_sep_${item.dateLabel}',
                                                      ),
                                                      label: item.dateLabel!,
                                                      registry: _dateSeparators,
                                                    );
                                                  }
                                                  if (item.isUnreadDivider) {
                                                    return UnreadDivider(
                                                      key: ValueKey(
                                                        'unread_divider_${item.unreadDividerCount}',
                                                      ),
                                                      count: item
                                                          .unreadDividerCount!,
                                                    );
                                                  }
                                                  if (item.isPinEvent) {
                                                    final ev = item.pinEvent!;
                                                    // Nhóm: phải là tên THÀNH VIÊN đã thao
                                                    // tác, không phải tên nhóm (FR-012).
                                                    final actorLabel =
                                                        _participantLabel(
                                                          ev.actorId,
                                                        );
                                                    final hasTarget =
                                                        _findMessage(
                                                          ev.messageId,
                                                        ) !=
                                                        null;
                                                    return PinEventChip(
                                                      event: ev,
                                                      actorLabel: actorLabel,
                                                      // Cùng quy tắc với thanh ghim:
                                                      // bình chọn thì mở hộp thoại bỏ
                                                      // phiếu, tin thường thì cuộn tới.
                                                      onTapMessage: hasTarget
                                                          ? () =>
                                                                _openPinnedMessage(
                                                                  items,
                                                                  ev.messageId,
                                                                )
                                                          : null,
                                                    );
                                                  }
                                                  if (item.isAlbum) {
                                                    return _buildAlbumItem(
                                                      item,
                                                      interactions:
                                                          interactions,
                                                      controller: controller,
                                                      messageReaders:
                                                          messageReaders,
                                                      seenUpToTs: seenUpToTs,
                                                      dmAvatar: dmAvatar,
                                                      openMessageMenu:
                                                          openMessageMenu,
                                                    );
                                                  }
                                                  if (item.isAlbumHeader) {
                                                    return _buildAlbumHeaderItem(
                                                      item,
                                                      interactions:
                                                          interactions,
                                                      controller: controller,
                                                      dmAvatar: dmAvatar,
                                                      openMessageMenu:
                                                          openMessageMenu,
                                                    );
                                                  }
                                                  final m = item.message!;
                                                  // Feature 014 — Tin sự kiện hệ thống (vd "Nhóm đã được
                                                  // tạo") render dạng pill centered xám, KHÔNG phải bubble
                                                  // cá nhân. Bỏ qua mọi logic reaction/reply/cluster.
                                                  if (m.contentType ==
                                                      'system') {
                                                    // Người tự thực hiện hành động (vd thêm
                                                    // thành viên) thấy "Bạn ..." thay cho tên
                                                    // mình. Backend dựng "{tên} đã thêm {...}";
                                                    // chỉ thay phần chủ ngữ khi sender là mình.
                                                    var systemText = m.text;
                                                    const addedMarker =
                                                        'đã thêm';
                                                    final markerIndex =
                                                        systemText.indexOf(
                                                          addedMarker,
                                                        );
                                                    if (m.from == _myId &&
                                                        markerIndex > 0) {
                                                      systemText =
                                                          'Bạn ${systemText.substring(markerIndex)}';
                                                    }
                                                    return SystemEventBubble(
                                                      text: systemText,
                                                    );
                                                  }
                                                  // Feature 026 — bình chọn hiển thị
                                                  // dạng thẻ giữa khung chat (không
                                                  // phải bong bóng): chạm mở hộp thoại
                                                  // bỏ phiếu, chuột phải mở menu.
                                                  if (m.contentType == 'poll' &&
                                                      m.poll != null) {
                                                    // Phải mang GlobalKey như bong bóng
                                                    // thường: banner ghim nhảy tới tin
                                                    // bằng `Scrollable.ensureVisible`
                                                    // trên key này. Thiếu key thì chỉ
                                                    // còn đường ước lượng chiều cao —
                                                    // và nhảy sai chỗ.
                                                    return KeyedSubtree(
                                                      key: _messageKeys
                                                          .putIfAbsent(
                                                            m.id,
                                                            () => GlobalKey(),
                                                          ),
                                                      child: PollCard(
                                                        poll: m.poll!,
                                                        myUserId: _myId ?? '',
                                                        isHighlighted:
                                                            _highlightedId ==
                                                            m.id,
                                                        // Tin bình chọn được chuyển
                                                        // tiếp chỉ là tham chiếu tới
                                                        // bình chọn gốc — bỏ phiếu phải
                                                        // vào hội thoại chứa nó.
                                                        isShared: m.isForwarded,
                                                        onOpenSource: () =>
                                                            _openPollSource(
                                                              m.poll!,
                                                            ),
                                                        onOpenVote: () =>
                                                            _openPollDialog(
                                                              m,
                                                              PollDialogPage
                                                                  .vote,
                                                            ),
                                                        onOpenDetail: () =>
                                                            _openPollDialog(
                                                              m,
                                                              PollDialogPage
                                                                  .detail,
                                                            ),
                                                        onContextMenu:
                                                            (position) =>
                                                                _openPollMenu(
                                                                  m,
                                                                  position,
                                                                ),
                                                      ),
                                                    );
                                                  }
                                                  final isMe = m.from == _myId;
                                                  final senderBadge =
                                                      _senderBadge(m);
                                                  final myEmoji = interactions
                                                      .reactionOf(m.id, _myId!);
                                                  final emojis = interactions
                                                      .emojisOf(m.id);
                                                  final bubbleKey = _messageKeys
                                                      .putIfAbsent(
                                                        m.id,
                                                        () => GlobalKey(),
                                                      );
                                                  final readers =
                                                      messageReaders[m.id] ??
                                                      const [];
                                                  final reactionUsers =
                                                      _reactionUsersOf(
                                                        interactions
                                                            .messageReactions[m
                                                            .id],
                                                      );

                                                  Widget bubble = MessageBubble(
                                                    status: m.status,
                                                    onRetry: () =>
                                                        _openUnsentActions(m),
                                                    key: bubbleKey,
                                                    messageId: m.id,
                                                    text: m.text,
                                                    format: m.format,
                                                    timestamp: m.dateTime,
                                                    isMe: isMe,
                                                    isClusterHead:
                                                        item.isClusterHead,
                                                    isClusterTail:
                                                        item.isClusterTail,
                                                    isLastFromMe:
                                                        item.isLastFromMe,
                                                    readers: readers,
                                                    isSeen:
                                                        isMe &&
                                                        seenUpToTs != null &&
                                                        m.ts <= seenUpToTs,
                                                    peerDisplayName:
                                                        _displayName,
                                                    peerSeed: widget.peerId,
                                                    isRoom: _isRoom,
                                                    // Nội dung tin lưu lượt nhắc
                                                    // dạng `<@userId>`; không có
                                                    // danh sách này thì bong bóng
                                                    // chỉ vẽ được "@Người dùng".
                                                    roomMembers:
                                                        _roomMemberList,
                                                    // Feature 014 — ROOM: pass tên sender (lookup từ
                                                    // _roomMembers) cho mỗi bubble. DM giữ null → bubble render bình thường.
                                                    senderHeaderName:
                                                        _senderHeaderNameOf(
                                                          m,
                                                          isMe: isMe,
                                                        ),
                                                    senderSeed: _isRoom
                                                        ? m.from
                                                        : null,
                                                    onSenderAvatarTap: isMe
                                                        ? null
                                                        : () =>
                                                              _openSenderProfile(
                                                                m.from,
                                                              ),
                                                    // Feature 029 — nhãn vai trò chỉ
                                                    // vẽ khi nhóm bật cờ đánh dấu; dữ
                                                    // liệu vai trò luôn có sẵn nên gạt
                                                    // cờ không phải nạp lại lịch sử.
                                                    senderRoleLabel:
                                                        senderBadge?.label,
                                                    senderLeftRoom:
                                                        senderBadge
                                                            ?.isFormerMember ??
                                                        false,
                                                    // ROOM: chỉ highlight @tên là thành
                                                    // viên THẬT. DM giữ rỗng → không
                                                    // highlight @từ bừa bãi.
                                                    mentionNames:
                                                        _mentionNamesOf(m),
                                                    senderAvatar:
                                                        _senderAvatarOf(
                                                          m,
                                                          isMe: isMe,
                                                          dmAvatar: dmAvatar,
                                                        ),
                                                    attachment: m.attachment,
                                                    sticker: m.sticker,
                                                    contact: m.contact,
                                                    location: m.location,
                                                    // Feature 017 — bubble lịch sử cuộc
                                                    // gọi; chạm để gọi lại cùng loại.
                                                    call: m.call,
                                                    onCallBack: m.call == null
                                                        ? null
                                                        : () => _callBack(
                                                            m.call!,
                                                          ),
                                                    linkPreview: m.linkPreview,
                                                    isHighlighted:
                                                        _highlightedId == m.id,
                                                    appointment: m.appointment,
                                                    onViewAppointment:
                                                        m.appointment == null
                                                        ? null
                                                        : () =>
                                                              _showAppointmentDetailDialog(
                                                                m.appointment!,
                                                              ),
                                                    myUserId: _myId ?? '',
                                                    onOpenChat: (userId) =>
                                                        GoRouter.of(
                                                          context,
                                                        ).go('/chat/$userId'),
                                                    contentType: m.contentType,
                                                    reactionEmojis: emojis,
                                                    reactionCount: interactions
                                                        .countOf(m.id),
                                                    reactionUsers:
                                                        reactionUsers,
                                                    mySelectedEmoji: myEmoji,
                                                    isBookmarked: interactions
                                                        .bookmarkedIds
                                                        .contains(m.id),
                                                    isPinned: interactions
                                                        .isPinned(m.id),
                                                    isSelected: interactions
                                                        .selectedIds
                                                        .contains(m.id),
                                                    selectionMode: interactions
                                                        .selectionMode,
                                                    isRecalled: m.isRecalled,
                                                    isForwarded: m.isForwarded,
                                                    replyTo: _quoteRefOf(m),
                                                    // Đi qua đúng luồng "nhảy tới
                                                    // một tin" của tìm kiếm/ghim:
                                                    // nạp thêm lịch sử nếu tin gốc
                                                    // chưa có, cuộn tới nơi RỒI phủ
                                                    // dải sáng — cuộn không thôi thì
                                                    // tin đang ở sẵn gần đó không có
                                                    // phản hồi nào nhìn thấy được.
                                                    onTapQuote: _applyHighlight,
                                                    onTap:
                                                        interactions
                                                            .selectionMode
                                                        ? () => controller
                                                              .toggleSelected(
                                                                m.id,
                                                              )
                                                        : null,
                                                    onReply:
                                                        (interactions
                                                                .selectionMode ||
                                                            m.isRecalled)
                                                        ? null
                                                        : () => controller
                                                              .startReply(m.id),
                                                    onForward:
                                                        (interactions
                                                                .selectionMode ||
                                                            !m.isForwardable)
                                                        ? null
                                                        : () => context.push(
                                                            '/forward',
                                                            extra: [m],
                                                          ),
                                                    onOpenMedia:
                                                        ((m.contentType ==
                                                                    'image' ||
                                                                m.contentType ==
                                                                    'video') &&
                                                            m.attachment !=
                                                                null &&
                                                            !interactions
                                                                .selectionMode)
                                                        ? () =>
                                                              _openImageGallery(
                                                                m,
                                                              )
                                                        : null,
                                                    onReactionSelect:
                                                        interactions
                                                            .selectionMode
                                                        ? null
                                                        : (emoji) =>
                                                              _toggleReaction(
                                                                controller,
                                                                m.id,
                                                                emoji,
                                                              ),
                                                    onLongPressAt:
                                                        interactions
                                                            .selectionMode
                                                        ? null
                                                        : (bubbleAnchor) =>
                                                              openMessageMenu(
                                                                m,
                                                                bubbleAnchor,
                                                              ),
                                                  );

                                                  if (!_isRoom ||
                                                      _roomMemberCount <= 50) {
                                                    if (m.from != _myId &&
                                                        !m.isRecalled) {
                                                      bubble = VisibilityDetector(
                                                        key: Key(
                                                          'msg-vis-${m.id}',
                                                        ),
                                                        onVisibilityChanged: (info) {
                                                          if (info.visibleFraction >
                                                              0.1) {
                                                            _onMessageVisible(
                                                              m.id,
                                                              m.ts,
                                                            );
                                                          }
                                                        },
                                                        child: bubble,
                                                      );
                                                    }
                                                  }

                                                  return RepaintBoundary(
                                                    child: bubble,
                                                  );
                                                },
                                              ),
                                              _buildFloatingDate(),
                                              _buildScrollToBottomButton(),
                                            ],
                                          ),
                                  ),
                          ),
                        ),
                        // Consumer riêng để typing event chỉ rebuild indicator,
                        // không rebuild cả ChatScreen (typing bắn ~2s/lần khi
                        // peer đang gõ).
                        if (selfStoreSection == null)
                          Consumer(
                            builder: (context, typingRef, _) => TypingIndicator(
                              userIds: typingRef
                                  .watch(typingNotifierProvider(_typingChannel))
                                  .userIds,
                              displayNameOf: _typingDisplayName,
                            ),
                          ),
                        // Thanh hành động multi-select nằm NGAY TRÊN khung nhập
                        // tin (giống Zalo) — composer vẫn hiển thị bên dưới.
                        if (selfStoreSection == null &&
                            interactions.selectionMode)
                          _buildSelectionActionBar(interactions, controller),
                        // Tab nội dung không gửi tin được: khung soạn ở đó chỉ
                        // chiếm chỗ và mời gõ vào một màn không nhận tin nhắn.
                        if (selfStoreSection == null)
                          isMobileLayout && ref.watch(chatSearchOpenProvider)
                              ? _buildSearchNavBar(context)
                              : _buildComposer(interactions, controller),
                      ],
                    ),
                    if (_isDraggingFile) _buildDragOverlay(),
                    if (_jumpingToMessage) _buildJumpProgressOverlay(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Lớp phủ khi đang lùi lịch sử để mở một tin cũ. Không chặn thao tác khác
  /// (không phủ kín màn) nhưng cho huỷ, vì tin nằm rất sâu có thể tốn vài giây.
  Widget _buildJumpProgressOverlay() {
    final l10n = AppLocalizations.of(context)!;
    return Positioned(
      left: 0,
      right: 0,
      top: 12,
      child: Center(
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(24),
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Text(
                  l10n.jumpingToMessage,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
                TextButton(
                  // Huỷ = mở một lượt trống: lượt đang tải tự dừng im lặng.
                  onPressed: _supersedeJumps,
                  child: Text(l10n.cancel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDragOverlay() {
    return Positioned.fill(
      child: AnimatedOpacity(
        opacity: _isDraggingFile ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 150),
        child: Container(
          color: Colors.black.withValues(alpha: 0.4),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
            child: Center(
              child: Container(
                margin: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.brandBlue, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_upload_outlined,
                      size: 64,
                      color: AppColors.brandBlue,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      AppLocalizations.of(context)!.dropFilesHere,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppLocalizations.of(context)!.dropFilesHint,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Feature 005 — Build composer + wire quick-send callbacks. Theo phong
  /// cách Zalo: tap 👍 gửi 1 tin nhắn '👍' vào hội thoại; long-press mở picker
  /// 6 emoji để gửi nhanh emoji khác. Không phụ thuộc vào việc peer đã có tin
  /// nào hay chưa — nút luôn enable khi composer enable.
  Widget _buildComposer(
    ChatInteractionsState interactions,
    ChatInteractionsNotifier controller,
  ) {
    final canSendMessage = _mayUse(_roomSettings.allowMemberSendMessage);
    // DM với người đã bị khoá tài khoản: server trả PEER_DEACTIVATED cho mọi tin
    // nhắn mới, nên khoá ô soạn ngay thay vì để người dùng gõ rồi mới thấy lỗi.
    final peerAcceptsMessages = _isRoom || _isSelfStore || _peerActive;
    final composerEnabled =
        _connState != CentrifugoState.failed &&
        !interactions.selectionMode &&
        canSendMessage &&
        peerAcceptsMessages;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MessageComposer(
          key: _composerKey,
          draftStore: _composerDrafts,
          draftKey: widget.peerId,
          onSend: _send,
          // ROOM: cấp danh sách thành viên để gợi ý @mention + suy userId khi
          // gửi. DM giữ null (mention là khái niệm nhóm).
          roomMembers: _isRoom ? _roomMembers.values.toList() : null,
          enabled: composerEnabled,
          // Chỉ vô hiệu ô soạn — thả cảm xúc và bỏ phiếu vẫn dùng được (FR-013a).
          disabledReason: composerDisabledReason(
            isRoom: _isRoom,
            isSelfStore: _isSelfStore,
            peerActive: _peerActive,
            canSendInRoom: canSendMessage,
          ),
          replyPreview: interactions.replyToId == null
              ? null
              : _buildReplyPreview(controller, interactions.replyToId!),
          onTyping: _handleTyping,
          onQuickLike: () => _send(kReactionEmojis[0]),
          onPickImages: _pickAndSendGalleryMedia,
          onPickDraftImages: _pickDraftImages,
          onPickFile: _pickAndSendFile,
          onPickSticker: _sendStickerDirectly,
          onPickGif: _sendGifDirectly,
          onPickContact: _pickAndSendContact,
          onMore: _openMoreActions,
          // Layout hẹp: composer tự bung lưới tiện ích kiểu Zalo mobile từ các
          // callback này thay vì mở `MoreActionsMenu`.
          onCreatePoll:
              _isSelfStore || !_mayUse(_roomSettings.allowMemberCreatePoll)
              ? null
              : _showCreatePollDialog,
          onCreateAppointment: _mayUse(_roomSettings.allowMemberCreateNote)
              ? _showCreateAppointmentDialog
              : null,
          onCreateNote:
              _isSelfStore || !_mayUse(_roomSettings.allowMemberCreateNote)
              ? null
              : _showCreateNoteDialog,
          onShareLocation: _shareLocation,
          onOpenMyDocuments: (_isSelfStore || !composerEnabled)
              ? null
              : _openMyDocumentsSendSheet,
          onSendVoice: _voiceSenderTo(_outboxTarget),
        ),
      ],
    );
  }

  Widget? _buildReplyPreview(
    ChatInteractionsNotifier controller,
    String replyToId,
  ) {
    final replied = _findMessage(replyToId);
    if (replied == null) {
      // Tin được quote đã biến mất (vd xoá-chỉ-mình) → tự huỷ reply.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.cancelReply();
      });
      return null;
    }
    final l10n = AppLocalizations.of(context)!;
    if (replied.isRecalled) {
      // Tin gốc đã thu hồi mid-flight → tự huỷ reply pending, thông báo user.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          controller.cancelReply();
          _showInfo(l10n.repliedOriginalMessageRecalled);
        }
      });
      return null;
    }
    return ReplyPreview(
      senderName: replied.from == _myId ? l10n.repliedToYou : _displayName,
      previewText: _previewOf(replied),
      onCancel: controller.cancelReply,
    );
  }

  /// Các tên được tô màu khi nhắc tới trong [message]: thành viên THẬT của
  /// nhóm và người được trích dẫn. DM trả rỗng để không tô @từ bừa bãi.
  List<String> _mentionNamesOf(ChatMessage message) {
    if (!_isRoom) return const [];
    final quotedSenderName = message.replyTo?.senderName;
    return {
      for (final member in _roomMembers.values) ...[
        member.displayName,
        member.username,
      ],
      ?quotedSenderName,
    }.toList();
  }

  /// Bong bóng chữ đứng trên một cụm ảnh: lời nhắn và trích dẫn gửi kèm.
  ///
  /// Nội dung thuộc về ảnh MỞ ĐẦU cụm, nên trả lời / chuyển tiếp / menu ở đây
  /// tác động lên chính tin đó. Cảm xúc, dấu ghim và dấu sao thì nằm trên ô ảnh
  /// đầu, không nhân đôi ở bong bóng này.
  Widget _buildAlbumHeaderItem(
    ChatItem item, {
    required ChatInteractionsState interactions,
    required ChatInteractionsNotifier controller,
    required Avatar? dmAvatar,
    required Future<void> Function(ChatMessage, BubbleAnchor) openMessageMenu,
  }) {
    final message = item.message!;
    final isMe = message.from == _myId;
    final isSelecting = interactions.selectionMode;
    final isSent = message.status == MessageStatus.sent;
    final senderBadge = _senderBadge(message);

    return RepaintBoundary(
      child: MessageBubble(
        text: message.text,
        format: message.format,
        mentionNames: _mentionNamesOf(message),
        roomMembers: _roomMemberList,
        linkPreview: message.linkPreview,
        replyTo: _quoteRefOf(message),
        onTapQuote: _applyHighlight,
        timestamp: message.dateTime,
        // Trạng thái gửi của cả lượt ("Đang gửi…", ✓ / ✓✓) đã hiện ở lưới ảnh,
        // không lặp lại ở đây.
        showDeliveryTick: false,
        isMe: isMe,
        isClusterHead: item.isClusterHead,
        isClusterTail: item.isClusterTail,
        isLastFromMe: item.isLastFromMe,
        peerDisplayName: _displayName,
        peerSeed: widget.peerId,
        isRoom: _isRoom,
        senderHeaderName: _senderHeaderNameOf(message, isMe: isMe),
        senderSeed: _isRoom ? message.from : null,
        onSenderAvatarTap: isMe ? null : () => _openSenderProfile(message.from),
        senderRoleLabel: senderBadge?.label,
        senderLeftRoom: senderBadge?.isFormerMember ?? false,
        senderAvatar: _senderAvatarOf(message, isMe: isMe, dmAvatar: dmAvatar),
        myUserId: _myId ?? '',
        isHighlighted: _highlightedId == message.id,
        selectionMode: isSelecting,
        isSelected: interactions.selectedIds.contains(message.id),
        onTap: isSelecting ? () => controller.toggleSelected(message.id) : null,
        onReply: (isSelecting || !isSent)
            ? null
            : () => controller.startReply(message.id),
        onForward: (isSelecting || !isSent || !message.isForwardable)
            ? null
            : () => context.push('/forward', extra: <ChatMessage>[message]),
        onLongPressAt: isSelecting
            ? null
            : (anchor) => openMessageMenu(message, anchor),
      ),
    );
  }

  /// Một cụm ảnh gửi liền nhau — lưới thay cho nhiều bong bóng ảnh rời.
  ///
  /// Khung ngoài (avatar, tên người gửi, giờ, "Đã gửi") vẫn do [MessageBubble]
  /// dựng như mọi tin khác, chỉ phần thân đổi thành lưới. Mỗi ô mang theo tin
  /// nhắn của riêng nó nên chạm / menu / chọn nhiều tin đều nhắm ĐÚNG ảnh được
  /// chạm, không phải cả cụm.
  Widget _buildAlbumItem(
    ChatItem item, {
    required ChatInteractionsState interactions,
    required ChatInteractionsNotifier controller,
    required Map<String, List<RoomMember>> messageReaders,
    required int? seenUpToTs,
    required Avatar? dmAvatar,
    required Future<void> Function(ChatMessage, BubbleAnchor) openMessageMenu,
  }) {
    final images = item.albumMessages!;
    final last = images.last;
    final isMe = last.from == _myId;
    final sentImages = [
      for (final image in images)
        if (image.status == MessageStatus.sent) image,
    ];

    final cells = [
      for (final image in images)
        image.status == MessageStatus.sent
            ? _sentAlbumCell(
                image,
                interactions: interactions,
                controller: controller,
                openMessageMenu: openMessageMenu,
              )
            : _unsentAlbumCell(image, openMessageMenu: openMessageMenu),
    ];

    final albumSenderBadge = _senderBadge(last);
    Widget albumBubble = MessageBubble(
      text: '',
      timestamp: last.dateTime,
      isMe: isMe,
      isClusterHead: item.isClusterHead,
      isClusterTail: item.isClusterTail,
      isLastFromMe: item.isLastFromMe,
      status: last.status,
      readers: messageReaders[last.id] ?? const [],
      isSeen: isMe && seenUpToTs != null && last.ts <= seenUpToTs,
      peerDisplayName: _displayName,
      peerSeed: widget.peerId,
      isRoom: _isRoom,
      senderHeaderName: _senderHeaderNameOf(last, isMe: isMe),
      senderSeed: _isRoom ? last.from : null,
      onSenderAvatarTap: isMe ? null : () => _openSenderProfile(last.from),
      senderRoleLabel: albumSenderBadge?.label,
      senderLeftRoom: albumSenderBadge?.isFormerMember ?? false,
      senderAvatar: _senderAvatarOf(last, isMe: isMe, dmAvatar: dmAvatar),
      contentType: 'image',
      albumCells: cells,
      myUserId: _myId ?? '',
      // Cảm xúc thuộc về ĐÚNG ảnh được thả, nên badge nằm trên từng ô lưới
      // (xem AlbumImageCell). Khung ngoài lấy tin cuối cụm làm đại diện cho
      // giờ / trạng thái — nếu lấy luôn cả reaction thì cảm xúc của ảnh cuối
      // bị vẽ hai lần, và nút thả nhanh ở rìa cụm sẽ âm thầm nhắm vào ảnh
      // cuối thay vì ảnh người dùng đang nhìn.
      selectionMode: interactions.selectionMode,
      isSelected: interactions.selectedIds.contains(last.id),
      onReply: (interactions.selectionMode || sentImages.isEmpty)
          ? null
          : () => controller.startReply(sentImages.last.id),
      onForward: (interactions.selectionMode || sentImages.isEmpty)
          ? null
          : () => context.push('/forward', extra: sentImages),
      onLongPressAt: interactions.selectionMode
          ? null
          : (anchor) => openMessageMenu(last, anchor),
    );

    // Đọc tới ảnh cuối cụm là đọc cả cụm (mốc đã đọc tính theo thời điểm), nên
    // một VisibilityDetector cho cả lưới là đủ.
    if ((!_isRoom || _roomMemberCount <= 50) && !isMe) {
      albumBubble = VisibilityDetector(
        key: Key('album-vis-${images.first.id}'),
        onVisibilityChanged: (info) {
          if (info.visibleFraction > 0.1) {
            _onMessageVisible(last.id, last.ts);
          }
        },
        child: albumBubble,
      );
    }

    return RepaintBoundary(child: albumBubble);
  }

  AlbumImageCell _sentAlbumCell(
    ChatMessage image, {
    required ChatInteractionsState interactions,
    required ChatInteractionsNotifier controller,
    required Future<void> Function(ChatMessage, BubbleAnchor) openMessageMenu,
  }) {
    final isSelecting = interactions.selectionMode;
    return AlbumImageCell(
      messageId: image.id,
      attachment: image.attachment!,
      cellKey: _messageKeys.putIfAbsent(image.id, () => GlobalKey()),
      isSelected: interactions.selectedIds.contains(image.id),
      isHighlighted: _highlightedId == image.id,
      isPinned: interactions.isPinned(image.id),
      isBookmarked: interactions.bookmarkedIds.contains(image.id),
      reactionEmojis: interactions.emojisOf(image.id),
      reactionCount: interactions.countOf(image.id),
      reactionUsers: _reactionUsersOf(interactions.messageReactions[image.id]),
      mySelectedEmoji: _myId != null
          ? interactions.reactionOf(image.id, _myId!)
          : null,
      onReactionSelect: isSelecting
          ? null
          : (emoji) => _toggleReaction(controller, image.id, emoji),
      onTap: isSelecting
          ? () => controller.toggleSelected(image.id)
          : () => _openImageGallery(image),
      onLongPressAt: isSelecting
          ? null
          : (anchor) => openMessageMenu(image, anchor),
      // Thanh hover của cụm dùng hai callback này cho ô đang được trỏ, nên trả
      // lời / chuyển tiếp nhắm đúng ảnh chứ không phải ảnh cuối cụm.
      onReply: (isSelecting || image.isRecalled)
          ? null
          : () => controller.startReply(image.id),
      onForward: (isSelecting || !image.isForwardable)
          ? null
          : () => context.push('/forward', extra: <ChatMessage>[image]),
    );
  }

  /// Ảnh chưa được server nhận chỉ có một việc làm được là huỷ gửi (menu của
  /// nó, xem [_openUnsentActions]); mọi thao tác khác cần id thật của server.
  AlbumImageCell _unsentAlbumCell(
    ChatMessage image, {
    required Future<void> Function(ChatMessage, BubbleAnchor) openMessageMenu,
  }) => AlbumImageCell(
    messageId: image.id,
    attachment: image.attachment!,
    cellKey: _messageKeys.putIfAbsent(image.id, () => GlobalKey()),
    // Tải lên xong thì đã có URL dù tin còn đang gửi nốt.
    isUploading: image.attachment!.id == null,
    onLongPressAt: (anchor) => openMessageMenu(image, anchor),
  );

  double _estimateItemHeight(
    ChatItem item,
    ChatInteractionsState interactions,
  ) {
    if (item.isDateSep) return 40.0;
    if (item.isUnreadDivider) return 40.0;
    if (item.isPinEvent) return 44.0;
    final m = item.message;
    if (m == null) return 60.0;
    if (m.contentType == 'system') return 44.0;
    if (m.contentType == 'poll' && m.poll != null) {
      return estimatePollCardHeight(m.poll!, isShared: m.isForwarded);
    }

    double height = 36.0; // Khoảng cách + padding cơ bản của bubble

    // Tên người gửi phía trên bong bóng chat (Room chat và không phải là chính mình)
    if (_isRoom && m.from != _myId && item.isClusterHead) {
      height += 18.0;
    }

    // Cụm ảnh: cao theo cách xếp hàng của lưới, vốn tuỳ dáng từng ảnh.
    //
    // Tính theo bề ngang TRẦN của cụm, trong khi lúc vẽ nó co theo chỗ thật còn
    // lại trong bong bóng — nên trên màn hẹp con số này lớn hơn thực tế. Chấp
    // nhận được vì cả hàm chỉ phục vụ cú nhảy cuộn THÔ đầu tiên, và vòng lặp
    // trong `_scrollToMessage` hiệu chỉnh nốt phần lệch bằng offset thật.
    final album = item.albumMessages;
    if (album != null) {
      final attachments = [
        for (final image in album)
          if (image.attachment != null) image.attachment!,
      ];
      return height + MessageAlbumGrid.estimatedHeightFor(attachments);
    }

    // Chiều cao của nội dung text
    if (m.text.isNotEmpty) {
      final textLength = m.text.length;
      final lines = (textLength / 40.0).ceil();
      height += lines * 20.0;
    }

    // Đính kèm ảnh/video/file. Bong bóng lời nhắn của cụm ảnh không vẽ ảnh.
    final attachment = m.attachment;
    if (attachment != null && !item.isAlbumHeader) {
      final isMedia = m.contentType == 'image' || m.contentType == 'video';
      height += isMedia
          ? singleMediaBoxSize(
              aspectRatio: attachment.aspectRatio ?? 1,
              naturalWidth: attachment.width,
            ).height
          : 160.0;
    }

    // Sticker
    if (m.sticker != null) {
      height += 110.0;
    }

    // Danh bạ (contact card)
    if (m.contact != null) {
      height += 90.0;
    }

    // Link preview
    if (m.linkPreview != null) {
      height += 120.0;
    }

    // Trích dẫn tin nhắn cũ (reply)
    if (m.replyTo != null) {
      height += 50.0;
    }

    // Biểu cảm (reactions) dưới bubble
    final hasReactions = interactions.countOf(m.id) > 0;
    if (hasReactions) {
      height += 28.0;
    }

    return height;
  }

  /// Mở tin nhắn từ banner ghim.
  ///
  /// Tin thường → cuộn tới đúng chỗ trong khung chat, đồng thời phủ dải
  /// highlight lên cả hàng của tin trong ~2s ([_flashHighlight]): cuộn không
  /// thôi thì tin đang ở sẵn gần đó sẽ không có phản hồi nào nhìn thấy được.
  ///
  /// **Bình chọn → mở luôn hộp thoại bỏ phiếu** thay vì cuộn tới thẻ. Bấm thanh
  /// ghim của một bình chọn là muốn bỏ phiếu ngay; cuộn tới thẻ rồi buộc người
  /// dùng bấm thêm một lần nữa là bắt họ làm hai bước cho một ý định. Trừ thẻ
  /// chia sẻ — ở đó không bỏ phiếu được nên chỉ cuộn tới thẻ như tin thường.
  ///
  /// Danh sách ghim là trạng thái CHUNG của hội thoại nên vẫn hiển thị tin mà
  /// riêng người này đã ẩn (xoá lịch sử phía mình) — khi đó tin không có trong
  /// khung chat của họ (FR-010a). Báo nhẹ thay vì im lặng để người dùng biết
  /// vì sao bấm mà không có gì xảy ra (FR-010b).
  void _openPinnedMessage(List<ChatItem> items, String id) {
    final isInView = items.any((item) => item.containsMessage(id));
    if (!isInView) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.messageNoLongerInConversation,
      );
      return;
    }

    final message = _findMessage(id);
    if (message != null &&
        message.contentType == 'poll' &&
        message.poll != null &&
        !message.isForwarded) {
      _openPollDialog(message, PollDialogPage.vote);
      return;
    }

    _scrollToMessage(items, id, generation: _beginUserJump());
    _flashHighlight(id);
  }

  void _scrollToMessage(
    List<ChatItem> items,
    String id, {
    double alignment = 0.5,
    required int generation,
  }) {
    unawaited(
      _ensureMessageVisible(
        items,
        id,
        alignment: alignment,
        generation: generation,
      ),
    );
  }

  /// Cuộn tới tin [id] và canh giữa khung. Trả về `true` khi đã tới nơi.
  ///
  /// `ListView.builder` chỉ dựng item quanh viewport, nên tin nằm xa KHÔNG có
  /// `GlobalKey` sống để `ensureVisible` bám vào. Cách cũ là ước lượng chiều cao
  /// từng item rồi nhảy một phát: sai số cộng dồn qua hàng trăm tin làm cú nhảy
  /// trượt, và vòng thử lại tối đa 8 bước không đủ để bò tới nơi — nên có lần
  /// tới, có lần không, phải bấm lại vài lượt.
  ///
  /// Nay ước lượng chỉ dùng cho cú nhảy THÔ đầu tiên; sau đó bò từng viewport
  /// theo hướng do layout thật quyết định ([_renderedIndexRange]) cho tới khi
  /// item được dựng hoặc chạm biên danh sách.
  ///
  /// [generation] là mã lượt nhảy ([_supersedeJumps]): có lượt mới hơn thì vòng
  /// này dừng ngay ở bước kế — hai vòng cùng bò sẽ giật khung chat qua lại mỗi
  /// frame tới khi cả hai hết lượt thử.
  Future<bool> _ensureMessageVisible(
    List<ChatItem> items,
    String id, {
    double alignment = 0.5,
    required int generation,
  }) async {
    final targetIndex = items.indexWhere((item) => item.containsMessage(id));
    if (targetIndex < 0 || !_scroll.hasClients) return false;
    final anchorId = items[targetIndex].visibleAnchorIdFor(id);

    _activeScrollHunts++;
    try {
      for (int step = 0; step < _maxScrollHuntSteps; step++) {
        if (!_isStateActive ||
            !_scroll.hasClients ||
            !_isCurrentJump(generation)) {
          return false;
        }

        final targetContext = _messageKeys[anchorId]?.currentContext;
        if (targetContext != null) {
          await Scrollable.ensureVisible(
            targetContext,
            alignment: alignment,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOut,
          );
          return true;
        }

        final position = _scroll.position;
        final viewport = position.viewportDimension;

        // maxScrollExtent của ListView chỉ là ƯỚC LƯỢNG (ngoại suy từ các item
        // đã dựng) cho tới khi item cuối được dựng. Đứng giữa một tin rất cao
        // thì chỉ dựng được mình nó, chiều cao "đo được" bị thổi lên bằng cả
        // khung nhìn và bước nhảy vượt quá đầu thật của danh sách: khung nhìn
        // rỗng, không còn item nào để định hướng. Kéo về trong biên rồi đo lại.
        if (position.outOfRange) {
          _scroll.jumpTo(
            position.pixels.clamp(
              position.minScrollExtent,
              position.maxScrollExtent,
            ),
          );
          await WidgetsBinding.instance.endOfFrame;
          continue;
        }

        final rendered = step == 0 ? null : _renderedIndexRange(items);
        double target;
        if (rendered == null) {
          // Bước đầu, hoặc khung nhìn chỉ toàn mục không neo được (vạch ngày,
          // tin hệ thống): nhảy thô theo ước lượng. Ước lượng không đổi giữa
          // các bước, nên lần sau vẫn trúng chỗ cũ thì kiểm tra bên dưới dừng.
          target = _estimatedOffsetOf(items, targetIndex) - viewport / 2;
        } else {
          // ListView reverse=true: item cũ hơn (index nhỏ) nằm về phía
          // maxScrollExtent, nên đi tới tin cũ = tăng offset.
          final goOlder = targetIndex < rendered.min;
          final indexGap = goOlder
              ? rendered.min - targetIndex
              : targetIndex - rendered.max;
          // Chiều cao trung bình ĐO ĐƯỢC của phần đang hiển thị — sát thực tế
          // hơn hàm ước lượng, nhờ đó bước nhảy co giãn theo khoảng cách còn
          // lại thay vì lết đều từng viewport (tin nhiều dòng / nhiều ảnh làm
          // ước lượng lệch cả chục lần).
          final measuredItemHeight =
              viewport / (rendered.max - rendered.min + 1).clamp(1, 1000);
          final stride = (indexGap * measuredItemHeight).clamp(
            viewport * 0.8,
            viewport * 12,
          );
          target = position.pixels + (goOlder ? stride : -stride);
        }

        final clamped = target.clamp(0.0, position.maxScrollExtent);
        if (step > 0 && (clamped - position.pixels).abs() < 1) {
          return false; // không còn chỗ mới để đi mà vẫn chưa dựng được item
        }
        _scroll.jumpTo(clamped);
        await WidgetsBinding.instance.endOfFrame;
      }
      return false;
    } finally {
      _activeScrollHunts--;
    }
  }

  /// Offset ước lượng của item thứ [index] (dùng cho cú nhảy thô đầu tiên).
  double _estimatedOffsetOf(List<ChatItem> items, int index) {
    final interactions = _container.read(chatInteractionsProvider(_channel));
    double offset = 0;
    // reverse=true nên offset 0 nằm ở item mới nhất (cuối danh sách).
    for (int i = items.length - 1; i > index; i--) {
      offset += _estimateItemHeight(items[i], interactions);
    }
    return offset;
  }

  /// Khoảng index của các item ĐANG được dựng — nguồn duy nhất biết ta đang
  /// đứng ở đâu trong danh sách khi item đích chưa có mặt.
  ({int min, int max})? _renderedIndexRange(List<ChatItem> items) {
    int? min;
    int? max;
    for (int i = 0; i < items.length; i++) {
      final messageId = items[i].renderedMessageId;
      if (messageId == null) continue;
      if (_messageKeys[messageId]?.currentContext == null) continue;
      min ??= i;
      max = i;
    }
    if (min == null || max == null) return null;
    return (min: min, max: max);
  }

  String? get _currentConversationId {
    final active = ref.read(activePeerStateProvider);
    return active?.conversationId;
  }

  /// Panel thông tin mở cạnh (hoặc đè lên) màn này phải thấy ngay nội dung vừa
  /// đổi — spec 013 FR-033. Panel không mở thì invalidate là no-op.
  void _refreshInfoPanel(
    List<ProviderOrFamily> Function(String conversationId) providersOf,
  ) {
    final conversationId = _currentConversationId;
    if (conversationId == null) return;
    for (final provider in providersOf(conversationId)) {
      ref.invalidate(provider);
    }
  }

  /// Danh sách người đã xem [message] — cho modal "Trạng thái tin nhắn".
  ///
  /// "Đã xem" = đã đọc tới hoặc vượt qua tin này (`lastReadTs >= message.ts`),
  /// KHÁC với chấm-đọc trên bong bóng (chỉ gắn ở tin cuối mỗi người đọc). Bỏ
  /// qua chính mình và người gửi. DM chỉ có ý nghĩa với tin do mình gửi.
  List<MessageSeenEntry> _seenEntriesFor(
    ChatMessage message, {
    Avatar? dmAvatar,
  }) {
    final entries = <MessageSeenEntry>[];
    if (_isRoom) {
      for (final member in _roomMembers.values) {
        if (member.userId == _myId || member.userId == message.from) continue;
        final pos = _membersReadPositions[member.userId];
        if (pos == null || pos.ts < message.ts) continue;
        entries.add(
          MessageSeenEntry(
            displayName: member.displayName,
            seed: member.userId,
            avatar: member.avatar,
            seenAt: DateTime.fromMillisecondsSinceEpoch(pos.ts),
          ),
        );
      }
      entries.sort((a, b) => a.seenAt.compareTo(b.seenAt));
    } else if (message.from == _myId) {
      final pos = _membersReadPositions[widget.peerId];
      if (pos != null && pos.ts >= message.ts) {
        entries.add(
          MessageSeenEntry(
            displayName: _displayName,
            seed: widget.peerId,
            avatar: dmAvatar ?? _peerAvatar,
            seenAt: DateTime.fromMillisecondsSinceEpoch(pos.ts),
          ),
        );
      }
    }
    return entries;
  }

  void _onMessageVisible(String messageId, int ts) {
    if (_isRoom && _roomMemberCount > 50) return;

    if (_tempMaxSeenTs == null || ts > _tempMaxSeenTs!) {
      _tempMaxSeenId = messageId;
      _tempMaxSeenTs = ts;
    }

    _seenDebounceTimer?.cancel();
    _seenDebounceTimer = Timer(const Duration(milliseconds: 500), () {
      _sendReadReceipt();
    });
  }

  void _sendReadReceipt() async {
    // KHÔNG đánh dấu đã đọc khi cửa sổ không được focus (chạy nền / desktop mất
    // focus). Tin render trong cửa sổ nền không tính là "đã nhìn thấy"; nếu vẫn
    // gửi read receipt thì badge chưa-đọc vừa tăng sẽ bị xóa ngay (server phát
    // lại message.read → markReadLocally). Giữ nguyên _tempMaxSeenId/Ts để flush
    // khi focus trở lại (xem listener trong build).
    final isAppFocused =
        _container.read(focusTrackerProvider) == AppLifecycleState.resumed;
    if (!isAppFocused) return;

    final targetId = _tempMaxSeenId;
    final targetTs = _tempMaxSeenTs;
    if (targetId == null || targetTs == null) return;
    if (_myLastSeenTs != null && targetTs <= _myLastSeenTs!) return;

    try {
      final convId = _currentConversationId;
      if (convId != null && convId.isNotEmpty) {
        await _container
            .read(conversationRepositoryProvider)
            .markConversationAsRead(convId, messageId: targetId);
        _myLastSeenId = targetId;
        _myLastSeenTs = targetTs;
      }
    } catch (e) {
      // Bo qua loi mang
    }
  }

  Widget _buildSearchHeader(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final searchState =
        ref.watch(chatSearchProvider(widget.peerId)).valueOrNull ??
        const ChatSearchState();

    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
            onPressed: () {
              ref.read(chatSearchOpenProvider.notifier).state = false;
              ref.read(chatSearchProvider(widget.peerId).notifier).clearAll();
              ref
                      .read(activeSearchIndexProvider(widget.peerId).notifier)
                      .state =
                  -1;
              _searchController.clear();
            },
          ),
          Expanded(
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F2F4),
                borderRadius: BorderRadius.circular(20),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.search,
                    color: AppColors.textSecondary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: l10n.enterKeywordsToSearch,
                        hintStyle: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: (val) {
                        ref
                            .read(chatSearchProvider(widget.peerId).notifier)
                            .setQuery(val);
                      },
                    ),
                  ),
                  if (searchState.query.isNotEmpty)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () {
                          _searchController.clear();
                          ref
                              .read(chatSearchProvider(widget.peerId).notifier)
                              .clearAll();
                          ref
                                  .read(
                                    activeSearchIndexProvider(
                                      widget.peerId,
                                    ).notifier,
                                  )
                                  .state =
                              -1;
                        },
                        child: const Icon(
                          Icons.cancel,
                          color: AppColors.textSecondary,
                          size: 18,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  void _goToSearchResult(int index) {
    final results =
        ref.read(chatSearchProvider(widget.peerId)).valueOrNull?.results ??
        const [];
    if (index < 0 || index >= results.length) return;
    ref.read(activeSearchIndexProvider(widget.peerId).notifier).state = index;
    _applyHighlight(results[index].messageId);
  }

  /// ⌘F / Ctrl+F: mở thanh tìm, hoặc đưa con trỏ về ô tìm nếu đã mở.
  void _openSearchFromShortcut() {
    ref.read(chatSearchOpenProvider.notifier).state = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  void _closeInlineSearch() {
    ref.read(chatSearchOpenProvider.notifier).state = false;
    ref.read(chatSearchProvider(widget.peerId).notifier).clearAll();
    ref.read(activeSearchIndexProvider(widget.peerId).notifier).state = -1;
    _searchController.clear();
  }

  /// Thanh tìm trong chat trên máy tính, kiểu Viber: ô tìm, "n/tổng", ‹ › để
  /// nhảy giữa các kết quả (‹ về tin cũ hơn), ✕ đóng. Enter cũng nhảy tới kết
  /// quả cũ hơn kế tiếp.
  Widget _buildInlineSearchBar(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final searchState =
        ref.watch(chatSearchProvider(widget.peerId)).valueOrNull ??
        const ChatSearchState();
    final activeIndex = ref.watch(activeSearchIndexProvider(widget.peerId));
    final results = searchState.results;
    final hasResults =
        searchState.query.trim().isNotEmpty && results.isNotEmpty;
    final canOlder = hasResults && activeIndex < results.length - 1;
    final canNewer = hasResults && activeIndex > 0;

    Widget arrow(IconData icon, bool enabled, VoidCallback onTap) => IconButton(
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 20),
      color: AppColors.textSecondary,
      disabledColor: AppColors.textWeak,
      onPressed: enabled ? onTap : null,
    );

    return Container(
      height: 52,
      decoration: const BoxDecoration(
        color: AppColors.paneBg,
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          const Icon(AppIcons.search, size: 20, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              autofocus: true,
              textInputAction: TextInputAction.search,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: l10n.enterKeywordsToSearch,
                hintStyle: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textWeak,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (value) => ref
                  .read(chatSearchProvider(widget.peerId).notifier)
                  .setQuery(value),
              onSubmitted: (_) {
                if (canOlder) _goToSearchResult(activeIndex + 1);
                _searchFocusNode.requestFocus();
              },
            ),
          ),
          if (searchState.loading)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (searchState.query.trim().isNotEmpty)
            Text(
              results.isEmpty
                  ? '0/0'
                  : '${activeIndex < 0 ? 0 : activeIndex + 1}/${results.length}',
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          const SizedBox(width: 4),
          arrow(
            AppIcons.previous,
            canOlder,
            () => _goToSearchResult(activeIndex + 1),
          ),
          arrow(
            AppIcons.next,
            canNewer,
            () => _goToSearchResult(activeIndex - 1),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: l10n.closeSearch,
            icon: const Icon(AppIcons.close, size: 20),
            color: AppColors.textSecondary,
            onPressed: _closeInlineSearch,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchNavBar(BuildContext context) {
    final searchAsync = ref.watch(chatSearchProvider(widget.peerId));
    final searchState = searchAsync.valueOrNull ?? const ChatSearchState();
    final activeIndex = ref.watch(activeSearchIndexProvider(widget.peerId));
    final results = searchState.results;

    String labelText = '';
    bool showArrows = false;

    if (searchState.query.trim().isEmpty) {
      labelText = AppLocalizations.of(context)!.chatSearchPrompt;
    } else if (searchState.loading) {
      labelText = AppLocalizations.of(context)!.chatSearchLoading;
    } else if (results.isEmpty) {
      labelText = AppLocalizations.of(context)!.globalSearchEmptyResult;
    } else {
      labelText = AppLocalizations.of(
        context,
      )!.chatSearchResultIndex(activeIndex + 1, results.length);
      showArrows = true;
    }

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF4F5F7),
        border: Border(top: BorderSide(color: AppColors.divider, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            if (searchState.loading) ...[
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                labelText,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (showArrows) ...[
              IconButton(
                icon: const Icon(Icons.keyboard_arrow_up, size: 28),
                color: activeIndex < results.length - 1
                    ? AppColors.brandBlue
                    : Colors.grey,
                onPressed: activeIndex < results.length - 1
                    ? () {
                        final nextIndex = activeIndex + 1;
                        ref
                                .read(
                                  activeSearchIndexProvider(
                                    widget.peerId,
                                  ).notifier,
                                )
                                .state =
                            nextIndex;
                        _applyHighlight(results[nextIndex].messageId);
                      }
                    : null,
              ),
              IconButton(
                icon: const Icon(Icons.keyboard_arrow_down, size: 28),
                color: activeIndex > 0 ? AppColors.brandBlue : Colors.grey,
                onPressed: activeIndex > 0
                    ? () {
                        final nextIndex = activeIndex - 1;
                        ref
                                .read(
                                  activeSearchIndexProvider(
                                    widget.peerId,
                                  ).notifier,
                                )
                                .state =
                            nextIndex;
                        _applyHighlight(results[nextIndex].messageId);
                      }
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Feature 014 — Strip avatar mini của các thành viên đầu trong welcome card.
/// Render dạng row 32px avatar overlap (giống Zalo) — tối đa 4 avatar.
/// Wrapper trung gian dùng trong `_buildItems` — gộp message & pin event
/// vào cùng một timeline để loop một lần và tính cluster đúng.
/// List đếm revision: mọi mutation của ListBase đều đi qua `length=` / `[]=`
/// nên revision tăng ở bất kỳ add/sort/clear/removeWhere/gán phần tử nào.
/// Dùng làm khoá cache cho `_buildItems` — so sánh int thay vì deep-compare.
class _RevisionedList<E> extends ListBase<E> {
  final List<E> _inner = [];
  int revision = 0;

  @override
  int get length => _inner.length;

  @override
  set length(int newLength) {
    revision++;
    _inner.length = newLength;
  }

  @override
  E operator [](int index) => _inner[index];

  @override
  void operator []=(int index, E value) {
    revision++;
    _inner[index] = value;
  }

  @override
  void add(E element) {
    revision++;
    _inner.add(element);
  }

  /// Bỏ [count] phần tử đầu danh sách. `ListBase.removeRange` cũng làm được
  /// nhưng đi qua `setRange` + `length=` nên tốn O(n) lượt tăng revision và
  /// một vòng copy thừa.
  void removeFirst(int count) {
    if (count <= 0) return;
    revision++;
    _inner.removeRange(0, count.clamp(0, _inner.length));
  }

  @override
  void sort([int Function(E a, E b)? compare]) {
    revision++;
    _inner.sort(compare);
  }
}

class _MergedEntry {
  _MergedEntry.message(this.message) : pinEvent = null;
  _MergedEntry.pinEvent(this.pinEvent) : message = null;

  final ChatMessage? message;
  final PinEventEntry? pinEvent;

  DateTime get dateTime =>
      message != null ? message!.dateTime : pinEvent!.dateTime;
}
