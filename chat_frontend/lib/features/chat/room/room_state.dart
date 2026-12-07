import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/room_repository.dart';
import '../state/nickname_revision.dart';
import '../state/conversations_notifier.dart';
import '../../../data/models/blocked_member.dart';
import '../../../data/models/room.dart';
import '../../../data/models/room_join_request.dart';
import '../../../services/auth_storage.dart';

/// Feature 014 — Riverpod state cho Group Chat.
///
/// - [createRoomControllerProvider]: AsyncNotifier xử lý submit form Tạo nhóm.
///   Sau khi tạo thành công → invalidate [conversationsProvider] để list re-fetch.
/// - [roomInfoProvider]: load room metadata (name, avatarUrl, memberCount, myRole).
/// - [roomMembersProvider]: load danh sách thành viên.
/// - [roomBlockedMembersProvider]: load danh sách thành viên bị chặn.
/// - [roomJoinRequestsProvider]: load hàng chờ duyệt thành viên mới (037).

final createRoomControllerProvider =
    AsyncNotifierProvider.autoDispose<CreateRoomController, Room?>(
      CreateRoomController.new,
    );

class CreateRoomController extends AutoDisposeAsyncNotifier<Room?> {
  @override
  Future<Room?> build() async => null;

  Future<Room> submit({
    String? name,
    required List<String> memberIds,
    required String clientRoomId,
  }) async {
    state = const AsyncValue.loading();
    try {
      final repo = ref.read(roomRepositoryProvider);
      final room = await repo.createRoom(
        name: name,
        memberIds: memberIds,
        clientRoomId: clientRoomId,
      );
      final convs = ref.read(conversationsProvider.notifier);
      // Optimistic: chèn nhóm mới vào danh sách ngay để người tạo thấy tức thì,
      // không phụ thuộc kết quả re-fetch bên dưới (có thể chậm/lỗi mạng).
      convs.upsertRoomConversation(room);
      // Đồng bộ lại để lấy đầy đủ metadata (unread, sender, ...) từ server.
      await convs.triggerBackgroundSync();
      // Chèn lại lần nữa: nếu re-fetch bị race (server chưa kịp thấy nhóm vừa
      // commit) và trả về list thiếu nhóm, lần upsert này đảm bảo nhóm không bị
      // ghi đè mất. Idempotent nên an toàn khi server đã có nhóm.
      convs.upsertRoomConversation(room);
      state = AsyncValue.data(room);
      return room;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }
}

/// Info room theo id — autoDispose family, cache sau khi fetch thành công.
///
/// `ref.keepAlive()` CHỈ gọi khi fetch thành công: vào lại phòng thì metadata
/// có sẵn ngay frame đầu (không chờ mạng); còn fetch lỗi thì provider vẫn
/// tự dispose → lần vào sau retry như cũ. Mọi thay đổi room đã có sẵn các
/// điểm `ref.invalidate(...)` (đổi tên/avatar, sự kiện realtime) nên cache
/// không bị stale.
final roomInfoProvider = FutureProvider.autoDispose.family<Room, String>((
  ref,
  roomId,
) async {
  // Cache "suốt phiên" phải kết thúc cùng phiên: `keepAlive` bên dưới giữ luôn
  // tên + avatar thành viên qua cả lần đăng xuất nếu không neo vào chủ tài
  // khoản. Áp dụng cho cả ba provider room có keepAlive trong file này.
  ref.watch(currentAccountIdProvider);
  final room = await ref.watch(roomRepositoryProvider).getRoom(roomId);
  ref.keepAlive();
  return room;
});

/// Danh sách thành viên room theo id — autoDispose family, cache sau khi
/// fetch thành công (cùng lý do với [roomInfoProvider]).
///
/// Đây là mảnh còn thiếu của fix "avatar hiện chữ cái 1–2s" (báo cáo hiệu năng
/// 10/07 mục 8): ảnh đã nằm sẵn trong cache đĩa, nhưng mỗi lần vào lại phòng
/// danh sách thành viên bị dispose → bubble nhận `senderAvatar = null` trong
/// lúc chờ API → vẫn thấy chữ cái rồi mới nhảy sang ảnh. Cache thành viên
/// suốt phiên thì avatar có ngay từ frame đầu. Thêm/xoá thành viên đã
/// invalidate provider này ở mọi điểm thay đổi (kể cả sự kiện Centrifugo).
final roomMembersProvider = FutureProvider.autoDispose
    .family<List<RoomMember>, String>((ref, roomId) async {
      ref.watch(currentAccountIdProvider);
      // Server áp tên gợi nhớ vào chính danh sách này, mà `keepAlive` bên dưới
      // giữ nó suốt phiên — không theo dõi số thế hệ thì tên cũ sống tới khi
      // tải lại app.
      ref.watch(nicknameRevisionProvider);
      final members = await ref
          .watch(roomRepositoryProvider)
          .listRoomMembers(roomId);
      ref.keepAlive();
      return members;
    });

/// Feature 014 US2 — Khi true, cột Info Panel (cột 4) render RoomManageView
/// thay vì RoomInfoBody. Toggle bằng nút "Quản lý nhóm" trong quick actions.
/// Bấm back trong RoomManageView header → set false → quay về info body.
final roomManageOpenProvider = StateProvider<bool>((_) => false);

/// Khi true, cột Info Panel render RoomLeadersView — subview "Trưởng & phó
/// nhóm" mở từ màn Quản lý nhóm. Back trong subview → set false → quay lại màn
/// Quản lý nhóm (vốn vẫn đang mở bên dưới).
final roomLeadersOpenProvider = StateProvider<bool>((_) => false);

/// Feature 014 US2 — Khi true, cột Info Panel render RoomMembersListView
/// (danh sách thành viên đầy đủ). Toggle bằng tap section "Thành viên nhóm"
/// trong RoomInfoBody (giống Zalo: tap row "N thành viên" → mở subview).
/// Back button quay về RoomInfoBody.
final roomMembersListOpenProvider = StateProvider<bool>((_) => false);

/// Feature Chặn khỏi nhóm — Khi true, cột Info Panel render RoomBlockedView.
/// Back button quay về RoomManageView.
final roomBlockedOpenProvider = StateProvider<bool>((_) => false);

/// Feature 037 — Khi true, cột Info Panel render RoomJoinRequestsView (danh
/// sách duyệt thành viên). Mở chồng lên màn Quản lý nhóm; back quay lại đó.
final roomJoinRequestsOpenProvider = StateProvider<bool>((_) => false);

/// Feature 037 — Yêu cầu tham gia đang chờ duyệt của một nhóm. Global listener
/// invalidate khi có `room.join_request.*` nên dải báo và số đếm tự cập nhật.
final roomJoinRequestsProvider = FutureProvider.autoDispose
    .family<List<RoomJoinRequest>, String>((ref, roomId) async {
      ref.watch(currentAccountIdProvider);
      final requests = await ref
          .watch(roomRepositoryProvider)
          .listJoinRequests(roomId);
      ref.keepAlive();
      return requests;
    });

final roomBlockedMembersProvider = FutureProvider.autoDispose
    .family<List<BlockedMember>, String>((ref, roomId) async {
      ref.watch(currentAccountIdProvider);
      final blocked = await ref
          .watch(roomRepositoryProvider)
          .listBlockedMembers(roomId);
      ref.keepAlive();
      return blocked;
    });
