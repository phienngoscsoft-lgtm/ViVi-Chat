import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/centrifugo_service.dart';

/// Feature 004 — Notifier giữ tập userId đang gõ trong một kênh typing
/// (`typing:dm:<dmKey>`). Family theo channel để 2 DM mở song song
/// (split view) không leak state cho nhau (FR-010).
///
/// US1: thêm user khi nhận event + auto-remove sau timeout 3s (timer/user).
/// US2 (mở rộng sau): remove ngay khi nhận tin nhắn từ user đó + clearAll
/// khi mất kết nối realtime.
///
/// FR-005 (không thấy chính mình đang gõ) được caller (ChatScreen) đảm bảo
/// bằng cách không gọi `onTypingEvent` khi `event.userId == myId`.
class TypingState {
  final Set<String> userIds;

  /// Tăng mỗi mutation để Riverpod re-build cả khi set rỗng → rỗng.
  final int version;

  const TypingState({this.userIds = const {}, this.version = 0});

  TypingState withUserIds(Set<String> userIds) =>
      TypingState(userIds: userIds, version: version + 1);
}

class TypingNotifier extends StateNotifier<TypingState> {
  /// Timeout ẩn indicator ở phía nhận. Theo research.md R4 = 3s.
  static const Duration kTimeout = Duration(seconds: 3);

  final Map<String, Timer> _timers = {};
  StreamSubscription<CentrifugoState>? _stateSub;

  TypingNotifier({Stream<CentrifugoState>? centrifugoStateStream})
    : super(const TypingState()) {
    if (centrifugoStateStream != null) {
      _stateSub = centrifugoStateStream.listen((s) {
        // FR-009 — mất kết nối realtime: ẩn mọi chỉ báo, không cho trạng
        // thái "kẹt" khi không còn nguồn cập nhật.
        if (s != CentrifugoState.connected) {
          clearAll();
        }
      });
    }
  }

  /// Nhận tín hiệu "userId đang gõ". Reset timer 3s mỗi lần nhận event
  /// mới cho cùng userId. Caller cần lọc userId == myId trước khi gọi.
  void onTypingEvent(String userId) {
    _timers[userId]?.cancel();
    _timers[userId] = Timer(kTimeout, () => _remove(userId));

    if (!state.userIds.contains(userId)) {
      final next = {...state.userIds, userId};
      state = state.withUserIds(next);
    }
  }

  /// FR-004 — Khi nhận tin nhắn từ userId, ẩn chỉ báo ngay (không đợi
  /// timeout). Tránh khoảng "treo" giữa "đang gõ" và tin nhắn mới.
  void onMessageReceived(String fromUserId) {
    _remove(fromUserId);
  }

  /// FR-009 — Mất kết nối realtime: xoá toàn bộ chỉ báo.
  void clearAll() {
    if (state.userIds.isEmpty && _timers.isEmpty) return;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    state = state.withUserIds(const {});
  }

  void _remove(String userId) {
    _timers.remove(userId)?.cancel();
    if (!state.userIds.contains(userId)) return;
    final next = {...state.userIds}..remove(userId);
    state = state.withUserIds(next);
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    super.dispose();
  }
}

/// Family theo kênh `typing:dm:<dmKey>` — mỗi cuộc DM 1 notifier.
/// Notifier nhận `stateStream` của Centrifugo để auto-clear khi mất kết nối
/// (FR-009).
final typingNotifierProvider =
    StateNotifierProvider.family<TypingNotifier, TypingState, String>((
      ref,
      channel,
    ) {
      final svc = ref.watch(centrifugoServiceProvider);
      return TypingNotifier(centrifugoStateStream: svc.stateStream);
    });
