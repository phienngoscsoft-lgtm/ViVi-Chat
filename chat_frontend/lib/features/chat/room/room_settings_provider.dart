import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/room_settings.dart';
import '../../../data/room_repository.dart';
import '../../../services/centrifugo_service.dart';
import '../../../data/api_client.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../services/auth_storage.dart';

/// Feature 029 — Nguồn sự thật duy nhất cho cấu hình của một nhóm.
///
/// Vừa nạp qua REST lần đầu, vừa nghe sự kiện `room.settings.updated` trên kênh
/// nhóm để mọi thiết bị đang mở thấy thay đổi trong vài giây mà không phải thao
/// tác gì (FR-022).
///
/// Trạng thái luôn là một [RoomSettings] cụ thể, không bao giờ null: khi chưa
/// nạp xong hoặc mạng lỗi thì dùng [RoomSettings.defaults]. Giao diện nhờ vậy
/// không nhấp nháy giữa "chưa biết" và "đã biết", và một lần mất mạng không biến
/// nhóm thành nhóm bị khoá.
final roomSettingsProvider =
    NotifierProvider.family<RoomSettingsNotifier, RoomSettings, String>(
      RoomSettingsNotifier.new,
    );

class RoomSettingsNotifier extends FamilyNotifier<RoomSettings, String> {
  StreamSubscription<ChatEvent>? _eventSub;

  @override
  RoomSettings build(String roomId) {
    // Provider này sống suốt tiến trình. Không neo vào chủ tài khoản thì sau
    // một lần đăng xuất/đăng nhập nó giữ cờ của phiên trước và vẫn nghe trên
    // CentrifugoService đã dispose — không bao giờ thấy trưởng nhóm đổi cờ nữa.
    // Lúc chưa đăng nhập thì không nạp, không subscribe: gọi cũng chỉ nhận 401.
    if (ref.watch(currentAccountIdProvider) == null) {
      return RoomSettings.defaults;
    }
    ref.onDispose(() => _eventSub?.cancel());
    _listenToRoomChannel(roomId);
    unawaited(_load(roomId));
    return RoomSettings.defaults;
  }

  Future<void> _load(String roomId) async {
    try {
      state = await ref.read(roomRepositoryProvider).getRoomSettings(roomId);
    } catch (_) {
      // Giữ nguyên bộ mặc định: siết quyền vì lỗi mạng còn tệ hơn nới lỏng.
    }
  }

  void _listenToRoomChannel(String roomId) {
    final service = ref.read(centrifugoServiceProvider);
    _eventSub = service.subscribeChannel('chat:room:$roomId').listen(
      (event) {
        if (event is RoomSettingsUpdatedEvent &&
            event.conversationId == roomId) {
          state = event.settings;
        } else if (event is ChatSubscriptionRecoveredEvent &&
            !event.recovered) {
          // Kết nối lại mà không bù được các sự kiện đã lỡ (mất mạng lâu hơn
          // history của kênh) thì có thể đã lỡ luôn `room.settings.updated`.
          // Hỏi lại server, nếu không cờ cũ nằm đó tới khi khởi động lại app.
          unawaited(_load(roomId));
        }
      },
      // Mất kết nối realtime đã có banner riêng ở khung chat báo; ở đây chỉ
      // cần không vỡ, giá trị vẫn còn từ lần nạp gần nhất.
      onError: (_) {},
    );
  }

  /// Ghi cấu hình mới với cập nhật lạc quan: đổi giao diện ngay, và trả về giá
  /// trị cũ nếu server từ chối. Ném lại lỗi để lớp gọi hiển thị lý do.
  Future<void> save(RoomSettings next) async {
    final previous = state;
    state = next;
    try {
      state = await ref
          .read(roomRepositoryProvider)
          .updateRoomSettings(arg, next);
    } catch (error) {
      state = previous;
      rethrow;
    }
  }

  /// Nạp lại từ server — dùng khi màn hình mở lại sau một khoảng dài.
  Future<void> refresh() => _load(arg);
}

/// Thông điệp ngắn gọn cho người dùng khi ghi cấu hình thất bại.
String describeRoomSettingsError(Object error) {
  if (error is ApiException && error.message.isNotEmpty) {
    return error.message;
  }
  return currentL10n().roomSettingsSaveFailed;
}
