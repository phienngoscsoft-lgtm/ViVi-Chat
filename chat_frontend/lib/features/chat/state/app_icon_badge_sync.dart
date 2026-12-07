import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/focus_tracker.dart';
import '../../../services/auth_storage.dart';
import '../../../services/notification_service.dart';
import '../../profile/profile_state.dart';
import 'conversation_ui_state.dart';
import 'conversations_notifier.dart';

/// Giữ số trên icon app (điện thoại), dock/taskbar (desktop) và tiêu đề tab
/// (web) khớp với tổng số tin chưa đọc đang hiện trong app.
///
/// Chạy bằng listener chứ KHÔNG đặt số trong `build()` của widget gốc. Khi cửa
/// sổ desktop bị ẩn / thu nhỏ / che kín, Flutter ngừng vẽ frame: widget
/// không build lại và Riverpod cũng không tính lại các provider dẫn xuất (nó
/// xả việc đó theo frame). Kết quả là số trên dock đứng yên đúng lúc người dùng
/// không nhìn vào cửa sổ — tức đúng lúc họ cần con số đó nhất.
final appIconBadgeSyncProvider = Provider.autoDispose<void>((ref) {
  final notifications = ref.watch(notificationServiceProvider);

  if (!ref.watch(sessionServicesAllowedProvider)) {
    // Không còn phiên (đăng xuất, bị thu hồi, bị khoá) hoặc đang chờ đổi mật
    // khẩu: số của tài khoản cũ phải biến mất, nếu không nó nằm lại tới khi
    // tiến trình chết. Còn đang đọc phiên lúc khởi động thì chưa biết gì —
    // giữ nguyên số hệ điều hành đang hiện.
    if (!ref.watch(myUserIdProvider).isLoading) {
      notifications.updateAppBadge(0);
    }
    return;
  }

  var disposed = false;
  var refreshQueued = false;
  var forceNextRefresh = false;
  var listUpdatePendingSinceResume = false;
  int? shownCount;
  ref.onDispose(() => disposed = true);

  void refresh() {
    refreshQueued = false;
    if (disposed) return;
    // Danh sách chưa nạp xong thì tổng là 0 giả. Đặt 0 lúc này sẽ xoá mất số
    // đúng mà push vừa đặt lên icon khi app còn tắt.
    if (!ref.read(conversationsProvider).hasValue) return;

    final unreadTotal = ref.read(totalUnreadCountProvider);
    final force = forceNextRefresh;
    forceNextRefresh = false;
    if (!force && unreadTotal == shownCount) return;
    shownCount = unreadTotal;
    notifications.updateAppBadge(unreadTotal);
  }

  // Dời sang microtask vì Riverpod gọi listener TRƯỚC khi đánh dấu các provider
  // dẫn xuất là cần tính lại: đọc tổng ngay trong listener sẽ ra số cũ. Tiện thể
  // gộp nhiều thay đổi liên tiếp thành một lần đặt số.
  void queueRefresh({bool force = false}) {
    forceNextRefresh = forceNextRefresh || force;
    if (refreshQueued) return;
    refreshQueued = true;
    scheduleMicrotask(refresh);
  }

  ref.listen(conversationsProvider, (_, _) {
    queueRefresh(force: listUpdatePendingSinceResume);
    listUpdatePendingSinceResume = false;
  });
  ref.listen(conversationUiProvider, (_, _) => queueRefresh());
  // Lúc app ở nền, push có thể đã đổi số trên icon mà không qua đây (iOS tự áp
  // `aps.badge`, Android đặt từ isolate nền), nên [shownCount] không còn đáng
  // tin. Nhưng cũng KHÔNG đặt lại ngay lúc quay về: số trong app lúc đó còn cũ
  // hơn số push vừa đặt. Chờ danh sách được cập nhật lại rồi mới đặt, kể cả
  // khi tổng trùng với lần đặt trước.
  ref.listen(focusTrackerProvider, (_, lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      listUpdatePendingSinceResume = true;
    }
  });
  queueRefresh();
});
