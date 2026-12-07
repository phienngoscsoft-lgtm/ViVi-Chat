import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/conversation_repository.dart';
import '../state/conversations_notifier.dart';
import '../state/nickname_revision.dart';

/// Đổi tên gợi nhớ của một người, rồi báo cho mọi nơi đang giữ tên đó biết.
///
/// Tên gợi nhớ là **toàn cục theo người xem**: bảng `user_nicknames` khoá theo
/// `(người xem, người được đặt tên)` chứ không theo hội thoại, nên server áp nó
/// vào mọi hội thoại có mặt người đó — kể cả các nhóm mà người dùng không hề mở.
///
/// Dùng [nicknameRevisionProvider] thay vì gọi `invalidate` cho từng provider:
/// các provider giữ tên đều `keepAlive` để tránh nhấp nháy avatar, nên bỏ cache
/// bằng tay vừa phải nhớ đủ danh sách (đã bỏ sót một lần) vừa phụ thuộc việc
/// provider có đang được theo dõi hay không tại đúng thời điểm — chính chỗ này
/// làm kết quả lúc đúng lúc sai. Tăng số thế hệ thì mọi instance tự tính lại.
Future<void> updateNicknameAndRefresh(
  WidgetRef ref, {
  required String conversationId,
  required String targetUserId,
  required String? nickname,
}) async {
  await ref
      .read(conversationRepositoryProvider)
      .updateNickname(conversationId, targetUserId, nickname);

  // Sửa ngay tên trong danh sách bằng dữ liệu client đã có, để không phải chờ
  // một vòng gọi mạng — và để tên vẫn đổi kể cả khi lần đồng bộ dưới đây hụt.
  ref
      .read(conversationsProvider.notifier)
      .applyNicknameLocally(targetUserId, nickname);

  ref.read(nicknameRevisionProvider.notifier).state++;
  ref.read(conversationsProvider.notifier).triggerBackgroundSync();
}
