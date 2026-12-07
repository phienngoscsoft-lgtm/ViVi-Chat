import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/auth_storage.dart';

/// Peer đang được mở trong cột chat ở wide-layout. Cần thiết cho cột thứ 4
/// (InfoPanel) — khi không có peer active thì panel ẩn (Feature 013).
///
/// Set bởi ChatScreen.initState (sau khi gọi getConversationInfoByPeer để
/// có conversationId), clear bởi ChatScreen.dispose.
class ActivePeer {
  final String peerId;
  final String conversationId;
  const ActivePeer({required this.peerId, required this.conversationId});
}

/// Về `null` khi đổi chủ phiên: giữ lại peer của tài khoản trước thì cột
/// InfoPanel mở đúng một hội thoại mà tài khoản mới không có quyền xem.
final activePeerStateProvider = StateProvider<ActivePeer?>((ref) {
  ref.watch(currentAccountIdProvider);
  return null;
});
