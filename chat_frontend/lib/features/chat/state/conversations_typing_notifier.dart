import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/auth_storage.dart';
import '../../../services/centrifugo_service.dart';

/// Feature 004 (mở rộng) / Feature 014 — Notifier giữ tập "hội thoại nào đang
/// có ai đó gõ" cho màn conversations list. Khác [TypingNotifier] (per kênh) ở
/// chỗ notifier này là singleton cho cả màn list — key state là khóa hội thoại
/// (`dmKey` cho DM, `conversationId` cho ROOM), value là userId đang gõ.
///
/// Mỗi entry tự ẩn sau timeout 3s (research.md R4). Caller (ConversationsScreen)
/// chịu trách nhiệm subscribe `system:<myId>` và filter `userId == myId` trước
/// khi gọi `onTyping`.
class ConversationsTypingState {
  /// Map `dmKey` → userId đang gõ.
  final Map<String, String> typingByDm;

  /// Tăng mỗi mutation để Riverpod re-build cả khi map rỗng → rỗng.
  final int version;

  const ConversationsTypingState({
    this.typingByDm = const {},
    this.version = 0,
  });

  ConversationsTypingState withMap(Map<String, String> map) =>
      ConversationsTypingState(typingByDm: map, version: version + 1);

  /// Helper cho UI: dmKey này có ai đang gõ không?
  String? userTypingIn(String dmKey) => typingByDm[dmKey];
}

class ConversationsTypingNotifier
    extends StateNotifier<ConversationsTypingState> {
  /// Cùng dải timeout với TypingNotifier (3s).
  static const Duration kTimeout = Duration(seconds: 3);

  final Map<String, Timer> _timers = {};
  StreamSubscription<CentrifugoState>? _stateSub;

  ConversationsTypingNotifier({Stream<CentrifugoState>? centrifugoStateStream})
    : super(const ConversationsTypingState()) {
    if (centrifugoStateStream != null) {
      _stateSub = centrifugoStateStream.listen((s) {
        // FR-009 — mất kết nối realtime: ẩn mọi chỉ báo.
        if (s != CentrifugoState.connected) {
          clearAll();
        }
      });
    }
  }

  /// Nhận tín hiệu "userId đang gõ trong dmKey". Reset timer 3s.
  void onTyping({required String dmKey, required String userId}) {
    _timers[dmKey]?.cancel();
    _timers[dmKey] = Timer(kTimeout, () => _remove(dmKey));

    if (state.typingByDm[dmKey] != userId) {
      final next = Map<String, String>.from(state.typingByDm);
      next[dmKey] = userId;
      state = state.withMap(next);
    }
  }

  /// FR-004 — Khi nhận tin nhắn từ userId trong dmKey, ẩn chỉ báo ngay.
  void onMessageReceived({required String dmKey}) {
    _remove(dmKey);
  }

  /// FR-009 — Mất kết nối: clear toàn bộ.
  void clearAll() {
    if (state.typingByDm.isEmpty && _timers.isEmpty) return;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    state = state.withMap(const {});
  }

  void _remove(String dmKey) {
    _timers.remove(dmKey)?.cancel();
    if (!state.typingByDm.containsKey(dmKey)) return;
    final next = Map<String, String>.from(state.typingByDm)..remove(dmKey);
    state = state.withMap(next);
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

/// Singleton cho cả màn conversations list (không dùng family vì chỉ có
/// 1 list tại 1 thời điểm).
final conversationsTypingProvider =
    StateNotifierProvider<
      ConversationsTypingNotifier,
      ConversationsTypingState
    >((ref) {
      ref.watch(currentAccountIdProvider);
      final svc = ref.watch(centrifugoServiceProvider);
      return ConversationsTypingNotifier(
        centrifugoStateStream: svc.stateStream,
      );
    });
