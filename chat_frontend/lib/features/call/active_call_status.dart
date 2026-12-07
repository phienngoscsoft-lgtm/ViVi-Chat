import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/centrifugo_service.dart';

final activeCallStatusProvider =
    StateNotifierProvider<
      ActiveCallStatusNotifier,
      Map<String, CallStatusEvent>
    >((ref) => ActiveCallStatusNotifier());

/// Feature 017 — Trạng thái "cuộc gọi đang diễn ra" theo kênh hội thoại,
/// nguồn cho banner tham gia cuộc gọi nhóm (FR-013). Key là tên kênh
/// (`chat:room:<id>` / `chat:dm:<dmKey>`) — chính kênh mà event đến.
class ActiveCallStatusNotifier
    extends StateNotifier<Map<String, CallStatusEvent>> {
  ActiveCallStatusNotifier() : super(const {});

  void handleStatus(String channel, CallStatusEvent event) {
    final next = Map<String, CallStatusEvent>.from(state);
    if (event.isLive) {
      next[channel] = event;
    } else {
      next.remove(channel);
    }
    state = next;
  }

  /// Xoá trạng thái "đang diễn ra" của một kênh khi biết chắc cuộc gọi đã kết
  /// thúc mà sự kiện `call.status` ended không tới (mất kết nối, app ngủ ở
  /// nền) — nếu không banner sẽ treo lại mãi.
  void clearChannel(String channel) {
    if (!state.containsKey(channel)) return;
    final next = Map<String, CallStatusEvent>.from(state)..remove(channel);
    state = next;
  }

  CallStatusEvent? liveCallOn(String channel) => state[channel];
}
