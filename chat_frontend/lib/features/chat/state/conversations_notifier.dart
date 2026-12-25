import 'dart:async';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/api_client.dart';
import '../../../data/bookmark_repository.dart';
import '../../../data/conversation_repository.dart';
import '../../../data/media_repository.dart';
import '../../../data/message_repository.dart';
import '../../../data/meeting_repository.dart';
import '../../../data/room_repository.dart';
import '../../../data/task_repository.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/conversation_summary.dart';
import '../../../data/models/message.dart';
import '../../../data/models/room.dart';
import '../../../data/models/user_summary.dart';
import '../../../services/auth_storage.dart';
import '../../../services/notification_service.dart';
import '../../../core/l10n/current_l10n.dart';
import 'coalesced_task.dart';

final conversationsProvider =
    AsyncNotifierProvider.autoDispose<
      ConversationsNotifier,
      List<ConversationSummary>
    >(() {
      return ConversationsNotifier();
    });

class ConversationsNotifier
    extends AutoDisposeAsyncNotifier<List<ConversationSummary>> {
  bool _mounted = true;

  /// Đếm số lần user vừa đổi preference cục bộ (mute/pin/tag) theo kiểu
  /// optimistic. Một background sync trên mobile (app resume / đổi mạng) có thể
  /// đã phát GET /api/conversations TRƯỚC khi thao tác này commit ở backend
  /// nhưng response về SAU — mang giá trị cũ và ghi đè optimistic. Chụp lại gen
  /// trước khi fetch, khi response về mà gen đã đổi thì merge giữ preference cục
  /// bộ thay vì clobber. Xem [_applyServerList].
  int _prefMutationGen = 0;

  /// Debounce ghi Hive: mỗi mutation (tin đến, mute, pin, đọc/chưa đọc...)
  /// trước đây serialize + ghi đĩa TOÀN BỘ danh sách ngay lập tức — burst tin
  /// nhắn thành I/O dồn dập. Gom lại thành một lần ghi sau khoảng lặng ngắn.
  /// Cache chỉ để khởi động nhanh (nguồn chuẩn là server) nên trễ ghi không
  /// gây mất dữ liệu nghiệp vụ; khi provider dispose sẽ flush ngay phần chờ.
  static const Duration _saveDebounceDelay = Duration(milliseconds: 500);

  /// Hạn chống lặp prefetch. [_applyServerList] chạy sau MỌI lần đồng bộ danh
  /// sách — sau mỗi tin gửi đi, mỗi lần mở lại app… — và trước đây lần nào cũng
  /// bắn thêm ~28 request làm nóng cache: đo trên backend dev, 84% tổng request
  /// đến từ đây (PERF-08). Cache chỉ để mở hội thoại nhanh hơn — màn chat vẫn tự
  /// tải bản mới khi mở — nên làm nóng lại vài phút một lần là đủ.
  static const Duration _prefetchCooldown = Duration(minutes: 5);
  final Map<String, DateTime> _lastPrefetchedAt = {};
  DateTime? _lastWorkPrefetchedAt;
  Timer? _saveDebounceTimer;
  List<ConversationSummary>? _pendingSave;
  ConversationRepository? _pendingSaveRepo;

  /// Trần cho trọn một lượt tải (kể cả làm mới phiên rồi gửi lại). Các lượt tải
  /// xếp hàng sau nhau nên một lượt treo sẽ chặn mọi lần đồng bộ về sau.
  static const Duration _syncTimeout = Duration(seconds: 45);

  /// Khoảng chờ giữa các lần tự tải lại khi màn hình đang đứng ở trạng thái lỗi;
  /// hết bảng thì lặp lại giá trị cuối.
  static const List<Duration> _errorRetryDelays = [
    Duration(seconds: 3),
    Duration(seconds: 6),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];
  Timer? _errorRetryTimer;
  int _errorRetryCount = 0;

  /// Khi nối lại mạng, mỗi kênh hội thoại không khôi phục được đều đòi đồng bộ —
  /// không gộp thì một máy bắn ~60 GET /api/conversations cùng lúc.
  late CoalescedTask _backgroundSync;

  /// Danh sách máy chủ đã về trong lần [build] này, `null` nếu chưa lần nào.
  List<ConversationSummary>? _loadedInThisBuild;

  /// Tài khoản mà danh sách trong instance này thuộc về, chụp lúc [build].
  String? _ownerAccountId;

  /// Giữ tham chiếu thay vì `ref.read` lúc cần: [_flushPendingSave] chạy được
  /// cả trong `onDispose`, nơi `ref` đã hết dùng.
  AuthStorage? _authStorage;

  void _scheduleSaveConversations(List<ConversationSummary> latest) {
    _pendingSave = latest;
    _pendingSaveRepo = ref.read(conversationRepositoryProvider);
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer = Timer(_saveDebounceDelay, _flushPendingSave);
  }

  void _flushPendingSave() {
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer = null;
    final pending = _pendingSave;
    final repo = _pendingSaveRepo;
    _pendingSave = null;
    if (pending == null || repo == null) return;

    // Đăng xuất/đổi tài khoản dispose instance này, và `onDispose` gọi thẳng
    // vào đây — nếu cứ ghi thì danh sách của chủ cũ đáp xuống Hive SAU khi
    // `AuthRepository` đã dọn cache, rồi instance của chủ mới đọc trúng nó và
    // hiển thị hội thoại của người trước. Cache đã mất chủ thì thà trống.
    if (_ownerAccountId == null ||
        _ownerAccountId != _authStorage?.currentUserId) {
      return;
    }

    // Ghi cache là best-effort — thất bại (offline, storage lỗi) không được
    // phép làm crash luồng UI hay dispose; lần sync sau sẽ ghi đè bản đúng.
    try {
      repo.saveConversations(pending).catchError((Object e) {
        debugPrint('saveConversations (debounced) thất bại: $e');
      });
    } catch (e) {
      debugPrint('saveConversations (debounced) thất bại: $e');
    }
  }

  @override
  FutureOr<List<ConversationSummary>> build() {
    // Riverpod TÁI SỬ DỤNG cùng instance notifier khi provider rebuild: nó chạy các
    // callback `onDispose` của lần build trước rồi gọi lại `build()` trên chính object
    // này. `_mounted` là field của object nên nó giữ nguyên giá trị `false` mà
    // `onDispose` vừa đặt — và không có ai đặt lại.
    //
    // Rebuild đó xảy ra ở đúng thời điểm tệ nhất: `ref.watch(currentAccountIdProvider)`
    // bên dưới đổi null → userId ngay khi đăng nhập. Từ đó `_mounted` kẹt ở false suốt
    // phiên, nên mọi [_applyServerList] return sớm và danh sách hội thoại không bao giờ
    // cập nhật realtime — hội thoại mới chỉ xuất hiện sau khi tải lại trang (lúc đó là
    // object mới, field khởi tạo lại thành true).
    _mounted = true;
    // Giữ provider sống suốt vòng đời app. Nếu để autoDispose huỷ giữa chừng,
    // instance bị dispose (_mounted=false) khiến [triggerBackgroundSync] bỏ qua
    // bước cập nhật state → danh sách không hiện hội thoại/nhóm mới cho tới khi
    // restart app (bug realtime nhóm). Danh sách chat là state cốt lõi app-wide,
    // giữ sống là hợp lý.
    ref.keepAlive();

    // ...nhưng "sống suốt vòng đời app" KHÔNG có nghĩa là sống qua việc đổi
    // người dùng. `keepAlive` chỉ chặn autoDispose, không chặn rebuild khi
    // dependency đổi — nên watch chủ phiên ở đây là cách duy nhất giữ được cả
    // hai: instance ổn định trong một phiên, và dựng lại sạch sẽ khi sang phiên
    // khác. Thiếu dòng này thì đăng nhập tài khoản B vẫn thấy nguyên danh sách
    // hội thoại (kèm tên + avatar) của tài khoản A.
    _ownerAccountId = ref.watch(currentAccountIdProvider);
    _authStorage = ref.read(authStorageProvider);
    final backgroundSync = CoalescedTask(_syncFromServer);
    _backgroundSync = backgroundSync;
    _loadedInThisBuild = null;
    _errorRetryCount = 0;

    ref.onDispose(() {
      _mounted = false;
      backgroundSync.cancel();
      _errorRetryTimer?.cancel();
      _flushPendingSave();
    });

    // Chưa có phiên thì không có gì để hiện và cũng không được gọi API —
    // GET /api/conversations lúc này chỉ nhận 401.
    if (_ownerAccountId == null) return const <ConversationSummary>[];

    final repo = ref.watch(conversationRepositoryProvider);
    final cached = repo.getCachedConversationsSync();
    if (cached.isNotEmpty) {
      // Đồng bộ nền rồi ĐẨY THẲNG vào state của instance sống này. Trước đây
      // dùng `syncConversations(onSyncDone: invalidateSelf)`: invalidateSelf huỷ
      // instance giữa chừng → mọi triggerBackgroundSync đang chạy rơi vào
      // instance đã dispose (_mounted=false) → cập nhật realtime bị mất
      // (nhóm mới không hiện ở thành viên cho tới khi restart).
      unawaited(triggerBackgroundSync());
      _preFetchTopConversations(cached);
      return cached;
    }
    return _loadFirstTime(repo);
  }

  /// Tải lần đầu khi máy chưa có danh sách lưu sẵn. Thất bại thì màn hình hiện
  /// lỗi, và app tự tải lại ngầm tới khi được.
  Future<List<ConversationSummary>> _loadFirstTime(
    ConversationRepository repo,
  ) async {
    final backgroundSync = _backgroundSync;
    try {
      return await repo.syncConversationsDirect().timeout(_syncTimeout);
    } catch (e) {
      // Đã sang lần build khác: kết quả này không còn ai dùng.
      if (!identical(backgroundSync, _backgroundSync)) rethrow;
      // Một lượt đồng bộ ngầm có thể đã về trước — đừng lấy lỗi đè lên nó.
      final loaded = _loadedInThisBuild;
      if (loaded != null) return loaded;
      _scheduleErrorRetry(e);
      rethrow;
    }
  }

  void _scheduleErrorRetry(Object error) {
    if (!_mounted || !_isWorthRetrying(error)) return;
    final delayIndex = _errorRetryCount.clamp(0, _errorRetryDelays.length - 1);
    _errorRetryCount++;
    _errorRetryTimer?.cancel();
    _errorRetryTimer = Timer(
      _errorRetryDelays[delayIndex],
      () => unawaited(triggerBackgroundSync()),
    );
  }

  /// Máy chủ đã từ chối dứt khoát (4xx) thì gọi lại cũng vậy. Riêng 401 vẫn thử:
  /// phiên còn đó mà gặp 401 nghĩa là lượt làm mới phiên vừa hỏng vì mạng.
  static bool _isWorthRetrying(Object error) {
    if (error is StaleSessionException) return false;
    if (error is! ApiException) return true;
    return error.status >= 500 || const {401, 408, 429}.contains(error.status);
  }

  /// Đổi ngay tên đối phương trong danh sách sau khi người dùng đặt tên gợi nhớ.
  ///
  /// Client đã biết đủ: ai được đặt tên, và tên mới là gì — nên không cần chờ
  /// một vòng gọi mạng mới thấy kết quả. Chỗ này chạy trước [triggerBackgroundSync];
  /// lần đồng bộ đó dọn nốt phần client không tự suy ra được (tên người gửi ở
  /// dòng xem trước của nhóm, và trường hợp XOÁ tên gợi nhớ — lúc đó phải hỏi
  /// máy chủ mới biết tên hiển thị gốc là gì).
  void applyNicknameLocally(String targetUserId, String? nickname) {
    if (nickname == null || nickname.isEmpty) return;
    final current = state.valueOrNull;
    if (current == null) return;

    var changed = false;
    final next = current.map((conversation) {
      final peer = conversation.peer;
      if (peer == null || peer.id != targetUserId) return conversation;
      if (peer.displayName == nickname) return conversation;
      changed = true;
      return conversation.copyWith(
        peer: UserSummary(
          id: peer.id,
          username: peer.username,
          displayName: nickname,
          avatar: peer.avatar,
        ),
      );
    }).toList();

    if (!changed) return;
    state = AsyncValue.data(next);
    _scheduleSaveConversations(next);
  }

  /// Đẩy danh sách vừa fetch từ server vào state. Nếu user vừa đổi preference
  /// cục bộ (mute/pin/tag) TRONG lúc fetch ([_prefMutationGen] đã đổi so với
  /// [genAtStart]), snapshot server có thể cũ hơn → merge giữ lại preference cục
  /// bộ để không ghi đè giá trị optimistic (vd chuông tắt-thông-báo vừa bật lại
  /// bị hiện lại trên mobile sau app-resume). Các field còn lại vẫn lấy từ server.
  void _applyServerList(List<ConversationSummary> fresh, int genAtStart) {
    if (!_mounted) return;
    _errorRetryTimer?.cancel();
    _errorRetryCount = 0;
    var next = fresh;
    if (_prefMutationGen != genAtStart) {
      final localById = {
        for (final c in (state.valueOrNull ?? const <ConversationSummary>[]))
          c.conversationId: c,
      };
      next = fresh.map((s) {
        final local = localById[s.conversationId];
        if (local == null) return s;
        return s.copyWith(
          mutedUntil: local.mutedUntil,
          clearMutedUntil: local.mutedUntil == null,
          isPinned: local.isPinned,
          assignedTagId: local.assignedTagId,
          clearAssignedTag: local.assignedTagId == null,
        );
      }).toList();
      // Cache Hive vừa bị syncConversationsDirect ghi bằng snapshot server; ghi
      // lại bản đã merge để lần khởi động sau không đọc phải preference cũ.
      _scheduleSaveConversations(next);
    }
    _loadedInThisBuild = next;
    state = AsyncValue.data(next);
    _preFetchTopConversations(next);
  }

  void _preFetchTopConversations(List<ConversationSummary> list) {
    unawaited(_runPreFetchTopConversations(list));
  }

  /// Trước đây hàm này bắn cả ~25 request (5 loại data × 5 hội thoại) đồng thời
  /// ngay khi danh sách vừa load. Nếu user tap vào 1 hội thoại ngay lúc đó, các
  /// request của màn chat phải cạnh tranh connection/băng thông với đúng burst
  /// này nên chậm hẳn — đợi vài giây (burst đã xong) thì tap lại nhanh bình
  /// thường. Xử lý TUẦN TỰ từng hội thoại: vừa giới hạn số request đồng thời
  /// còn ~5 (thay vì 25), vừa đảm bảo hội thoại đầu danh sách (khả năng cao
  /// nhất được tap trước) luôn tải xong sớm nhất.
  Future<void> _runPreFetchTopConversations(
    List<ConversationSummary> list,
  ) async {
    final conversationRepo = ref.read(conversationRepositoryProvider);
    final bookmarkRepo = ref.read(bookmarkRepositoryProvider);
    final roomRepo = ref.read(roomRepositoryProvider);
    final mediaRepo = ref.read(mediaRepositoryProvider);
    final messageRepo = ref.read(messageRepositoryProvider);

    final now = DateTime.now();
    // Tải ngầm Bookmarks, Meetings, Tasks khi khởi động app để chuẩn bị sẵn cache
    if (_isPrefetchDue(_lastWorkPrefetchedAt, now)) {
      _lastWorkPrefetchedAt = now;
      unawaited(_safe(() => bookmarkRepo.listBookmarks(limit: 30)));
      // Prefetch "me" đã chuyển lên tầng feature (global_chat_listener) để tầng
      // data không phụ thuộc ngược vào provider của feature (FE-01).
      unawaited(
        _safe(() => ref.read(meetingRepositoryProvider).getMyMeetings()),
      );
      unawaited(_safe(() => ref.read(taskRepositoryProvider).getMyTasks()));
    }

    // Tải trước 20 tin nhắn gần nhất cho tối đa 5 cuộc hội thoại hàng đầu,
    // bỏ qua hội thoại vừa được làm nóng trong [_prefetchCooldown].
    final topChats = list
        .take(5)
        .where((c) => _isPrefetchDue(_lastPrefetchedAt[c.conversationId], now))
        .toList();
    for (final chat in topChats) {
      if (!_mounted) return;
      final chatId = chat.conversationId;
      _lastPrefetchedAt[chatId] = now;
      if (chat.isRoom) {
        await Future.wait([
          _safe(() => roomRepo.listRoomMessages(chatId, limit: 20)),
          _safe(() => conversationRepo.getConversationInfo(chatId)),
          _safe(() => mediaRepo.listConversationMedia(chatId, limit: 8)),
          _safe(() => mediaRepo.listConversationFiles(chatId, limit: 5)),
          _safe(() => mediaRepo.listConversationLinks(chatId, limit: 5)),
        ]);
      } else {
        final peerId = chat.peer?.id;
        if (peerId == null) continue;
        await Future.wait([
          _safe(() => messageRepo.historyDm(peerId, limit: 20)),
          _safe(() => conversationRepo.getConversationInfoByPeer(peerId)),
          _safe(() => mediaRepo.listConversationMedia(chatId, limit: 8)),
          _safe(() => mediaRepo.listConversationFiles(chatId, limit: 5)),
          _safe(() => mediaRepo.listConversationLinks(chatId, limit: 5)),
        ]);
      }
    }
  }

  static bool _isPrefetchDue(DateTime? lastAt, DateTime now) =>
      lastAt == null || now.difference(lastAt) >= _prefetchCooldown;

  /// Chạy 1 lời gọi prefetch, nuốt lỗi (offline/timeout) — mục đích chỉ là làm
  /// nóng cache, không phải hiển thị nên không cần lan truyền lỗi lên UI.
  Future<void> _safe(Future<dynamic> Function() action) async {
    try {
      await action();
    } catch (_) {}
  }

  Future<void> syncUnreadCounts() async {
    try {
      final repo = ref.read(conversationRepositoryProvider);
      final unreadCounts = await repo.getUnreadSync();
      final currentList = state.valueOrNull ?? [];

      if (!_mounted) return;

      final updatedList = currentList.map((c) {
        final nextUnread = unreadCounts[c.conversationId] ?? c.unreadCount;
        return c.copyWith(unreadCount: nextUnread);
      }).toList();

      state = AsyncValue.data(updatedList);
      _scheduleSaveConversations(updatedList);
      _dismissNotificationsOfReadConversations(updatedList);
    } catch (e) {
      // Ignore errors when offline
    }
  }

  /// Gỡ thông báo cục bộ của những hội thoại đã hết tin chưa đọc.
  ///
  /// Silent push "đã đọc" từ thiết bị khác chỉ là best-effort: máy có thể đang
  /// tắt mạng, FCM có thể gộp/bỏ push, iOS có thể không đánh thức app. Đối chiếu
  /// với số chưa đọc do server trả về mỗi lần app resume / có mạng lại là bước
  /// dọn cuối cùng, đảm bảo không còn thông báo mồ côi của hội thoại đã đọc nơi
  /// khác. Best-effort: lỗi gỡ một thông báo không được cản các thông báo còn lại.
  void _dismissNotificationsOfReadConversations(
    List<ConversationSummary> conversations,
  ) {
    final notificationService = ref.read(notificationServiceProvider);
    for (final conversation in conversations) {
      if (conversation.unreadCount > 0) continue;
      unawaited(
        notificationService
            .cancelNotification(conversation.chatKey)
            .catchError(
              (Object e) => debugPrint('Gỡ thông báo đã đọc thất bại: $e'),
            ),
      );
    }
  }

  /// Đồng bộ danh sách với máy chủ. Gọi dồn dập bao nhiêu lần cũng chỉ có tối đa
  /// một lượt đang tải và một lượt chờ; `await` luôn thấy dữ liệu tải SAU lúc gọi.
  Future<void> triggerBackgroundSync() => _backgroundSync.run();

  Future<void> _syncFromServer() async {
    final backgroundSync = _backgroundSync;
    final repo = ref.read(conversationRepositoryProvider);
    final genAtStart = _prefMutationGen;
    try {
      final fresh = await repo.syncConversationsDirect().timeout(_syncTimeout);
      if (!identical(backgroundSync, _backgroundSync)) return;
      debugPrint(
        'triggerBackgroundSync thành công, lấy được ${fresh.length} hội thoại',
      );
      _applyServerList(fresh, genAtStart);
    } catch (e, st) {
      debugPrint('triggerBackgroundSync thất bại: $e\n$st');
      final stillCurrent = identical(backgroundSync, _backgroundSync);
      if (stillCurrent && _mounted && state.hasError) _scheduleErrorRetry(e);
    }
  }

  /// Chèn (hoặc cập nhật) một nhóm vừa tạo vào danh sách hội thoại ngay lập
  /// tức — optimistic, không chờ re-fetch mạng. Dùng khi người tạo bấm "Tạo
  /// nhóm": nhóm mới phải xuất hiện tức thì trong danh sách kể cả khi
  /// [triggerBackgroundSync] bị chậm/lỗi hoặc event realtime chưa về.
  ///
  /// Preview tin cuối = tin hệ thống "Nhóm đã được tạo" (khớp welcomeMsg backend),
  /// `senderIsMe = true` nên UI hiển thị "Bạn: ...". Ghi cả vào cache Hive để
  /// tồn tại qua rebuild của provider.
  void upsertRoomConversation(Room room) {
    final currentList = state.valueOrNull ?? [];

    final summary = ConversationSummary(
      conversationId: room.id,
      type: 'room',
      name: room.name,
      avatar: room.avatar,
      memberCount: room.memberCount,
      lastMessage: LastMessagePreview(
        id: '',
        text: currentL10n().groupCreated,
        ts: room.createdAt.millisecondsSinceEpoch,
        senderIsMe: true,
      ),
      unreadCount: 0,
    );

    final nextList = List<ConversationSummary>.from(currentList);
    final index = nextList.indexWhere((c) => c.conversationId == room.id);
    if (index != -1) {
      // Giữ pin/mute/tag người dùng có thể đã đặt; chỉ cập nhật metadata nhóm.
      nextList[index] = nextList[index].copyWith(
        name: room.name,
        avatar: room.avatar,
        memberCount: room.memberCount,
      );
    } else {
      nextList.insert(0, summary);
    }
    _sortConversations(nextList);

    state = AsyncValue.data(nextList);
    _scheduleSaveConversations(nextList);
  }

  void handleNewMessage(
    String chatId,
    ChatMessage msg,
    String myId, {
    String? roomSenderName,
    String? previewTextOverride,
  }) {
    final currentList = state.valueOrNull ?? [];

    int index = currentList.indexWhere(
      (c) => c.conversationId == chatId || c.peer?.id == chatId,
    );

    ConversationSummary conversation;
    List<ConversationSummary> nextList = List.from(currentList);

    if (index != -1) {
      conversation = currentList[index];
      nextList.removeAt(index);
    } else {
      triggerBackgroundSync();
      return;
    }

    // Tin đã hiển thị hoặc cũ hơn tin cuối (Centrifugo phát lại khi nối lại)
    // → không đổi dòng xem trước và TUYỆT ĐỐI không tăng chưa đọc: số chưa
    // đọc đúng đã về từ server cùng danh sách.
    if (_isAlreadyReflected(conversation.lastMessage, msg)) return;

    int newUnread = conversation.unreadCount;
    final isFromMe = msg.from == myId;
    if (!isFromMe) {
      newUnread += 1;
    }

    final lastMessage = LastMessagePreview(
      id: msg.id,
      // Thứ tự ưu tiên: bản caller dịch bằng danh sách thành viên (có tên gợi
      // nhớ của chính người xem) → bản server dịch bằng tên toàn cục → text gốc
      // cho server cũ chưa gửi trường này.
      text: previewTextOverride ?? msg.previewText ?? msg.text,
      contentType: msg.contentType,
      ts: msg.ts,
      senderIsMe: isFromMe,
    );

    String? senderName;
    if (conversation.isRoom && !isFromMe) {
      // `roomSenderName` do caller (tầng feature) resolve từ cache room members.
      // Chưa resolve được (cache chưa load / thiếu member) → dùng tên server đính
      // kèm payload. Tuyệt đối không rơi về msg.from (user id thô) vì sẽ hiện
      // "u_xxx: text" trong preview danh sách chat.
      senderName = roomSenderName ?? msg.senderName;
    } else {
      senderName = conversation.lastMessageSenderDisplayName;
    }

    final updatedConversation = conversation.copyWith(
      unreadCount: newUnread,
      lastMessage: lastMessage,
      lastMessageSenderDisplayName: senderName,
    );

    nextList.insert(0, updatedConversation);
    _sortConversations(nextList);

    try {
      state = AsyncValue.data(nextList);
    } catch (e) {
      debugPrint('ConversationsNotifier state update error: $e');
    }
    _scheduleSaveConversations(nextList);
  }

  static bool _isAlreadyReflected(LastMessagePreview last, ChatMessage msg) {
    return last.id == msg.id || msg.ts < last.ts;
  }

  void handleAvatarUpdated(String id, bool isRoom, Avatar? avatar) {
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      final matches = isRoom
          ? (c.isRoom && c.conversationId == id)
          : (!c.isRoom && c.peer?.id == id);
      if (matches) {
        return c.copyWith(avatar: avatar, clearAvatar: avatar == null);
      }
      return c;
    }).toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  /// Một người vừa đổi tên hiển thị: sửa tại chỗ mọi hội thoại có mặt họ.
  ///
  /// [displayName] là tên mà chính người dùng này nhìn thấy — server đã áp biệt
  /// danh nếu có, nên cứ ghi đè thẳng.
  ///
  /// Phải ghi lại cả cache đĩa, vì đó chính là chỗ giữ tên cũ khi mở lại app.
  ///
  /// Dòng preview "ai đó: nội dung" chỉ sửa được ở DM — [LastMessagePreview]
  /// không mang id người gửi nên trong nhóm không biết dòng đó của ai; chỗ ấy tự
  /// đúng lại ở lần đồng bộ danh sách kế tiếp.
  void handleDisplayNameUpdated(String userId, String displayName) {
    final currentList = state.valueOrNull ?? [];
    var changed = false;

    final updatedList = currentList.map((c) {
      final peer = c.peer;
      if (peer == null ||
          peer.id != userId ||
          peer.displayName == displayName) {
        return c;
      }
      changed = true;
      final renamedPeer = UserSummary(
        id: peer.id,
        username: peer.username,
        displayName: displayName,
        avatar: peer.avatar,
      );
      final isPeerLastSender = !c.isRoom && !c.lastMessage.senderIsMe;
      return c.copyWith(
        peer: renamedPeer,
        lastMessageSenderDisplayName: isPeerLastSender
            ? displayName
            : c.lastMessageSenderDisplayName,
      );
    }).toList();

    if (!changed) return;
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  /// Gỡ hẳn một hội thoại khỏi danh sách sau khi user xóa nó (tham chiếu Zalo).
  /// Khác [clearHistoryInMemory] — nơi item còn lại với preview rỗng — ở đây
  /// item biến mất ngay để khớp kết quả server trả về ở lần sync kế tiếp. Hội
  /// thoại tự quay lại khi có tin nhắn mới.
  void removeConversationInMemory(String conversationId) {
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList
        .where((c) => c.conversationId != conversationId)
        .toList();
    if (updatedList.length == currentList.length) return;
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  /// Xóa lịch sử một hội thoại ở phía user (tham chiếu Zalo): reset preview +
  /// unread về rỗng để danh sách phản ánh ngay. Server sẽ tự đối chiếu ở lần
  /// sync kế tiếp (DM không còn tin sẽ rời list, xuất hiện lại khi có tin mới).
  void clearHistoryInMemory(String conversationId) {
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      if (c.conversationId != conversationId) return c;
      return c.copyWith(
        unreadCount: 0,
        lastMessage: LastMessagePreview(
          id: '',
          text: '',
          ts: c.lastMessage.ts,
          senderIsMe: false,
        ),
      );
    }).toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  /// Một tin vừa bị thu hồi — nếu đó là tin cuối của hội thoại thì dòng preview
  /// phải đổi ngay thành "Tin nhắn đã được thu hồi". Không đợi lần tải lại danh
  /// sách, vì đến lúc đó người dùng đã kịp đọc lại nội dung cũ trên tile.
  ///
  /// [conversationKey] nhận cả `conversationId` lẫn khoá phía client (peer.id
  /// với DM) vì realtime tới từ kênh hội thoại chỉ có khoá đó.
  void applyRecallInMemory(String conversationKey, String messageId) {
    final currentList = state.valueOrNull ?? [];
    var changed = false;
    final updatedList = currentList.map((c) {
      final matchesConversation =
          c.conversationId == conversationKey || c.peer?.id == conversationKey;
      if (!matchesConversation || c.lastMessage.id != messageId) return c;
      changed = true;
      return c.copyWith(
        lastMessage: c.lastMessage.copyWith(text: '', recalled: true),
      );
    }).toList();
    if (!changed) return;
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  void togglePinInMemory(String conversationId, bool isPinned) {
    _prefMutationGen++;
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      if (c.conversationId == conversationId) {
        return c.copyWith(isPinned: isPinned);
      }
      return c;
    }).toList();
    _sortConversations(updatedList);
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  void muteConversationInMemory(String conversationId, int? durationMinutes) {
    _prefMutationGen++;
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      if (c.conversationId == conversationId) {
        return c.copyWith(
          mutedUntil: mutedUntilFromDuration(durationMinutes),
          clearMutedUntil: durationMinutes == null,
        );
      }
      return c;
    }).toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  void assignTagInMemory(String conversationId, String? tagId) {
    _prefMutationGen++;
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      if (c.conversationId == conversationId) {
        return c.copyWith(
          assignedTagId: tagId,
          clearAssignedTag: tagId == null,
        );
      }
      return c;
    }).toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  void toggleMoveToKhacInMemory(String conversationId, bool isMovedToKhac) {
    _prefMutationGen++;
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      if (c.conversationId == conversationId) {
        return c.copyWith(isMovedToKhac: isMovedToKhac);
      }
      return c;
    }).toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  /// Feature 028 — thẻ vừa bị xoá: gỡ phân loại khỏi mọi hội thoại đang mang nó.
  void clearAssignedTagInMemory(String tagId) {
    _prefMutationGen++;
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList
        .map(
          (c) =>
              c.assignedTagId == tagId ? c.copyWith(clearAssignedTag: true) : c,
        )
        .toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  /// Feature 028 — kết quả của "đặt lại trọn bộ hội thoại mang thẻ này": hội
  /// thoại trong danh sách nhận thẻ, hội thoại đang mang thẻ mà không còn trong
  /// danh sách thì bị gỡ (khớp hành vi backend).
  void applyTagConversationsInMemory(
    String tagId,
    List<String> conversationIds,
  ) {
    _prefMutationGen++;
    final wanted = conversationIds.toSet();
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      if (wanted.contains(c.conversationId)) {
        return c.copyWith(assignedTagId: tagId);
      }
      if (c.assignedTagId == tagId) {
        return c.copyWith(clearAssignedTag: true);
      }
      return c;
    }).toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  void markReadInMemory(String conversationId) {
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      if (c.conversationId == conversationId || c.peer?.id == conversationId) {
        return c.copyWith(unreadCount: 0);
      }
      return c;
    }).toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  void markUnreadInMemory(String conversationId) {
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      if (c.conversationId == conversationId || c.peer?.id == conversationId) {
        // Chỉ nâng lên 1 khi đang là 0 để không đè số đếm thật lớn hơn.
        return c.unreadCount > 0 ? c : c.copyWith(unreadCount: 1);
      }
      return c;
    }).toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  void markAllAsReadInMemory({bool Function(ConversationSummary)? filter}) {
    final currentList = state.valueOrNull ?? [];
    final updatedList = currentList.map((c) {
      if (filter != null && !filter(c)) return c;
      return c.copyWith(unreadCount: 0);
    }).toList();
    state = AsyncValue.data(updatedList);
    _scheduleSaveConversations(updatedList);
  }

  /// Đẩy các cuộc trò chuyện vừa được chia sẻ (forward) lên đầu danh sách của
  /// chính người gửi. [chatIds] là peer userId (với DM) hoặc conversationId
  /// (với nhóm) — khớp cùng quy tắc tra cứu với [handleNewMessage].
  ///
  /// Vì [_sortConversations] sắp xếp theo `lastMessage.ts`, chỉ chèn lên đầu là
  /// chưa đủ — phải cập nhật `lastMessage.ts = [ts]` để hội thoại giữ vị trí
  /// trên. Id chưa có trong list (vd DM vừa được auto-create khi forward) →
  /// đồng bộ lại từ server để hiện ra.
  void bumpConversationsToTop(
    List<String> chatIds, {
    required int ts,
    required String previewText,
  }) {
    if (chatIds.isEmpty) return;
    final currentList = state.valueOrNull ?? [];
    final targets = chatIds.toSet();
    final matchedIds = <String>{};

    final nextList = currentList.map((c) {
      final byConv = targets.contains(c.conversationId);
      final byPeer = c.peer != null && targets.contains(c.peer!.id);
      if (!byConv && !byPeer) return c;
      if (byConv) matchedIds.add(c.conversationId);
      if (byPeer) matchedIds.add(c.peer!.id);
      return c.copyWith(
        lastMessage: LastMessagePreview(
          id: c.lastMessage.id,
          text: previewText,
          ts: ts,
          senderIsMe: true,
        ),
      );
    }).toList();

    _sortConversations(nextList);
    state = AsyncValue.data(nextList);
    _scheduleSaveConversations(nextList);

    // Có id chưa có trong list (DM mới auto-create khi forward) → refetch để hiện.
    if (matchedIds.length < targets.length) triggerBackgroundSync();
  }

  void _sortConversations(List<ConversationSummary> list) {
    list.sort((a, b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      return b.lastMessage.ts.compareTo(a.lastMessage.ts);
    });
  }
}
