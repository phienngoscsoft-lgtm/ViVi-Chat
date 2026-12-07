import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/room/room_state.dart';
import '../chat/state/conversations_notifier.dart';
import 'call_controller.dart';

/// Tên người tham gia cuộc gọi theo cách NGƯỜI XEM muốn thấy — ưu tiên tên gợi
/// nhớ họ tự đặt.
///
/// Tên trong cuộc gọi đi theo token LiveKit của từng người: token của ai mang
/// tên hiển thị toàn cục của người đó, rồi LiveKit phát nguyên bản ấy cho tất cả
/// mọi người. Server không cá nhân hoá được, nên phải đổi ở client — may là
/// `identity` của mỗi người tham gia chính là userId, tra thẳng được.
///
/// Nguồn tên đều là dữ liệu server đã áp tên gợi nhớ sẵn: danh sách thành viên
/// nhóm cho cuộc gọi nhóm, danh sách hội thoại cho cuộc gọi riêng.
final callParticipantNamesProvider = Provider.autoDispose<Map<String, String>>((
  ref,
) {
  final names = <String, String>{};

  for (final conversation
      in ref.watch(conversationsProvider).valueOrNull ?? const []) {
    final peer = conversation.peer;
    if (peer != null) names[peer.id] = peer.displayName;
  }

  final conversationId = ref.watch(
    callControllerProvider.select((s) => s.conversationId),
  );
  if (conversationId != null) {
    final members = ref.watch(roomMembersProvider(conversationId)).valueOrNull;
    for (final member in members ?? const []) {
      names[member.userId] = member.displayName;
    }
  }

  return names;
});

/// Tên để hiển thị cho một người trong cuộc gọi. Lùi về [fallback] (tên LiveKit
/// mang theo) khi chưa tra được — người ngoài danh bạ vẫn phải có tên.
String callDisplayName(
  Map<String, String> names,
  String identity,
  String fallback,
) {
  final resolved = names[identity];
  if (resolved == null || resolved.trim().isEmpty) return fallback;
  return resolved;
}
