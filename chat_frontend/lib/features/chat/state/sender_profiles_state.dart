import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/avatar.dart';
import '../../../data/models/conversation_info.dart';
import '../../../data/room_repository.dart';
import '../../profile/profile_state.dart';
import '../info/conversation_info_state.dart';
import 'nickname_revision.dart';

/// Tên hiển thị + avatar của một người trong phạm vi một hội thoại.
///
/// Nhiều màn hình chỉ nhận được `senderId` từ API (kho lưu trữ, tìm kiếm trong
/// hội thoại, xem ảnh toàn màn hình) nhưng vẫn phải vẽ avatar. Thay vì mỗi nơi
/// tự tra danh sách thành viên một kiểu, tất cả cùng dùng [senderProfilesProvider].
class SenderProfile {
  const SenderProfile({required this.displayName, this.avatar});

  final String displayName;
  final Avatar? avatar;
}

/// Bản đồ `userId → hồ sơ hiển thị` cho mọi người có thể là người gửi trong
/// hội thoại [conversationId].
///
/// - ROOM: danh sách thành viên đầy đủ qua `listRoomMembers` (`topMembers` của
///   info panel trên server cũ chỉ có 5 người nên không dựa vào được).
/// - DM: đối phương + chính mình.
///
/// Người đã rời nhóm không nằm trong bản đồ — caller fallback về chữ cái đầu.
final senderProfilesProvider = FutureProvider.family
    .autoDispose<Map<String, SenderProfile>, String>((
      ref,
      conversationId,
    ) async {
      ref.watch(nicknameRevisionProvider);
      final info = await ref.watch(
        conversationInfoProvider(conversationId).future,
      );
      final profiles = <String, SenderProfile>{};

      if (info.isRoom) {
        final members = await ref
            .watch(roomRepositoryProvider)
            .listRoomMembers(conversationId);
        for (final member in members) {
          profiles[member.userId] = SenderProfile(
            displayName: member.displayName,
            avatar: member.avatar,
          );
        }
      } else {
        final peer = info.peer;
        if (peer != null) {
          profiles[peer.id] = SenderProfile(
            displayName: peer.displayName,
            avatar: peer.avatar,
          );
        }
      }

      final me = await ref.watch(meProvider.future);
      profiles[me.id] = SenderProfile(
        displayName: me.displayName,
        avatar: me.avatar,
      );
      return profiles;
    });

/// Tra nhanh hồ sơ người gửi mà không cần chờ: trả null khi bản đồ chưa tải
/// xong hoặc người đó không còn trong hội thoại.
extension SenderProfileLookup on AsyncValue<Map<String, SenderProfile>> {
  SenderProfile? profileOf(String userId) => valueOrNull?[userId];

  Avatar? avatarOf(String userId) => profileOf(userId)?.avatar;
}

/// Dùng ở nơi chỉ có [ConversationInfo] trong tay (không watch được provider) —
/// vd dialog dựng từ snapshot info đã tải sẵn.
SenderProfile? senderProfileFromInfo(ConversationInfo info, String userId) {
  final peer = info.peer;
  if (peer != null && peer.id == userId) {
    return SenderProfile(displayName: peer.displayName, avatar: peer.avatar);
  }
  for (final member in info.topMembers ?? const []) {
    if (member.userId == userId) {
      return SenderProfile(
        displayName: member.displayName,
        avatar: member.avatar,
      );
    }
  }
  return null;
}
