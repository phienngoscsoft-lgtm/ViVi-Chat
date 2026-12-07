import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:chat_frontend/l10n/app_localizations.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/message_repository.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/conversation_info.dart';
import '../../../data/models/note.dart';
import '../../../data/models/poll.dart';
import '../../../data/note_repository.dart';
import '../../../data/poll_repository.dart';
import '../../../data/room_repository.dart';
import '../../../services/centrifugo_service.dart';
import '../../profile/profile_state.dart';
import '../room/room_state.dart';
import '../search/chat_search_state.dart';
import '../widgets/avatar_with_presence.dart';
import '../widgets/poll_card.dart';
import '../widgets/poll_context_menu.dart';
import '../widgets/poll_detail_sheet.dart';
import '../widgets/poll_dialog.dart';
import '../widgets/poll_dialog_shell.dart';
import 'board_card_menus.dart';
import 'conversation_info_state.dart';
import 'note_editor_dialog.dart';
import 'note_view_dialog.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../core/l10n/current_l10n.dart';

/// Tab đang chọn trong Bảng tin hội thoại.
enum BoardTab { all, pinned, note, poll }

/// Loại nội dung tạo được từ nút `+` ở header.
enum _CreateAction { poll, note }

/// Feature 027 — "Bảng tin hội thoại": gom những nội dung sống ngoài dòng tin
/// nhắn (tin đã ghim, ghi chú, bình chọn) về một chỗ, có tab lọc.
///
/// Mở dạng subview trong panel thông tin, cùng khuôn với `ReminderBoardView`.
///
/// Màn tự chủ: tự tạo/sửa/xoá ghi chú, tự tạo và mở bình chọn, và tự lắng nghe
/// kênh realtime của hội thoại để cập nhật khi người khác (hoặc chính mình ở
/// khung chat) ghim tin / tạo bình chọn / đổi ghi chú.
class ConversationBoardView extends ConsumerStatefulWidget {
  const ConversationBoardView({
    super.key,
    required this.conversationId,
    required this.peerId,
    required this.isRoom,
    required this.myUserId,
    this.canModerate = false,
  });

  final String conversationId;
  final String peerId;
  final bool isRoom;
  final String myUserId;

  /// Quản trị viên nhóm — xoá được ghi chú của người khác (nhưng không sửa).
  final bool canModerate;

  @override
  ConsumerState<ConversationBoardView> createState() =>
      _ConversationBoardViewState();
}

class _ConversationBoardViewState extends ConsumerState<ConversationBoardView> {
  BoardTab _tab = BoardTab.all;
  bool _loading = true;
  String? _error;
  List<PinnedMessage> _pins = const [];
  List<Poll> _polls = const [];
  List<Note> _notes = const [];

  /// Bình chọn đang mở hộp thoại. Hộp thoại nằm trên Navigator riêng, ngoài cây
  /// widget của danh sách, nên phải đẩy bản mới qua notifier này thì nó mới
  /// cập nhật theo realtime.
  final ValueNotifier<Poll?> _openPoll = ValueNotifier<Poll?>(null);

  StreamSubscription<ChatEvent>? _eventSub;
  Timer? _reloadDebounce;

  /// `centrifugoServiceProvider` là autoDispose — giữ một listener sống suốt
  /// vòng đời bảng tin để service không bị huỷ khi khung chat không còn giữ.
  ProviderSubscription<CentrifugoService>? _serviceKeepAlive;

  /// DM chưa có tin nhắn nào thì `conversationId` là khoá tổng hợp phía client,
  /// backend không tra được — khi đó gửi `peerId` để backend tự resolve.
  String? get _apiConversationId =>
      ConversationInfo.isRealConversationId(widget.conversationId)
      ? widget.conversationId
      : null;

  /// Kênh realtime của hội thoại đang mở — cùng công thức với `ChatScreen`.
  String get _channel {
    if (widget.isRoom) return 'chat:room:${widget.peerId}';
    final ids = [widget.myUserId, widget.peerId]..sort();
    return 'chat:dm:${ids[0]}_${ids[1]}';
  }

  @override
  void initState() {
    super.initState();
    _load();
    _listenToConversation();
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    _eventSub?.cancel();
    _serviceKeepAlive?.close();
    _openPoll.dispose();
    super.dispose();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final polls = await ref
          .read(pollRepositoryProvider)
          .listForBoard(
            conversationId: _apiConversationId,
            peerId: _apiConversationId == null ? widget.peerId : null,
          );
      final notes = await ref
          .read(noteRepositoryProvider)
          .list(
            conversationId: _apiConversationId,
            peerId: _apiConversationId == null ? widget.peerId : null,
          );
      final pins = widget.isRoom
          ? (await ref.read(roomRepositoryProvider).listPinsRoom(widget.peerId))
                .items
          : await ref.read(messageRepositoryProvider).listPinsDm(widget.peerId);
      if (!mounted) return;
      setState(() {
        _polls = polls;
        _notes = notes;
        _pins = pins;
        _loading = false;
        _error = null;
      });
      _syncOpenPoll();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e);
        _loading = false;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Realtime
  // ---------------------------------------------------------------------------

  void _listenToConversation() {
    _serviceKeepAlive = ref.listenManual(centrifugoServiceProvider, (_, _) {});
    final service = ref.read(centrifugoServiceProvider);
    _eventSub = service
        .subscribeChannel(_channel)
        .listen(
          _onConversationEvent,
          // Lỗi kết nối đã có banner realtime ở khung chat báo; bảng tin chỉ
          // cần không vỡ, dữ liệu vẫn còn từ lần nạp gần nhất.
          onError: (_) {},
        );
  }

  void _onConversationEvent(ChatEvent event) {
    switch (event) {
      // Vote / đóng bình chọn mang sẵn snapshot đầy đủ → vá tại chỗ, không gọi
      // lại mạng.
      case ChatPollUpdatedEvent(:final poll):
        _applyPollUpdate(poll);
      // Bình chọn mới tới dưới dạng một tin nhắn poll.
      case ChatMessageEvent(:final message):
        if (message.poll != null) _scheduleReload();
      case ChatNoteEvent():
      case ChatPinEvent():
      // Tin bị thu hồi thì cũng rời danh sách ghim.
      case ChatRecalledEvent():
        _scheduleReload();
      default:
        break;
    }
  }

  /// Nạp lại cả ba nguồn sau một nhịp ngắn. Debounce vì một hành động thường
  /// kéo theo vài sự kiện sát nhau (vd tạo ghi chú = `note.created` + tin hệ
  /// thống), gộp lại thành một lần gọi.
  void _scheduleReload() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) unawaited(_load(showSpinner: false));
    });
  }

  // ---------------------------------------------------------------------------
  // Ghi chú
  // ---------------------------------------------------------------------------

  Future<void> _createNote() async {
    final draft = await showNoteEditor(context);
    if (draft == null || !mounted) return;
    try {
      await ref
          .read(noteRepositoryProvider)
          .create(
            conversationId: _apiConversationId,
            peerId: _apiConversationId == null ? widget.peerId : null,
            content: draft.content,
            pinned: draft.pinned,
          );
      await _load(showSpinner: false);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.noteCreateFailedAction,
        );
    }
  }

  Future<void> _editNote(Note note) async {
    final draft = await showNoteEditor(
      context,
      initialContent: note.content,
      initialPinned: note.pinned,
    );
    if (draft == null || !mounted) return;
    try {
      await ref
          .read(noteRepositoryProvider)
          .applyDraft(note, content: draft.content, pinned: draft.pinned);
      await _load(showSpinner: false);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.noteEditFailedAction,
        );
    }
  }

  /// Chạm vào thẻ ghi chú → hộp thoại xem (chỉ đọc), giống hệt khi chạm ghi chú
  /// trên băng ghim đầu khung chat.
  Future<void> _openNote(Note note) async {
    final action = await showNoteViewer(
      context,
      note: note,
      canEdit: note.creatorId == widget.myUserId,
    );
    if (action == NoteViewAction.edit && mounted) await _editNote(note);
  }

  Future<void> _toggleNotePin(Note note) async {
    try {
      await ref.read(noteRepositoryProvider).setPinned(note.id, !note.pinned);
      await _load(showSpinner: false);
    } catch (e) {
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.notePinToggleFailed(
            note.pinned
                ? AppLocalizations.of(context)!.unpinVerb
                : AppLocalizations.of(context)!.pinVerb,
            friendlyErrorMessage(e),
          ),
        );
      }
    }
  }

  Future<void> _deleteNote(Note note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.deleteNoteTitle),
        content: Text(AppLocalizations.of(context)!.deleteNoteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              AppLocalizations.of(context)!.deleteLabel,
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(noteRepositoryProvider).delete(note.id);
      await _load(showSpinner: false);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.deleteNoteFailed,
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Bình chọn
  // ---------------------------------------------------------------------------

  Future<void> _createPoll() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const PollDialog(),
    );
    if (result == null || !mounted) return;
    try {
      await ref
          .read(pollRepositoryProvider)
          .createPoll(
            conversationId: widget.isRoom ? widget.peerId : null,
            peerId: widget.isRoom ? null : widget.peerId,
            question: result['question'] as String,
            options: (result['options'] as List).cast<String>(),
            allowMultiple: result['allowMultiple'] as bool,
          );
      await _load(showSpinner: false);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.pollCreateFailedAction,
        );
    }
  }

  Future<void> _openPollDialog(Poll poll, PollDialogPage page) async {
    _openPoll.value = poll;
    await showPollDialog(
      context,
      poll: _openPoll,
      myUserId: widget.myUserId,
      creatorLabel: AppLocalizations.of(
        context,
      )!.createdByName(_profileOf(poll.creatorId).label),
      resolveVoters: _pollVotersOf,
      onSubmitVote: (optionIds) => _vote(poll.id, optionIds),
      initialPage: page,
      actions: _pollDialogActions(poll),
    );
    _openPoll.value = null;
  }

  /// Cùng giới hạn với menu ngữ cảnh của thẻ bình chọn trong bảng tin: chỉ gỡ
  /// ghim được (không ghim mới, không chia sẻ) vì không có tin nhắn gốc —
  /// xem [_pinnedMessageIdOfPoll].
  PollDialogActions _pollDialogActions(Poll poll) {
    final pinnedMessageId = _pinnedMessageIdOfPoll(poll.id);
    final canClose = poll.creatorId == widget.myUserId || widget.canModerate;
    return PollDialogActions(
      isPinned: () => pinnedMessageId != null,
      onTogglePin: pinnedMessageId == null
          ? null
          : () => _unpinMessage(pinnedMessageId),
      onClosePoll: canClose ? () => _closePoll(poll.id) : null,
    );
  }

  Future<void> _vote(String pollId, List<String> optionIds) async {
    try {
      final updated = await ref
          .read(pollRepositoryProvider)
          .vote(pollId, optionIds);
      _applyPollUpdate(updated);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.pollVoteFailedAction,
        );
    }
  }

  void _applyPollUpdate(Poll poll) {
    if (!mounted) return;
    final index = _polls.indexWhere((p) => p.id == poll.id);
    if (index == -1) {
      // Bình chọn chưa có trong danh sách (vd vừa tạo ở khung chat) → nạp lại.
      _scheduleReload();
      return;
    }
    setState(() => _polls = [..._polls]..[index] = poll);
    if (_openPoll.value?.id == poll.id) _openPoll.value = poll;
  }

  /// Đẩy bản vừa nạp vào hộp thoại đang mở, nếu có.
  void _syncOpenPoll() {
    final open = _openPoll.value;
    if (open == null) return;
    for (final poll in _polls) {
      if (poll.id == open.id) {
        _openPoll.value = poll;
        return;
      }
    }
  }

  List<PollVoter> _pollVotersOf(List<String> userIds) => [
    for (final userId in userIds) _pollVoterOf(userId),
  ];

  PollVoter _pollVoterOf(String userId) {
    final profile = _profileOf(userId);
    return PollVoter(
      userId: userId,
      displayName: profile.displayName,
      avatar: profile.avatar,
      isMe: profile.isMe,
      hasLeft: profile.hasLeft,
    );
  }

  // ---------------------------------------------------------------------------
  // Tin đã ghim
  // ---------------------------------------------------------------------------

  /// Nhảy tới tin gốc trong khung chat. Cùng cơ chế với kết quả tìm kiếm:
  /// `ChatScreen` lắng nghe provider này rồi cuộn + highlight 2 giây.
  void _jumpToMessage(String messageId) {
    ref.read(highlightedMessageIdProvider.notifier).state = MessageHighlight(
      messageId: messageId,
      peerId: widget.peerId,
    );
    // Mobile: panel là route riêng chồng lên khung chat → phải quay lại mới
    // thấy tin. Desktop: panel nằm cạnh khung chat nên giữ nguyên bảng tin.
    if (usesMobileUi(context) && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  /// Id các bình chọn đang được ghim — dùng tô nền nổi cho mục đang ghim.
  Set<String> get _pinnedPollIds => {
    for (final pin in _pins)
      if (pin.message.poll != null) pin.message.poll!.id,
  };

  /// Id tin nhắn chứa bình chọn [pollId], **chỉ khi** bình chọn đó đang ghim.
  ///
  /// Bảng tin nạp bình chọn dưới dạng `Poll` (không kèm `messageId`) nên đường
  /// duy nhất để biết tin gốc là tra ngược danh sách ghim. Hệ quả: gỡ ghim được
  /// bình chọn đang ghim, nhưng ghim mới thì phải làm từ khung chat.
  String? _pinnedMessageIdOfPoll(String pollId) {
    for (final pin in _pins) {
      if (pin.message.poll?.id == pollId) return pin.message.id;
    }
    return null;
  }

  /// Gỡ ghim một tin nhắn (kể cả tin nhắn chứa bình chọn). Danh sách nạp lại
  /// ngay thay vì chờ sự kiện realtime để thẻ biến mất tức thì.
  Future<void> _unpinMessage(String messageId) async {
    try {
      await ref.read(messageRepositoryProvider).setPin(messageId, false);
      await _load(showSpinner: false);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.unpinFailedAction,
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Menu ngữ cảnh (chuột phải trên desktop, nhấn giữ trên mobile)
  // ---------------------------------------------------------------------------

  Future<void> _openPinnedMenu(PinnedMessage pin, Offset position) async {
    final action = await showPinnedMessageContextMenu(
      context,
      globalPosition: position,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case PinnedMessageMenuAction.jumpToMessage:
        _jumpToMessage(pin.message.id);
      case PinnedMessageMenuAction.unpin:
        await _unpinMessage(pin.message.id);
    }
  }

  Future<void> _openNoteMenu(Note note, Offset position) async {
    final isAuthor = note.creatorId == widget.myUserId;
    final action = await showNoteContextMenu(
      context,
      globalPosition: position,
      isPinned: note.pinned,
      canEdit: isAuthor,
      // Ghim và xoá cùng một mức quyền: tác giả hoặc quản trị viên.
      canModerate: isAuthor || widget.canModerate,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case NoteMenuAction.view:
        await _openNote(note);
      case NoteMenuAction.edit:
        await _editNote(note);
      case NoteMenuAction.togglePin:
        await _toggleNotePin(note);
      case NoteMenuAction.delete:
        await _deleteNote(note);
    }
  }

  Future<void> _openPollMenu(Poll poll, Offset position) async {
    final pinnedMessageId = _pinnedMessageIdOfPoll(poll.id);
    final action = await showPollContextMenu(
      context,
      globalPosition: position,
      isPinned: pinnedMessageId != null,
      canVote: !poll.closed,
      canClose:
          !poll.closed &&
          (poll.creatorId == widget.myUserId || widget.canModerate),
      // Chỉ gỡ ghim được từ đây, và không chia sẻ được vì bảng tin không giữ
      // tin nhắn gốc của bình chọn — xem [_pinnedMessageIdOfPoll].
      canTogglePin: pinnedMessageId != null,
      canShare: false,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case PollMenuAction.vote:
        await _openPollDialog(poll, PollDialogPage.vote);
      case PollMenuAction.viewDetail:
        await _openPollDialog(poll, PollDialogPage.detail);
      case PollMenuAction.togglePin:
        if (pinnedMessageId != null) await _unpinMessage(pinnedMessageId);
      case PollMenuAction.closePoll:
        await _closePoll(poll.id);
      // Bảng tin không giữ tin nhắn chứa bình chọn nên không có hai lối này:
      // chia sẻ đã tắt qua `canShare: false`, còn "Xem bình chọn" chỉ xuất hiện
      // trên thẻ chia sẻ trong khung chat.
      case PollMenuAction.shareInGroup:
      case PollMenuAction.openSource:
        break;
    }
  }

  Future<void> _closePoll(String pollId) async {
    try {
      final updated = await ref.read(pollRepositoryProvider).close(pollId);
      _applyPollUpdate(updated);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.endPollFailed,
        );
    }
  }

  /// Tin đã ghim **không phải** bình chọn.
  ///
  /// Bình chọn đã ghim xuất hiện ở cả hai nguồn (danh sách bình chọn và danh
  /// sách ghim) nên phải lọc ra khỏi một bên, nếu không nó hiện hai lần trong
  /// tab "Tất cả".
  List<PinnedMessage> get _otherPins =>
      _pins.where((pin) => pin.message.poll == null).toList(growable: false);

  // ---------------------------------------------------------------------------
  // Danh tính thành viên
  // ---------------------------------------------------------------------------

  /// Tên + ảnh đại diện của một thành viên, tra từ dữ liệu đã có trong bộ nhớ
  /// (danh sách thành viên nhóm với ROOM; peer + chính mình với DM) nên không
  /// phát sinh truy vấn mạng nào.
  _MemberProfile _profileOf(String userId) {
    if (userId == widget.myUserId) {
      final me = ref.read(meProvider).valueOrNull;
      return _MemberProfile(
        displayName: me?.displayName ?? AppLocalizations.of(context)!.you,
        avatar: me?.avatar,
        isMe: true,
      );
    }
    if (widget.isRoom) {
      final members =
          ref.read(roomMembersProvider(widget.peerId)).valueOrNull ?? const [];
      for (final member in members) {
        if (member.userId == userId) {
          return _MemberProfile(
            displayName: member.displayName,
            avatar: member.avatar,
          );
        }
      }
      return _MemberProfile(displayName: userId, hasLeft: true);
    }
    final peer = ref
        .read(conversationInfoProvider(widget.conversationId))
        .valueOrNull
        ?.peer;
    if (peer != null && peer.id == userId) {
      return _MemberProfile(displayName: peer.displayName, avatar: peer.avatar);
    }
    return _MemberProfile(displayName: userId, hasLeft: true);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // Nạp sẵn danh bạ để tên/ảnh trong thẻ hiện đúng ngay khi có dữ liệu —
    // `_profileOf` chỉ đọc lại từ cache của hai provider này.
    if (widget.isRoom) ref.watch(roomMembersProvider(widget.peerId));
    ref.watch(meProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(),
        const Divider(height: 1, color: AppColors.divider),
        _tabBar(),
        const Divider(height: 1, color: AppColors.divider),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _header() {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, size: 18),
            tooltip: l10n.back,
            color: AppColors.textPrimary,
            onPressed: () =>
                ref.read(conversationBoardOpenProvider.notifier).state = false,
          ),
          Expanded(
            child: Text(
              l10n.conversationBoard,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          _createMenuButton(),
        ],
      ),
    );
  }

  Widget _createMenuButton() {
    final l10n = AppLocalizations.of(context)!;
    return PopupMenuButton<_CreateAction>(
      icon: const Icon(Icons.add, size: 22, color: AppColors.brandBlue),
      tooltip: l10n.createNew,
      position: PopupMenuPosition.under,
      color: Colors.white,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (action) => switch (action) {
        _CreateAction.poll => _createPoll(),
        _CreateAction.note => _createNote(),
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _CreateAction.poll,
          height: 44,
          child: Text(
            l10n.createPollButton,
            style: const TextStyle(
              fontSize: 14.5,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        PopupMenuItem(
          value: _CreateAction.note,
          height: 44,
          child: Text(
            l10n.createNoteButton,
            style: const TextStyle(
              fontSize: 14.5,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _tabBar() {
    return Row(
      children: [
        for (final tab in BoardTab.values)
          Expanded(
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              onTap: () => setState(() => _tab = tab),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    Text(
                      _tabLabel(context, tab),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: _tab == tab
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _tab == tab
                            ? AppColors.brandBlue
                            : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 2,
                      color: _tab == tab
                          ? AppColors.brandBlue
                          : Colors.transparent,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _tabLabel(BuildContext context, BoardTab tab) {
    final l10n = AppLocalizations.of(context)!;
    return switch (tab) {
      BoardTab.all => l10n.boardTabAll,
      BoardTab.pinned => l10n.boardTabPinned,
      BoardTab.note => l10n.boardTabNote,
      BoardTab.poll => l10n.boardTabPoll,
    };
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _errorState();
    }

    final pins = _tab == BoardTab.all || _tab == BoardTab.pinned
        ? _otherPins
        : const <PinnedMessage>[];
    final polls = _tab == BoardTab.all || _tab == BoardTab.poll
        ? _polls
        : const <Poll>[];
    final notes = _tab == BoardTab.all || _tab == BoardTab.note
        ? _notes
        : const <Note>[];

    if (pins.isEmpty && polls.isEmpty && notes.isEmpty) {
      return _emptyState();
    }

    return RefreshIndicator(
      onRefresh: () => _load(showSpinner: false),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        children: [
          for (final note in notes)
            _BoardCard(
              highlighted: note.pinned,
              onContextMenu: (position) => _openNoteMenu(note, position),
              child: _NoteRow(
                note: note,
                // Ưu tiên avatar backend trả kèm ghi chú (còn đúng cả khi tác
                // giả đã rời nhóm); nếu thiếu thì tra danh sách thành viên.
                creatorAvatar:
                    note.creatorAvatar ?? _profileOf(note.creatorId).avatar,
                onOpen: () => _openNote(note),
                canEdit: note.creatorId == widget.myUserId,
                // Ghim và xoá cùng một mức quyền: tác giả hoặc quản trị viên.
                canModerate:
                    note.creatorId == widget.myUserId || widget.canModerate,
                onEdit: () => _editNote(note),
                onTogglePin: () => _toggleNotePin(note),
                onDelete: () => _deleteNote(note),
              ),
            ),
          for (final poll in polls)
            _BoardCard(
              highlighted: _pinnedPollIds.contains(poll.id),
              child: PollCard(
                poll: poll,
                myUserId: widget.myUserId,
                onOpenVote: () => _openPollDialog(poll, PollDialogPage.vote),
                onOpenDetail: () =>
                    _openPollDialog(poll, PollDialogPage.detail),
                onContextMenu: (position) => _openPollMenu(poll, position),
              ),
            ),
          for (final pin in pins)
            _BoardCard(
              // Nền nổi cho mục đang ghim — mọi mục trong tab này đều đang ghim.
              highlighted: true,
              onContextMenu: (position) => _openPinnedMenu(pin, position),
              child: _PinnedRow(
                pin: pin,
                pinnedByProfile: _profileOf(pin.pinnedBy),
                senderProfile: _profileOf(pin.message.from),
                onJump: () => _jumpToMessage(pin.message.id),
              ),
            ),
          const SizedBox(height: 4),
          if (_canCreatePollHere)
            _CreateActionButton(
              label: AppLocalizations.of(context)!.createPollButton,
              onPressed: _createPoll,
            ),
          if (_canCreateNoteHere)
            _CreateActionButton(
              label: AppLocalizations.of(context)!.createNoteButton,
              onPressed: _createNote,
            ),
        ],
      ),
    );
  }

  /// Nút tạo ở cuối danh sách chỉ hiện đúng loại nội dung mà tab đang lọc: tab
  /// "Bình chọn" chỉ tạo bình chọn, tab "Ghi chú" chỉ tạo ghi chú. Tab "Tin đã
  /// ghim" không có nút nào vì ghim là hành động trên tin nhắn có sẵn, không
  /// tạo mới được từ đây. Nút `+` ở header vẫn tạo được cả hai loại.
  bool get _canCreatePollHere => _tab == BoardTab.all || _tab == BoardTab.poll;

  bool get _canCreateNoteHere => _tab == BoardTab.all || _tab == BoardTab.note;

  Widget _emptyState() {
    final l10n = AppLocalizations.of(context)!;
    final emptyMsg = switch (_tab) {
      BoardTab.all => l10n.boardEmptyAll,
      BoardTab.pinned => l10n.boardEmptyPinned,
      BoardTab.note => l10n.boardEmptyNote,
      BoardTab.poll => l10n.boardEmptyPoll,
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              emptyMsg,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
            if (_canCreatePollHere) ...[
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: _createPoll,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.brandBlue,
                  side: const BorderSide(color: AppColors.brandBlue),
                ),
                child: Text(l10n.createPollButton),
              ),
            ],
            if (_canCreateNoteHere) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _createNote,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.brandBlue,
                  side: const BorderSide(color: AppColors.brandBlue),
                ),
                child: Text(l10n.createNoteButton),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _errorState() {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              l10n.boardLoadFailed,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () => _load(), child: Text(l10n.retry)),
          ],
        ),
      ),
    );
  }
}

class _MemberProfile {
  const _MemberProfile({
    required this.displayName,
    this.avatar,
    this.isMe = false,
    this.hasLeft = false,
  });

  final String displayName;
  final Avatar? avatar;
  final bool isMe;

  final bool hasLeft;

  String getLabel(BuildContext context) =>
      hasLeft ? AppLocalizations.of(context)!.userHasLeft : displayName;
  String get label => displayName;
}

/// "Hôm nay lúc 08:21" nếu cùng ngày, còn lại "30/07 lúc 08:21".
String _timeLabel(int epochMs) {
  final at = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final now = DateTime.now();
  final hhmm =
      '${at.hour.toString().padLeft(2, '0')}:'
      '${at.minute.toString().padLeft(2, '0')}';
  final sameDay =
      at.year == now.year && at.month == now.month && at.day == now.day;
  final day = sameDay
      ? currentL10n().today
      : '${at.day.toString().padLeft(2, '0')}/'
            '${at.month.toString().padLeft(2, '0')}';
  return currentL10n().dateAt(day, hhmm);
}

/// Khung thẻ chung của mọi mục trong bảng tin. [highlighted] = mục đang được
/// ghim lên đầu hội thoại → nền xanh rất nhạt cho nổi khỏi các mục còn lại.
///
/// [onContextMenu] nhận vị trí con trỏ để menu neo đúng chỗ click. Thẻ bình
/// chọn không dùng đường này — `PollCard` tự bắt cử chỉ của nó.
class _BoardCard extends StatelessWidget {
  const _BoardCard({
    required this.child,
    required this.highlighted,
    this.onContextMenu,
  });

  final Widget child;
  final bool highlighted;
  final void Function(Offset globalPosition)? onContextMenu;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: highlighted ? const Color(0xFFEFF5FF) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: child,
    );
    if (onContextMenu == null) return card;
    return GestureDetector(
      // `opaque` để cả khoảng trống trong thẻ cũng mở được menu. Chạm thường
      // vào nội dung (liên kết "Xem tin nhắn", nút "…") vẫn về widget con vì
      // con được hit-test trước.
      behavior: HitTestBehavior.opaque,
      onSecondaryTapDown: (details) => onContextMenu!(details.globalPosition),
      onLongPressStart: (details) => onContextMenu!(details.globalPosition),
      child: card,
    );
  }
}

/// Một tin nhắn đã ghim trong bảng tin — cùng khuôn với thẻ ghi chú: ảnh đại
/// diện + tên người ghim + nhãn loại, rồi tên người gửi + nội dung tin, cuối
/// cùng là thời điểm và liên kết nhảy tới tin gốc.
class _PinnedRow extends StatelessWidget {
  const _PinnedRow({
    required this.pin,
    required this.pinnedByProfile,
    required this.senderProfile,
    required this.onJump,
  });

  final PinnedMessage pin;
  final _MemberProfile pinnedByProfile;
  final _MemberProfile senderProfile;
  final VoidCallback onJump;

  /// Tin không có chữ (ảnh, tệp, nhãn dán…) vẫn phải đọc được là loại gì.
  String _preview(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Tin nhắc hẹn không mang chữ — lấy tiêu đề nhắc hẹn làm nội dung xem trước,
    // nếu không dòng ghim chỉ hiện "[Tin nhắn]".
    final appointment = pin.message.appointment;
    if (appointment != null) return appointment.title;
    final text = pin.message.text.trim();
    if (text.isNotEmpty) return text;
    return switch (pin.message.contentType) {
      'image' => l10n.photoTag,
      'video' => l10n.videoTag,
      'file' => l10n.fileTag,
      'sticker' => l10n.stickerTag,
      'location' => l10n.locationTag,
      _ => l10n.messageTag,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AvatarWithPresence(
                displayName: pinnedByProfile.getLabel(context),
                seed: pin.pinnedBy,
                avatar: pinnedByProfile.avatar,
                size: 28,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pinnedByProfile.getLabel(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.push_pin_outlined,
                          size: 13,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          l10n.pinnedMessageTag,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            senderProfile.getLabel(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _preview(context),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              height: 1.35,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                _timeLabel(pin.message.ts),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const Text(
                '  |  ',
                style: TextStyle(fontSize: 12, color: AppColors.divider),
              ),
              InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: onJump,
                child: Text(
                  l10n.viewMessage,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.brandBlue,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Một ghi chú trong bảng tin — khuôn theo ảnh tham chiếu Zalo: ảnh đại diện +
/// tên tác giả + nhãn loại, nội dung, rồi thời điểm.
class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.note,
    required this.creatorAvatar,
    required this.onOpen,
    required this.canEdit,
    required this.canModerate,
    required this.onEdit,
    required this.onTogglePin,
    required this.onDelete,
  });

  final Note note;

  /// Ảnh đại diện tác giả — null khi chưa đặt avatar.
  final Avatar? creatorAvatar;

  /// Chạm vào thẻ (ngoài nút "…") → mở hộp thoại xem ghi chú.
  final VoidCallback onOpen;

  /// Chỉ tác giả sửa được nội dung.
  final bool canEdit;

  /// Tác giả hoặc quản trị viên nhóm — ghim và xoá được.
  final bool canModerate;

  final VoidCallback onEdit;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onOpen,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AvatarWithPresence(
                  displayName: note.creatorDisplayName,
                  seed: note.creatorId,
                  avatar: creatorAvatar,
                  size: 28,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        note.creatorDisplayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(
                            Icons.description_outlined,
                            size: 13,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n.noteTag,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (note.pinned) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.push_pin,
                              size: 12,
                              color: AppColors.brandBlue,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              l10n.statusPinned,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.brandBlue,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (canEdit || canModerate)
                  PopupMenuButton<String>(
                    icon: const Icon(
                      Icons.more_horiz,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    tooltip: l10n.noteOptions,
                    onSelected: (value) => switch (value) {
                      'edit' => onEdit(),
                      'pin' => onTogglePin(),
                      _ => onDelete(),
                    },
                    itemBuilder: (_) => [
                      if (canEdit)
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(l10n.editLabel),
                        ),
                      if (canModerate)
                        PopupMenuItem(
                          value: 'pin',
                          child: Text(
                            note.pinned ? l10n.unpinNote : l10n.pinNote,
                          ),
                        ),
                      if (canModerate)
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            l10n.deleteLabel,
                            style: const TextStyle(color: AppColors.danger),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(
                note.content,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${_timeLabel(note.createdAt)}${note.edited ? ' · ${l10n.editedLabel}' : ''}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút tạo ở cuối danh sách bảng tin — nền xanh rất nhạt, chiếm hết bề ngang,
/// theo đúng ảnh tham chiếu.
class _CreateActionButton extends StatelessWidget {
  const _CreateActionButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        height: 40,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xFFEFF5FF),
            foregroundColor: AppColors.brandBlue,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
