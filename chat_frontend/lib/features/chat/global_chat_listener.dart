import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, setEquals, TargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../call/active_call_status.dart';
import '../call/call_controller.dart';
import '../call/full_screen_intent_prompt.dart';
import '../call/native_call_ui_session.dart';
import '../profile/settings_state.dart';
import 'emoji/chomp_emoticon.dart';

import '../../core/utils/focus_tracker.dart';
import '../../core/utils/diag_log.dart';
import '../../core/env.dart';
import '../../data/conversation_repository.dart';
import '../../data/message_repository.dart';
import 'state/appointment_alerts_state.dart';
import 'state/bookmarks_notifier.dart';
import 'state/conversations_notifier.dart';
import 'state/active_peer_state.dart';
import 'state/sender_profiles_state.dart';
import 'info/conversation_info_state.dart';
import '../../services/auth_storage.dart';
import '../../services/call_push_service.dart';
import '../../services/centrifugo_service.dart';
import '../../services/chat_channel.dart';
import '../../services/notification_service.dart';
import '../../services/push_notification_manager.dart';
import '../../core/router.dart';
import '../../core/widgets/in_app_notification_banner.dart';
import '../../data/models/avatar.dart';
import '../../data/models/conversation_summary.dart';
import '../../data/models/message.dart';
import '../../data/models/room.dart';
import 'state/conversation_ui_state.dart';
import '../../core/text/inline_format_delimiters.dart';
import 'text/mention_matcher.dart';
import 'text/mention_text.dart';
import 'state/conversations_typing_notifier.dart';
import '../profile/profile_state.dart';
import 'room/room_state.dart';
import 'state/user_presence_state.dart';
import 'my_documents/storage_usage_card.dart';
import '../../core/l10n/current_l10n.dart';

/// Signal phát khi user xóa lịch sử một hội thoại (từ chính thiết bị này hoặc
/// thiết bị khác, qua kênh `system:<myId>`). Màn chat đang mở lắng nghe để clear
/// `_messages` tức thì. `cacheId` = khóa hội thoại phía client (peer.id cho DM,
/// conversationId cho room) — trùng `widget.peerId` của ChatScreen. `at` đảm bảo
/// hai lần xóa cùng hội thoại vẫn re-fire listener. null = chưa có sự kiện nào.
final historyClearedSignalProvider = StateProvider<({String cacheId, int at})?>(
  (ref) => null,
);

/// Signal phát khi user xóa hội thoại. Màn chat đang mở lắng nghe để đóng màn hình.
final conversationDeletedSignalProvider =
    StateProvider<({String cacheId, int at})?>((ref) => null);

/// Signal phát khi user ẩn ("xoá ở phía tôi") hoặc hoàn tác ẩn một số tin —
/// từ chính thiết bị này hoặc thiết bị khác, qua kênh `system:<myId>`. Màn chat
/// đang mở lắng nghe để ẩn/hiện lại bubble tức thì. `cacheId` như
/// [historyClearedSignalProvider]; `hidden` = false nghĩa là vừa hoàn tác.
final messagesHiddenSignalProvider =
    StateProvider<
      ({String cacheId, Set<String> messageIds, bool hidden, int at})?
    >((ref) => null);

/// Sau khi app quay lại foreground (mở từ nền hoặc mở lạnh từ trạng thái
/// killed), Centrifugo recovery sẽ PHÁT LẠI (replay) các tin đến lúc app ở nền.
/// Người dùng đã nhận push notification cho những tin này rồi, nên trong khoảng
/// thời gian ngắn này KHÔNG phát chuông/thông báo in-app để tránh báo trùng
/// ("tinh tinh" lần hai). Badge/unread vẫn cập nhật bình thường.
const Duration _reconnectReplayGuard = Duration(seconds: 6);

/// Nhãn thay cho tên người gửi khi payload không kèm `senderName` (server cũ,
/// hoặc user đã bị xoá). KHÔNG BAO GIỜ rơi về `userId` thô: thông báo sẽ hiện
/// "u_01K…: nội dung" — xem ghi chú cùng nội dung ở ConversationsNotifier.
/// Khớp tiêu đề push của backend (AppointmentReminderPushHandler) để hai
/// đường báo động nhắc hẹn đọc lên giống nhau.
String get _appointmentNotificationTitle =>
    currentL10n().appointmentNotificationTitle;

String get _unknownSenderLabel => currentL10n().unknownMember;

/// Cửa sổ chặn chuông replay ở trên CHỈ đúng khi nền tảng có push nền (mobile):
/// lúc app ở nền, FCM đã báo tin rồi nên replay khi reconnect không được báo lại.
///
/// Desktop (Windows/macOS/Linux) và web KHÔNG có push nền — app đóng là mất kênh
/// nhận. Tin đến trong lúc app đóng CHƯA từng được báo bằng bất kỳ đường nào, nên
/// khi mở lại phải để chuông kêu bình thường; nếu áp cửa sổ chặn thì tin replay
/// đầu tiên sẽ bị nuốt = MẤT thông báo (lỗi "App Win mất thông báo đầu tiên").
/// Chống báo trùng trong cùng phiên vẫn được bảo đảm bởi dedup theo messageId
/// (`notifiedMsgIds`).
bool get _platformHasBackgroundPush =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Quản lý kết nối Centrifugo theo vòng đời ứng dụng và trạng thái mạng.
final centrifugoConnectionManagerProvider = Provider.autoDispose<void>((ref) {
  bool isDisposed = false;
  final centrifugoSvc = ref.watch(centrifugoServiceProvider);
  Timer? reconnectTimer;

  void startReconnectTimer() {
    reconnectTimer?.cancel();
    reconnectTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (isDisposed) return;
      final state = centrifugoSvc.currentState;
      final isFocused =
          ref.read(focusTrackerProvider) == AppLifecycleState.resumed;
      if (isFocused &&
          (state == CentrifugoState.failed ||
              state == CentrifugoState.disconnected)) {
        developer.log(
          'Periodic reconnect triggered...',
          name: 'centrifugo_connection_manager',
        );
        centrifugoSvc.forceReconnect();
      }
    });
  }

  void stopReconnectTimer() {
    reconnectTimer?.cancel();
    reconnectTimer = null;
  }

  ref.listen<AppLifecycleState>(focusTrackerProvider, (previous, next) {
    if (isDisposed) return;
    if (next == AppLifecycleState.resumed) {
      developer.log(
        'App resumed, forcing reconnect...',
        name: 'centrifugo_connection_manager',
      );
      // Chỉ blur rồi focus lại (PC/web chuyển cửa sổ, kéo thanh thông báo) mà
      // realtime chưa từng rớt thì danh sách đã được cập nhật theo từng tin —
      // đồng bộ lại chỉ tốn thêm ~30 request mỗi lần chuyển cửa sổ (PERF-08).
      // Về từ nền trên mobile thì kết nối đã bị ngắt ở nhánh `paused` bên dưới,
      // nên vẫn đồng bộ như cũ.
      final realtimeStayedUp =
          centrifugoSvc.currentState == CentrifugoState.connected;
      centrifugoSvc.forceReconnect();
      if (!realtimeStayedUp) {
        ref.read(conversationsProvider.notifier).syncUnreadCounts();
        ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      }
      startReconnectTimer();
    } else if (next == AppLifecycleState.paused) {
      // Đang trong cuộc gọi: GIỮ Centrifugo để không mất signaling call.status /
      // call.ring.stop khi màn hình tắt (foreground service + wakelock đã giữ
      // tiến trình sống). Chỉ ngắt khi không có cuộc gọi.
      if (ref.read(callControllerProvider).isActive) {
        developer.log(
          'App paused nhưng đang trong cuộc gọi — giữ kết nối Centrifugo',
          name: 'centrifugo_connection_manager',
        );
        return;
      }
      developer.log(
        'App paused, disconnecting...',
        name: 'centrifugo_connection_manager',
      );
      stopReconnectTimer();
      centrifugoSvc.disconnect();
    }
  });

  // Start timer initially if app is resumed
  if (ref.read(focusTrackerProvider) == AppLifecycleState.resumed) {
    startReconnectTimer();
  }

  List<ConnectivityResult>? lastResults;
  final connectivitySub = Connectivity().onConnectivityChanged.listen((
    results,
  ) {
    if (isDisposed) return;
    final hadConnection =
        lastResults != null &&
        lastResults!.isNotEmpty &&
        !lastResults!.every((r) => r == ConnectivityResult.none);

    final nowHasConnection =
        results.isNotEmpty &&
        !results.every((r) => r == ConnectivityResult.none);

    final cleanLast = (lastResults ?? [])
        .where((r) => r != ConnectivityResult.none)
        .toSet();
    final cleanNow = results.where((r) => r != ConnectivityResult.none).toSet();

    final typeChanged =
        cleanNow.isNotEmpty &&
        cleanLast.isNotEmpty &&
        !(cleanNow.length == cleanLast.length &&
            cleanNow.containsAll(cleanLast));

    if ((nowHasConnection && !hadConnection) || typeChanged) {
      developer.log(
        'Connectivity changed (nowHasConnection=$nowHasConnection, typeChanged=$typeChanged), forcing reconnect...',
        name: 'centrifugo_connection_manager',
      );
      centrifugoSvc.forceReconnect(force: true);
      ref.read(conversationsProvider.notifier).syncUnreadCounts();
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
    }
    lastResults = results;
  });

  ref.onDispose(() {
    isDisposed = true;
    stopReconnectTimer();
    connectivitySub.cancel();
  });
});

/// Dịch vụ lắng nghe tin nhắn toàn cục cho mọi cuộc hội thoại của user.
/// Tự động đồng bộ các subscription theo danh sách hội thoại từ backend.
final globalMessageListenerProvider = Provider.autoDispose<void>((ref) {
  bool isDisposed = false;
  ref.watch(centrifugoConnectionManagerProvider);
  final centrifugoSvc = ref.watch(centrifugoServiceProvider);
  ref.watch(notificationServiceProvider);
  ref.watch(pushNotificationManagerProvider).init();

  // Feature 018 — nối hành động từ UI cuộc gọi native (Nghe trên màn khóa,
  // app mở lạnh từ nút Nghe) vào luồng accept của 017. Wiring đặt ở tầng
  // feature để services/ không phụ thuộc ngược lên features/ (Constitution II).
  unawaited(_attachCallPushSession(ref));

  // Mốc kết thúc cửa sổ chặn chuông do replay khi reconnect (xem
  // [_reconnectReplayGuard]). Đặt ngay khi provider khởi tạo để bao trọn lần
  // kết nối đầu tiên khi app mở lạnh (tap thông báo lúc app bị killed), và được
  // gia hạn mỗi khi app quay lại foreground bên dưới.
  int reconnectReplayMuteUntilMs =
      DateTime.now().millisecondsSinceEpoch +
      _reconnectReplayGuard.inMilliseconds;

  // App quay lại foreground → forceReconnect → recovery replay tin cũ. Gia hạn
  // cửa sổ chặn để những tin replay đó không phát chuông/thông báo lần hai.
  ref.listen<AppLifecycleState>(focusTrackerProvider, (previous, next) {
    if (next == AppLifecycleState.resumed) {
      reconnectReplayMuteUntilMs =
          DateTime.now().millisecondsSinceEpoch +
          _reconnectReplayGuard.inMilliseconds;
    }
  });

  // Warm cache "me" sớm khi app khởi động. Trước đây prefetch này nằm trong
  // ConversationsNotifier ở tầng data — đã đưa lên tầng feature để tầng data
  // không phụ thuộc ngược vào provider của feature (FE-01).
  unawaited(() async {
    try {
      await ref.read(meProvider.future);
    } catch (_) {}
  }());

  final activeSubs = <String, StreamSubscription<dynamic>>{};

  // Dedup thông báo theo messageId: một tin có thể vừa được báo qua `message.notify`
  // (kênh system, cho tin đầu tiên) vừa về lại qua kênh chat khi client đã kịp
  // subscribe → chỉ phát thông báo đúng một lần.
  final notifiedMsgIds = <String>{};

  /// Nhắc hẹn tới giờ — báo động theo luật RIÊNG, không dùng [emitIncomingMessageAlert].
  ///
  /// Ba khác biệt có chủ đích so với tin nhắn:
  ///  - Vẫn kêu khi người dùng đang mở đúng hội thoại đó. Tin nhắn im vì người
  ///    dùng đã nhìn thấy; nhắc hẹn thì pill trôi lẫn trong dòng tin, rất dễ lỡ.
  ///  - Vẫn kêu khi hội thoại đang tắt tiếng: tắt tiếng là để tránh tán gẫu, còn
  ///    nhắc hẹn là việc người dùng chủ động đặt — gần với báo thức hơn tin nhắn.
  ///  - Cảnh báo nằm lại tới khi bấm "Đã xem" thay vì tự trôi đi.
  ///
  /// Cài đặt âm thanh / thông báo toàn cục của máy thì vẫn tôn trọng.
  void handleAppointmentReminder(AppointmentReminderEvent event) {
    ref
        .read(appointmentAlertsProvider.notifier)
        .add(AppointmentAlert.fromEvent(event));

    final settings = ref.read(appSettingsProvider);
    if (settings.playSound) {
      ref.read(notificationServiceProvider).playMessageSound();
    }

    final activePeer = ref.read(activePeerStateProvider);
    final isViewingThisChat =
        activePeer != null &&
        (activePeer.peerId == event.chatId ||
            activePeer.conversationId == event.chatId);
    final isAppFocused =
        ref.read(focusTrackerProvider) == AppLifecycleState.resumed;

    // Đang đứng trong hội thoại đó thì dải cảnh báo đã nói đủ; ở nơi khác mới
    // cần thông báo hệ thống để người dùng biết đường quay lại.
    if (isViewingThisChat && isAppFocused) return;

    ref
        .read(conversationUiProvider.notifier)
        .incrementUnread(event.chatId, initialCount: 0);

    if (!settings.showNotifications) return;
    final title = event.contextName.isEmpty
        ? _appointmentNotificationTitle
        : '$_appointmentNotificationTitle · ${event.contextName}';
    ref
        .read(notificationServiceProvider)
        .showLocalNotification(
          title,
          event.title,
          chatId: event.chatId,
          messageId: 'appointment:${event.appointmentId}',
          notificationTag: 'appointment:${event.appointmentId}',
          silent: !settings.playSound,
          // Nhắc hẹn không có người gửi → mặt hội thoại, khớp title
          // "⏰ Nhắc hẹn · <tên hội thoại>". Server tính sẵn theo người nhận.
          avatarUrl: event.avatarUrl != null
              ? Env.fixLocalhost(event.avatarUrl!)
              : null,
        );
  }

  /// Phát thông báo in-app cho một tin nhắn đến: badge chưa đọc + âm thanh +
  /// banner (khi app focus) hoặc local notification (khi app nền). Tôn trọng cài
  /// đặt tắt tiếng của hội thoại và cài đặt `playSound`/`showNotifications`/
  /// `previewMessage`. Bỏ qua nếu tin đã được thông báo trước đó (dedup).
  void emitIncomingMessageAlert({
    required String chatId,
    required String messageId,
    required ConversationSummary? conv,
    required String senderLabelFallback,
    required String contentType,
    required String text,
    required bool isRoomChat,
    bool isMentioned = false,
    String? attachmentName,
    // Feature 032 — userId của người gửi tin nhắn cụ thể, dùng để tra avatar
    // đúng người gửi cho notification khi ở nhóm (FR-003). null cho các sự
    // kiện không có người gửi rõ ràng (vd "được thêm vào nhóm mới").
    String? fromUserId,
    // Feature 032 — avatar người gửi do server đính kèm trong payload tin nhắn
    // nhóm. Là nguồn chính; phần tra cache bên dưới chỉ còn là lưới đỡ.
    Avatar? senderAvatar,
  }) {
    if (messageId.isNotEmpty && !notifiedMsgIds.add(messageId)) return;
    if (notifiedMsgIds.length > 1000) {
      notifiedMsgIds
        ..clear()
        ..add(messageId);
    }

    final isMuted = conv != null && conv.isMutedNow();
    final activePeer = ref.read(activePeerStateProvider);
    final isAppFocused =
        ref.read(focusTrackerProvider) == AppLifecycleState.resumed;
    final isViewingThisChat =
        activePeer != null &&
        (activePeer.peerId == chatId || activePeer.conversationId == chatId);

    // Chỉ báo động khi người dùng không xem phòng chat đó hoặc app chạy ngầm
    final shouldAlert = !isViewingThisChat || !isAppFocused;

    if (shouldAlert) {
      ref
          .read(conversationUiProvider.notifier)
          .incrementUnread(chatId, initialCount: conv?.unreadCount ?? 0);
      if (isMentioned) {
        ref
            .read(conversationUiProvider.notifier)
            .setHasUnreadMention(chatId, true);
      }
    }

    // Trong cửa sổ chặn ngay sau khi app quay lại, các tin đến là do recovery
    // replay (đã được push notification báo khi app ở nền) → chỉ cập nhật
    // badge/unread ở trên, KHÔNG phát chuông/thông báo để tránh báo trùng.
    // Chỉ áp dụng trên nền tảng có push nền (mobile); desktop/web không có push
    // nền nên tin replay là tin chưa từng được báo — phải để chuông kêu (xem
    // [_platformHasBackgroundPush]).
    final inReconnectReplayGuard =
        _platformHasBackgroundPush &&
        DateTime.now().millisecondsSinceEpoch < reconnectReplayMuteUntilMs;

    final isKhac =
        conv != null &&
        isConversationInKhac(conv, ref.read(conversationUiProvider));

    final settings = ref.read(appSettingsProvider);
    final shouldPlaySound =
        !inReconnectReplayGuard &&
        ((shouldAlert && !isMuted) || isMentioned) &&
        settings.playSound;
    final shouldShowNotification =
        !inReconnectReplayGuard &&
        shouldAlert &&
        (!isMuted || isMentioned) &&
        settings.showNotifications;

    // Phát âm thanh in-app bằng chuông riêng của app.
    // - Desktop (macOS/Windows/Linux): LUÔN tự phát vì thông báo hệ thống đã bị
    //   tắt tiếng (xem NotificationService.showLocalNotification) — app không bị
    //   suspend nên audioplayers chạy được cả khi cửa sổ không focus.
    // - Web: html.Notification không đảm bảo có tiếng nên phát bù.
    // - Mobile: chỉ phát khi đang focus; lúc app nền/killed push notification lo.
    final isDesktop =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);
    if (shouldPlaySound && (isAppFocused || kIsWeb || isDesktop)) {
      ref.read(notificationServiceProvider).playMessageSound();
    }

    DiagLog.log(
      '[ALERT] msg=$messageId shouldAlert=$shouldAlert isAppFocused=$isAppFocused '
      'shouldShow=$shouldShowNotification inReplayGuard=$inReconnectReplayGuard '
      'muted=$isMuted showNotifSetting=${settings.showNotifications}',
    );

    if (shouldShowNotification) {
      final isRoom = conv?.isRoom == true || isRoomChat;
      final prefix = isMentioned ? currentL10n().mentionedPrefix : '';
      // Dấu hiệu nhận biết đây là thông báo của một nhóm chat, đặt ngay đầu tiêu
      // đề để phân biệt nhanh với tin nhắn 1-1.
      const groupBadge = '👥 ';
      final conversationName = isRoom
          ? (conv?.name ?? senderLabelFallback)
          : (conv?.peer?.displayName ?? senderLabelFallback);
      final senderLabel =
          prefix + (isRoom ? '$groupBadge$conversationName' : conversationName);

      final String contentText;
      if (settings.previewMessage) {
        // Thông báo hệ thống chỉ nhận văn bản thuần — bóc dấu định dạng, nếu
        // không `*_xin chào_*` hiện nguyên cả dấu sao và gạch dưới.
        contentText = text.isNotEmpty
            ? stripInlineMarkdown(text)
            : contentTypeSnippet(contentType, fileName: attachmentName);
      } else {
        contentText = currentL10n().newMessage;
      }

      final textSnippet = (isRoom && settings.previewMessage)
          ? '$senderLabelFallback: $contentText'
          : contentText;

      if (isAppFocused) {
        final context = rootNavigatorKey.currentContext;
        if (context != null) {
          InAppNotificationBanner.show(
            context: context,
            title: senderLabel,
            body: textSnippet,
            avatar: conv?.avatar,
            seed: chatId,
            onTap: () {
              ref.read(routerProvider).push('/chat/$chatId');
            },
          );
        }
      } else {
        DiagLog.log('[ALERT] → showLocalNotification("$senderLabel")');
        // Feature 032 — avatar trên notification: DM dùng avatar người đối
        // diện; nhóm PHẢI dùng avatar của người gửi tin nhắn cụ thể (không
        // phải avatar nhóm).
        //
        // Với nhóm, nguồn là avatar server đính kèm trong payload tin nhắn.
        // senderProfilesProvider chỉ còn là lưới đỡ và hầu như không đỡ được
        // gì: nó là FutureProvider.autoDispose, nên `read` từ đây (không ai
        // watch) luôn trả AsyncLoading → valueOrNull null, trừ đúng lúc có màn
        // hình khác đang mở cùng hội thoại. Không được đổi thành await: chờ
        // mạng ở đây là chặn/trễ notification (FR-006).
        final notificationAvatar = isRoom
            ? (senderAvatar ??
                  (fromUserId == null
                      ? null
                      : ref
                            .read(senderProfilesProvider(chatId))
                            .valueOrNull?[fromUserId]
                            ?.avatar))
            : conv?.avatar;
        ref
            .read(notificationServiceProvider)
            .showLocalNotification(
              senderLabel,
              // Thông báo hệ điều hành chỉ hiện chữ thuần, không vẽ được biểu
              // tượng `:v` như banner trong app → thay bằng emoji gần giống.
              chompEmoticonsAsPlainTextEmoji(textSnippet),
              chatId: chatId,
              messageId: messageId,
              // Tắt "phát âm thanh" phải im cả thông báo hệ thống, không chỉ
              // chuông in-app — nếu không, người dùng vẫn nghe tiếng của OS.
              silent: !settings.playSound,
              avatarUrl: notificationAvatar != null
                  ? Env.fixLocalhost(notificationAvatar.smallUrl)
                  : null,
              // Đã tính cả tin này: nhánh shouldAlert ở trên vừa tăng số.
              unreadCount: ref
                  .read(conversationUiProvider)
                  .unreadOverride[chatId],
            );
      }
    }
  }

  // Fingerprint của lần sync gần nhất — KHÔNG phụ thuộc myId. Mỗi tin nhắn
  // đến đều đổi conversationsProvider và kích syncSubscriptions; khi tập hội
  // thoại không đổi thì bỏ qua sớm, khỏi đọc secure storage + dựng lại kênh.
  // Đổi tài khoản luôn làm đổi danh sách hội thoại (cache bị clear) nên không
  // có nguy cơ giữ subscription của user cũ.
  Set<String>? lastSyncFingerprint;

  Future<void> syncSubscriptions(List<ConversationSummary> convs) async {
    final fingerprint = <String>{
      for (final c in convs)
        if ((c.chatKey).isNotEmpty)
          if (c.isSelf)
            'self:${c.conversationId}'
          else if (c.isRoom)
            'room:${c.conversationId}'
          else
            'dm:${c.chatKey}',
    };
    if (setEquals(lastSyncFingerprint, fingerprint)) return;

    final myId = await ref.read(authStorageProvider).readUserId();
    if (isDisposed) return;
    if (myId == null) return;
    lastSyncFingerprint = fingerprint;

    final targetChannels = <String>{'system:$myId'};
    for (final c in convs) {
      final chatId = c.chatKey;
      if (chatId.isEmpty) continue;
      // Feature 030 — Kho cá nhân có kênh riêng `chat:self:<userId>`. KHÔNG
      // dùng công thức dm-key với hai lần cùng một id: nó tạo ra tên kênh mà
      // phía backend hiểu là "DM của tôi với chính tôi", lệch với kênh server
      // thực sự phát lên.
      final channel = c.isSelf
          ? 'chat:self:$myId'
          : c.isRoom
          ? 'chat:room:$chatId'
          : 'chat:dm:${myId.compareTo(chatId) <= 0 ? '${myId}_$chatId' : '${chatId}_$myId'}';
      targetChannels.add(channel);
    }

    // 1. Huỷ subscribe các kênh không còn trong danh sách hội thoại gần đây
    final keysToRemove = <String>[];
    activeSubs.forEach((channel, sub) {
      if (!targetChannels.contains(channel)) {
        sub.cancel();
        keysToRemove.add(channel);
      }
    });
    for (final k in keysToRemove) {
      activeSubs.remove(k);
    }

    // 2. Subscribe các kênh mới
    for (final channel in targetChannels) {
      if (activeSubs.containsKey(channel)) continue;

      final sub = centrifugoSvc
          .subscribeDm(channel)
          .listen(
            (event) {
              if (isDisposed) return;
              final chatId = channel.startsWith('system:')
                  ? 'system'
                  : (chatIdFromChannel(channel, myId) ?? '');

              if (chatId.isEmpty) return;

              if (event is ChatRecalledEvent) {
                ref
                    .read(messageRepositoryProvider)
                    .cacheMessageRecall(
                      chatId,
                      event.messageId,
                      event.recalledAt,
                    );
                // Dòng preview trong danh sách hội thoại và màn "Tin nhắn quan
                // trọng" đều đang giữ nội dung cũ của tin vừa bị thu hồi.
                ref
                    .read(conversationsProvider.notifier)
                    .applyRecallInMemory(chatId, event.messageId);
                ref.invalidate(bookmarksProvider);
                // Thông báo cục bộ đang hiện nội dung tin này thì gỡ luôn.
                ref
                    .read(notificationServiceProvider)
                    .cancelNotificationForMessage(chatId, event.messageId);
              } else if (event is ChatReactionEvent) {
                ref
                    .read(messageRepositoryProvider)
                    .cacheMessageReaction(
                      chatId,
                      event.messageId,
                      event.userId,
                      event.emoji,
                    );
              }

              // Feature 017 — sự kiện cuộc gọi: đổ chuông toàn app qua
              // callControllerProvider (overlay CallOverlayHost render theo state).
              // Feature 018 — kèm đóng UI cuộc gọi native nếu background handler
              // vừa hiển thị trong cửa sổ giao thoa background→foreground:
              // foreground chỉ có MỘT nguồn chuông là overlay (FR-007, R5).
              if (event is CallInviteEvent) {
                unawaited(_ringInAppForInvite(ref, event));
                return;
              }
              if (event is CallRingStopEvent) {
                ref.read(callControllerProvider.notifier).handleRingStop(event);
                unawaited(
                  ref
                      .read(callPushServiceProvider)
                      .endNativeIncoming(event.callId),
                );
                return;
              }
              if (event is CallStatusEvent) {
                ref.read(callControllerProvider.notifier).handleStatus(event);
                ref
                    .read(activeCallStatusProvider.notifier)
                    .handleStatus(channel, event);
                return;
              }
              // Feature 022 — poll/Q&A trong cuộc gọi (envelope versioned trên
              // kênh system:<myId>). Controller khử trùng theo payload.id.
              if (event is CallPollEvent) {
                ref
                    .read(callControllerProvider.notifier)
                    .handlePollEvent(event);
                return;
              }
              if (event is CallQaEvent) {
                ref
                    .read(callControllerProvider.notifier)
                    .handleQuestionEvent(event);
                return;
              }

              if (event is ChatMessageEvent) {
                final msg = event.message;
                DiagLog.log(
                  '[RECV] chat msg id=${msg.id} from=${msg.from} '
                  'senderName=${msg.senderName} channel=$channel',
                );

                // Recovery của Centrifugo phát lại (replay) các publication gần
                // đây mỗi khi client kết nối lại. Tin đã có trong cache cục bộ
                // thì KHÔNG báo động lại (chuông/thông báo).
                //
                // Cache KHÔNG dùng để quyết định cập nhật danh sách: lịch sử tải
                // qua REST (mở khung chat, tải trước 5 hội thoại đầu) cũng ghi
                // vào đây, nên một tin thật sự mới có thể "đã có trong cache"
                // trước khi realtime kịp tới. handleNewMessage tự lọc replay bằng
                // tin cuối đang hiển thị.
                final alreadyKnown = ref
                    .read(messageRepositoryProvider)
                    .isMessageCached(chatId, msg.id);
                ref.read(messageRepositoryProvider).cacheMessage(chatId, msg);
                final isFromMe = msg.from == myId;

                // Lấy thông tin hội thoại tương ứng từ danh sách hiện tại TRƯỚC khi
                // handleNewMessage cập nhật để tránh stale/null.
                final currentConvs =
                    ref.read(conversationsProvider).valueOrNull ?? [];
                ConversationSummary? conv;
                for (final c in currentConvs) {
                  if (c.peer?.id == chatId || c.conversationId == chatId) {
                    conv = c;
                    break;
                  }
                }

                final isRoomChat =
                    conv?.isRoom == true || channel.startsWith('chat:room:');

                // Resolve tên người gửi trong room từ cache members ở tầng
                // feature rồi truyền xuống notifier — tránh để tầng data
                // (ConversationsNotifier) đọc ngược provider của feature (FE-01).
                String? roomSenderName;
                // Dòng xem trước phải hiện tên gợi nhớ của chính người xem, mà
                // `msg.previewText` server dựng bằng tên toàn cục (payload phát
                // chung cho cả kênh). Danh sách thành viên đã áp tên gợi nhớ nên
                // dịch lại tại đây khi có; thiếu thì lùi về bản của server.
                String? previewTextOverride;
                if (isRoomChat) {
                  final membersAsync = ref.read(roomMembersProvider(chatId));
                  if (membersAsync.hasValue) {
                    final members = membersAsync.value ?? const <RoomMember>[];
                    for (final m in members) {
                      if (m.userId == msg.from) {
                        roomSenderName = m.displayName;
                        break;
                      }
                    }
                    previewTextOverride = resolveMentionsWithMembers(
                      msg.text,
                      members,
                    );
                  }
                }

                ref
                    .read(conversationsProvider.notifier)
                    .handleNewMessage(
                      chatId,
                      msg,
                      myId,
                      roomSenderName: roomSenderName,
                      previewTextOverride: previewTextOverride,
                    );

                // Tin của chính mình (gửi từ thiết bị khác) chỉ cần cập nhật dòng
                // xem trước ở trên, không báo động.
                if (isFromMe || alreadyKnown) return;

                // @mention authoritative: server đã xác thực người được nhắc và
                // gắn userId vào payload → dùng trực tiếp, không so khớp text.
                final isMentioned =
                    msg.mentionsAll || msg.mentionedUserIds.contains(myId);

                emitIncomingMessageAlert(
                  chatId: chatId,
                  messageId: msg.id,
                  // Ưu tiên tên do server đính kèm (msg.senderName) khi hội thoại
                  // chưa có trong danh sách cục bộ; thiếu thì dùng nhãn chung
                  // chứ không phải userId thô.
                  conv: conv,
                  senderLabelFallback: (msg.senderName?.isNotEmpty ?? false)
                      ? msg.senderName!
                      : _unknownSenderLabel,
                  contentType: msg.contentType,
                  // Thông báo nằm ngoài khung chat nên không dịch được tham
                  // chiếu `<@userId>` — dùng bản server đã dịch sẵn.
                  text: msg.previewText ?? msg.text,
                  isRoomChat: isRoomChat,
                  isMentioned: isMentioned,
                  attachmentName: msg.attachment?.name,
                  fromUserId: msg.from,
                  senderAvatar: msg.senderAvatar,
                );
              } else if (event is SystemMessageNotifyEvent) {
                // Tin nhắn ĐẦU TIÊN của một cuộc trò chuyện mới, báo qua kênh system
                // (người nhận chưa kịp subscribe kênh chat). Phát thông báo in-app và
                // đảm bảo hội thoại được đồng bộ vào danh sách + subscribe kênh chat.
                if (event.from == myId) return;
                final targetChatId = event.isRoom
                    ? event.conversationId
                    : event.from;
                final currentConvs =
                    ref.read(conversationsProvider).valueOrNull ?? [];
                ConversationSummary? conv;
                for (final c in currentConvs) {
                  if (c.peer?.id == targetChatId ||
                      c.conversationId == targetChatId) {
                    conv = c;
                    break;
                  }
                }
                if (conv == null) {
                  ref
                      .read(conversationsProvider.notifier)
                      .triggerBackgroundSync();
                }
                final me = ref.read(meProvider).valueOrNull;
                final mentionedIds = event.mentionedUserIds;
                // Máy chủ mới gửi kèm userId được nhắc — tin cậy nó, vì text
                // đã dịch sang tên nên dò tên sẽ báo nhầm người trùng tên.
                final isMentioned = mentionedIds != null
                    ? event.mentionsAll || mentionedIds.contains(myId)
                    : me != null &&
                          _checkIsMentioned(
                            event.text,
                            me.displayName,
                            me.username,
                            event.isRoom,
                          );
                emitIncomingMessageAlert(
                  chatId: targetChatId,
                  messageId: event.messageId,
                  conv: conv,
                  senderLabelFallback: event.senderName.isNotEmpty
                      ? event.senderName
                      : _unknownSenderLabel,
                  contentType: event.contentType,
                  text: event.text,
                  isRoomChat: event.isRoom,
                  isMentioned: isMentioned,
                  attachmentName: event.attachmentName,
                  fromUserId: event.from,
                );
              } else if (event is AppointmentReminderEvent) {
                handleAppointmentReminder(event);
              } else if (event is ChatJoinEvent && event.userId != myId) {
                // Feature 036 — chỉ là gợi ý lạc quan cho cảm giác nhanh; máy
                // chủ vẫn là nơi quyết định ở lần hỏi kế tiếp.
                //
                // Cố tình KHÔNG xử lý ChatLeaveEvent: tín hiệu rời kênh phát
                // theo TỪNG KẾT NỐI chứ không theo người dùng, nên đóng một
                // thiết bị sẽ báo nhầm người còn đang dùng thiết bị khác là đã
                // rời đi. Đó chính là nguồn sai khiến điện thoại, máy tính và
                // web hiển thị khác nhau.
                ref
                    .read(userPresenceProvider.notifier)
                    .hintOnline(event.userId);
              } else if (event is SystemConversationEvent) {
                // Được thêm vào nhóm mới → phát chuông + banner + đánh dấu chưa
                // đọc (badge + tên đậm) hệt như khi có tin nhắn mới.
                // emitIncomingMessageAlert tự bỏ qua nếu đang mở chính nhóm đó
                // (vd người tạo vừa vào nhóm) nên không làm phiền người tạo.
                if (event.type == 'room.joined' &&
                    event.conversationId.isNotEmpty) {
                  final currentConvs =
                      ref.read(conversationsProvider).valueOrNull ?? [];
                  ConversationSummary? conv;
                  for (final c in currentConvs) {
                    if (c.conversationId == event.conversationId ||
                        c.peer?.id == event.conversationId) {
                      conv = c;
                      break;
                    }
                  }
                  emitIncomingMessageAlert(
                    chatId: event.conversationId,
                    // Dedup theo conversationId → chỉ báo đúng 1 lần cho 1 nhóm.
                    messageId: event.conversationId,
                    conv: conv,
                    senderLabelFallback: currentL10n().newGroup,
                    contentType: 'system',
                    text: currentL10n().youWereAddedToGroup,
                    isRoomChat: true,
                  );
                }
                ref
                    .read(conversationsProvider.notifier)
                    .triggerBackgroundSync();
              } else if (event is RoomManagementEvent &&
                  event.isJoinRequestChange) {
                // Feature 037 — chỉ hàng chờ đổi: không nạp lại info/thành
                // viên/danh sách hội thoại cho mỗi lần có người được đề xuất.
                ref.invalidate(roomJoinRequestsProvider(event.roomId));
              } else if (event is RoomManagementEvent) {
                // Điểm invalidate trung tâm cho mọi màn hình đang watch nhóm
                // (info panel, danh sách thành viên — kể cả mở qua route riêng),
                // vì các provider là family global.
                ref.invalidate(roomInfoProvider(event.roomId));
                ref.invalidate(roomMembersProvider(event.roomId));
                ref.invalidate(roomBlockedMembersProvider(event.roomId));
                // Trưởng nhóm (`createdBy`) nằm ở đây chứ không ở hai provider
                // trên — thiếu dòng này thì đổi trưởng nhóm chỉ hiện ra sau khi
                // tải lại app. autoDispose nên không ai xem thì không tốn gì.
                ref.invalidate(conversationInfoProvider(event.roomId));
                ref
                    .read(conversationsProvider.notifier)
                    .triggerBackgroundSync();
              } else if (event is SystemTypingEvent && event.userId != myId) {
                ref
                    .read(conversationsTypingProvider.notifier)
                    .onTyping(dmKey: event.dmKey, userId: event.userId);
              } else if (event is SystemRoomTypingEvent &&
                  event.userId != myId) {
                // ROOM: khóa hội thoại là conversationId (không phải dmKey).
                ref
                    .read(conversationsTypingProvider.notifier)
                    .onTyping(
                      dmKey: event.conversationId,
                      userId: event.userId,
                    );
              } else if (event is AvatarUpdatedEvent) {
                _onAvatarUpdated(ref, myId, event);
              } else if (event is ProfileUpdatedEvent) {
                _onProfileUpdated(ref, myId, event);
              } else if (event is AccountStatusChangedEvent) {
                _onAccountStatusChanged(ref);
              } else if (event is ChatReadEvent) {
                if (event.userId == myId) {
                  final currentConvs =
                      ref.read(conversationsProvider).valueOrNull ?? [];
                  ConversationSummary? conv;
                  String targetChatId = event.conversationId;
                  for (final c in currentConvs) {
                    if (c.conversationId == event.conversationId) {
                      conv = c;
                      targetChatId = c.chatKey;
                      break;
                    }
                  }
                  DiagLog.log(
                    '[READ] ChatReadEvent conv=${event.conversationId} '
                    'lastReadTs=${event.lastReadMessageTs} '
                    'convLastTs=${conv?.lastMessage.ts} channel=$channel',
                  );

                  // `message.read` được publish lên kênh chat (namespace lưu
                  // history 24h + force_recovery) nên Centrifugo REPLAY các
                  // event đọc cũ mỗi khi client kết nối lại. Chỉ đồng bộ "đã
                  // đọc" khi mốc đọc đã bắt kịp tin mới nhất của hội thoại; nếu
                  // còn tin mới hơn mốc đọc (event cũ bị replay) thì bỏ qua —
                  // tránh xoá nhầm badge chưa-đọc hàng loạt vài giây sau reload.
                  final caughtUp =
                      conv != null &&
                      event.lastReadMessageTs >= conv.lastMessage.ts;
                  if (caughtUp) {
                    ref
                        .read(conversationUiProvider.notifier)
                        .markReadLocally(targetChatId);

                    // Hủy thông báo cục bộ của cuộc hội thoại này nếu có
                    ref
                        .read(notificationServiceProvider)
                        .cancelNotification(targetChatId);
                  }
                }
              } else if (event is ChatReadAllSyncEvent) {
                if (event.userId == myId) {
                  DiagLog.log(
                    '[READALL] ChatReadAllSyncEvent user=${event.userId} channel=$channel',
                  );
                  ref
                      .read(conversationUiProvider.notifier)
                      .markAllAsReadLocally();

                  // Xóa toàn bộ thông báo cục bộ
                  ref
                      .read(notificationServiceProvider)
                      .cancelAllNotifications();
                }
              } else if (event is ChatHistoryClearedEvent) {
                // Một thiết bị khác của user (hoặc chính thiết bị này) vừa xóa
                // lịch sử hội thoại → ẩn tin cũ khỏi cache + reset preview. Map
                // conversationId → khóa cache (peer.id cho DM, conversationId
                // cho room). chat_screen đang mở lắng nghe qua signal riêng.
                final currentConvs =
                    ref.read(conversationsProvider).valueOrNull ?? [];
                String cacheId = event.conversationId;
                for (final c in currentConvs) {
                  if (c.conversationId == event.conversationId) {
                    cacheId = c.chatKey;
                    break;
                  }
                }
                ref
                    .read(conversationRepositoryProvider)
                    .clearCachedMessages(cacheId);
                ref
                    .read(conversationsProvider.notifier)
                    .clearHistoryInMemory(event.conversationId);
                ref.read(historyClearedSignalProvider.notifier).state = (
                  cacheId: cacheId,
                  at: event.at,
                );
                // Tin trước mốc xoá lịch sử không còn mở được nên cũng rời khỏi
                // màn "Tin nhắn quan trọng" (server lọc theo cùng mốc).
                ref.invalidate(bookmarksProvider);
                _refreshInfoPanelContent(ref, event.conversationId);
                ref
                    .read(notificationServiceProvider)
                    .cancelNotification(cacheId);
              } else if (event is ChatConversationDeletedEvent) {
                // User vừa xóa hội thoại (có thể từ thiết bị khác) → gỡ item
                // khỏi danh sách + dọn cache tin nhắn và thông báo cục bộ. Màn
                // chat đang mở dùng chung signal với history_cleared vì hiệu
                // ứng phía trong hội thoại là như nhau: lịch sử cũ biến mất.
                final currentConvs =
                    ref.read(conversationsProvider).valueOrNull ?? [];
                String cacheId = event.conversationId;
                for (final c in currentConvs) {
                  if (c.conversationId == event.conversationId) {
                    cacheId = c.chatKey;
                    break;
                  }
                }
                ref
                    .read(conversationRepositoryProvider)
                    .clearCachedMessages(cacheId);
                ref
                    .read(conversationsProvider.notifier)
                    .removeConversationInMemory(event.conversationId);
                ref.read(conversationDeletedSignalProvider.notifier).state = (
                  cacheId: cacheId,
                  at: event.at,
                );
                _refreshInfoPanelContent(ref, event.conversationId);
                ref.invalidate(bookmarksProvider);
                ref
                    .read(notificationServiceProvider)
                    .cancelNotification(cacheId);
              } else if (event is ChatMessagesHiddenEvent) {
                // Chính user vừa "xoá ở phía tôi" (hoặc hoàn tác) — có thể từ
                // thiết bị khác. Dọn cache của đúng hội thoại đó và báo cho màn
                // chat đang mở; danh sách tin đã đánh dấu cũng đổi theo vì
                // bookmark của tin đang ẩn thôi hiển thị.
                final currentConvs =
                    ref.read(conversationsProvider).valueOrNull ?? [];
                String cacheId = event.conversationId;
                for (final c in currentConvs) {
                  if (c.conversationId == event.conversationId) {
                    cacheId = c.chatKey;
                    break;
                  }
                }
                final ids = event.messageIds.toSet();
                if (event.hidden) {
                  unawaited(
                    ref
                        .read(messageRepositoryProvider)
                        .dropCachedMessages(cacheId, ids),
                  );
                }
                ref.read(messagesHiddenSignalProvider.notifier).state = (
                  cacheId: cacheId,
                  messageIds: ids,
                  hidden: event.hidden,
                  at: event.at,
                );
                ref.invalidate(bookmarksProvider);
                _refreshInfoPanelContent(ref, event.conversationId);
                // Tin cuối của hội thoại có thể vừa bị ẩn → preview trong danh
                // sách phải lùi về tin trước đó.
                ref
                    .read(conversationsProvider.notifier)
                    .triggerBackgroundSync();
              } else if (event is MyDocumentsItemsRemovedEvent) {
                // Feature 031 (FR-025, FR-026) — Mục vừa rời kho ở thiết bị
                // khác, hoặc job dọn nội dung hết hạn vừa chạy. Gỡ khỏi cache
                // để dòng thời gian và các tab không còn vẽ mục đã biến mất.
                unawaited(
                  ref
                      .read(messageRepositoryProvider)
                      .dropCachedMessages(chatId, event.messageIds.toSet()),
                );
                ref.read(messagesHiddenSignalProvider.notifier).state = (
                  cacheId: chatId,
                  messageIds: event.messageIds.toSet(),
                  hidden: true,
                  at: event.at,
                );
                ref.invalidate(myDocumentsStorageProvider);
                ref
                    .read(conversationsProvider.notifier)
                    .triggerBackgroundSync();
              } else if (event is MyDocumentsItemKeptEvent) {
                // Nhãn "còn N ngày" phải biến mất trên thiết bị này nữa; dữ
                // liệu diện lưu trữ nằm trong payload tin nên nạp lại là đủ.
                unawaited(
                  ref.read(messageRepositoryProvider).dropCachedMessages(
                    chatId,
                    {event.messageId},
                  ),
                );
                ref.invalidate(myDocumentsStorageProvider);
              } else if (event is ChatSubscriptionRecoveredEvent) {
                if (!event.recovered) {
                  ref
                      .read(conversationsProvider.notifier)
                      .triggerBackgroundSync();
                }
              }
            },
            onError: (e) {
              developer.log(
                'globalMessageListener error on channel $channel',
                name: 'global_chat_listener',
                error: e,
              );
            },
          );
      activeSubs[channel] = sub;
    }
  }

  // Feature 036 — Theo dõi trạng thái hoạt động của những người trong danh sách
  // trò chuyện từ MỘT chỗ duy nhất. Làm ở đây thay vì rải watch/unwatch vào
  // từng widget avatar, vì hai lý do:
  //   1. Danh sách này đã là nguồn của hầu hết avatar trong ứng dụng, nên gom
  //      về một chỗ vẫn phủ đủ mà giữ đúng ràng buộc "một yêu cầu mỗi chu kỳ".
  //   2. Widget khởi động timer định kỳ sẽ làm mọi widget test dựng nó báo lỗi
  //      "Pending timers". Đặt trong provider này thì test nào không cần
  //      realtime sẽ không dựng tới nó.
  var watchedPeerIds = <String>{};
  void syncPresenceWatchSet(List<ConversationSummary> convs) {
    final nextPeerIds = <String>{
      for (final c in convs)
        if (!c.isRoom && !c.isSelf && c.peer != null) c.peer!.id,
    };
    final presence = ref.read(userPresenceProvider.notifier);
    for (final peerId in nextPeerIds.difference(watchedPeerIds)) {
      presence.watch(peerId);
    }
    for (final peerId in watchedPeerIds.difference(nextPeerIds)) {
      presence.unwatch(peerId);
    }
    watchedPeerIds = nextPeerIds;
  }

  ref.listen<AsyncValue<List<ConversationSummary>>>(conversationsProvider, (
    previous,
    next,
  ) {
    next.whenData((convs) {
      syncSubscriptions(convs);
      syncPresenceWatchSet(convs);
    });
  }, fireImmediately: true);

  ref.onDispose(() {
    isDisposed = true;
    for (final sub in activeSubs.values) {
      sub.cancel();
    }
    activeSubs.clear();
  });
});

/// Đổ chuông bằng lớp phủ trong app cho lời mời vừa tới qua realtime — trừ khi
/// màn hình cuộc gọi của hệ thống đã (hoặc sắp) đổ chuông cho chính cuộc này,
/// xem [CallPushService.shouldAppRingFor].
Future<void> _ringInAppForInvite(Ref ref, CallInviteEvent event) async {
  final pushService = ref.read(callPushServiceProvider);
  if (!await pushService.shouldAppRingFor(event.callId)) return;
  ref.read(callControllerProvider.notifier).handleInvite(event);
  // Cuộc gọi vẫn ĐANG đổ chuông → chỉ ẩn UI native, không được dùng endCall (nó
  // phát broadcast "từ chối" cho entry chưa accepted → backend chốt
  // ENDED(declined) trước khi người dùng kịp bấm nghe).
  unawaited(pushService.hideNativeIncoming(event.callId));
}

/// Feature 018 — nhận hành động Nghe từ UI cuộc gọi native: join qua luồng
/// accept của 017 rồi mở màn hình gọi; cuộc gọi vừa kết thúc (410) → toast.
Future<void> _attachCallPushSession(Ref ref) async {
  // Nơi hệ thống giữ màn hình cuộc gọi (iOS), phiên đã được nối từ lúc app khởi
  // động bằng một ref sống suốt đời app (systemCallUiSessionProvider). Nối đè ở
  // đây sẽ trói nó vào provider này, vốn bị huỷ mỗi lần đổi tài khoản.
  if (ref.read(callPushServiceProvider).systemOwnsCallUi) return;

  // Android 14+ không tự cấp quyền hiện cuộc gọi toàn màn hình nữa; thiếu nó thì
  // cuộc gọi đến lúc máy khoá chỉ còn một thông báo nhỏ. Nhắc ngay sau khi phiên
  // call push được nối, không chặn phần còn lại.
  unawaited(_promptFullScreenIntentPermission(ref));

  await attachNativeCallUiSession(ref);
}

/// Nhắc bật quyền hiện cuộc gọi toàn màn hình.
Future<void> _promptFullScreenIntentPermission(Ref ref) async {
  final pushService = ref.read(callPushServiceProvider);
  final context = await _waitForRootNavigatorContext();
  if (context == null) {
    DiagLog.log(
      '[CALL] không lấy được context gốc — bỏ nhắc quyền toàn màn hình',
    );
    return;
  }
  if (!context.mounted) return;
  try {
    await promptFullScreenIntentIfNeeded(context, pushService);
  } catch (e) {
    DiagLog.log('[CALL] nhắc quyền toàn màn hình lỗi: $e');
  }
}

/// Chờ navigator gốc gắn xong rồi mới trả context.
///
/// `globalMessageListenerProvider` được khởi tạo NGAY trong `build()` của app,
/// tức TRƯỚC khi `MaterialApp.router` dựng navigator — lúc đó
/// `rootNavigatorKey.currentContext` còn null. Thử đúng một lần rồi bỏ cuộc thì
/// hộp thoại xin quyền sẽ im lặng không bao giờ hiện.
Future<BuildContext?> _waitForRootNavigatorContext() async {
  const attemptInterval = Duration(milliseconds: 150);
  const maxAttempts = 20; // ~3 giây, đủ cho cả lần mở app lạnh
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
    final context = rootNavigatorKey.currentContext;
    if (context != null && context.mounted) return context;
    await Future<void>.delayed(attemptInterval);
  }
  return null;
}

void _onAvatarUpdated(Ref ref, String myId, AvatarUpdatedEvent event) {
  if (event.isUser) {
    if (event.id == myId) {
      ref.invalidate(meProvider);
    }
    ref
        .read(conversationsProvider.notifier)
        .handleAvatarUpdated(event.id, false, event.avatar);
    ref.invalidate(roomMembersProvider);
  } else if (event.isRoom) {
    ref
        .read(conversationsProvider.notifier)
        .handleAvatarUpdated(event.id, true, event.avatar);
    ref.invalidate(roomInfoProvider(event.id));
    // Ảnh ở đầu panel Thông tin lấy từ đây chứ không từ roomInfoProvider —
    // thiếu dòng này thì người đang mở panel vẫn thấy ảnh cũ tới khi mở lại.
    ref.invalidate(conversationInfoProvider(event.id));
  }
}

/// Một người đổi tên hiển thị: sửa mọi chỗ đang giữ bản sao của tên đó.
///
/// Cùng khuôn với [_onAvatarUpdated] — danh sách hội thoại patch tại chỗ (kèm
/// ghi cache đĩa), phần còn lại nạp lại vì tên nằm rải rác trong nhiều DTO.
void _onProfileUpdated(Ref ref, String myId, ProfileUpdatedEvent event) {
  if (event.id == myId) {
    ref.invalidate(meProvider);
  }
  ref
      .read(conversationsProvider.notifier)
      .handleDisplayNameUpdated(event.id, event.displayName);
  ref.invalidate(roomMembersProvider);
  // Tên người gửi vẽ trên bubble nhóm đến từ đây, và nó không phụ thuộc
  // roomMembersProvider nên phải nạp lại riêng.
  ref.invalidate(senderProfilesProvider);
  ref.invalidate(conversationInfoProvider);
}

/// Một người trong danh bạ vừa bị khoá tài khoản (hoặc vừa được mở khoá).
///
/// Trạng thái này nằm trong nhiều DTO khác nhau (`peer.active` của info DM,
/// `active` của từng thành viên nhóm) nên nạp lại thay vì patch từng chỗ — biến
/// cố hiếm, không đáng đánh đổi sự đơn giản. Màn chat đang mở tự lo phần của nó
/// trong `chat_screen.dart`, vì ô soạn tin phải khoá ngay lập tức.
void _onAccountStatusChanged(Ref ref) {
  ref.invalidate(conversationInfoProvider);
  ref.invalidate(roomMembersProvider);
}

/// Nội dung cũ của [conversationId] vừa đổi hàng loạt (ẩn phía tôi, xoá lịch
/// sử, xoá hội thoại) — có thể từ thiết bị khác. Panel thông tin đang mở phải
/// nạp lại số đếm và các kho xem trước; panel không mở thì đây là no-op.
void _refreshInfoPanelContent(Ref ref, String conversationId) {
  for (final provider in infoPanelContentProviders(conversationId)) {
    ref.invalidate(provider);
  }
}

bool _checkIsMentioned(
  String text,
  String myDisplayName,
  String myUsername,
  bool isRoom,
) {
  if (text.isEmpty) return false;

  // "@all" chỉ có nghĩa trong nhóm. Khớp đúng ranh giới (không dính @allen).
  if (isRoom && textMentionsName(text, 'all')) return true;

  return textMentionsName(text, myDisplayName) ||
      textMentionsName(text, myUsername);
}
