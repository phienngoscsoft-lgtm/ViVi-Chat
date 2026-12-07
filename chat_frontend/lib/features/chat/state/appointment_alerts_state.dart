import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/auth_storage.dart';
import '../../../services/centrifugo_service.dart';

/// Một nhắc hẹn vừa tới giờ và người dùng chưa bấm "Đã xem".
class AppointmentAlert {
  final String appointmentId;
  final String title;

  /// Hội thoại chứa nhắc hẹn — roomId với nhóm, userId người còn lại với DM.
  final String chatId;
  final bool isRoom;

  /// Tên nhóm / người liên quan, hiện trên dải cảnh báo.
  final String contextName;
  final DateTime firedAt;

  const AppointmentAlert({
    required this.appointmentId,
    required this.title,
    required this.chatId,
    required this.isRoom,
    required this.contextName,
    required this.firedAt,
  });

  factory AppointmentAlert.fromEvent(AppointmentReminderEvent event) =>
      AppointmentAlert(
        appointmentId: event.appointmentId,
        title: event.title,
        chatId: event.chatId,
        isRoom: event.isRoom,
        contextName: event.contextName,
        firedAt: DateTime.fromMillisecondsSinceEpoch(event.at),
      );
}

/// Các nhắc hẹn đã tới giờ mà người dùng chưa xác nhận, mới nhất đứng đầu.
///
/// Khác thông báo tin nhắn ở chỗ **không tự tắt**: nhắc hẹn là việc người dùng
/// chủ động đặt nên phải nằm đó tới khi họ bấm "Đã xem", kể cả khi họ đang mở
/// đúng hội thoại đó (lúc ấy luật thông thường "đang xem thì thôi báo" sẽ nuốt
/// mất thông báo và rất dễ lỡ hẹn).
class AppointmentAlertsNotifier extends Notifier<List<AppointmentAlert>> {
  /// Trần số cảnh báo giữ cùng lúc — máy để lâu không mở vẫn không phình bộ nhớ.
  static const int _maxAlerts = 20;

  @override
  List<AppointmentAlert> build() {
    // Đổi tài khoản thì cảnh báo của chủ phiên trước phải biến mất — nếu không,
    // người mới đăng nhập thấy tiêu đề nhắc hẹn của người cũ.
    ref.watch(currentAccountIdProvider);
    return const [];
  }

  void add(AppointmentAlert alert) {
    // Cùng một nhắc hẹn có thể tới hai lần (replay khi kết nối lại) — giữ bản đầu.
    if (state.any((a) => a.appointmentId == alert.appointmentId)) return;
    final next = [alert, ...state];
    state = next.length > _maxAlerts ? next.sublist(0, _maxAlerts) : next;
  }

  void dismiss(String appointmentId) {
    state = state
        .where((a) => a.appointmentId != appointmentId)
        .toList(growable: false);
  }

  void dismissAllForChat(String chatId) {
    state = state.where((a) => a.chatId != chatId).toList(growable: false);
  }

  /// Cảnh báo thuộc một hội thoại cụ thể, mới nhất trước.
  List<AppointmentAlert> forChat(String chatId) =>
      state.where((a) => a.chatId == chatId).toList(growable: false);
}

final appointmentAlertsProvider =
    NotifierProvider<AppointmentAlertsNotifier, List<AppointmentAlert>>(
      AppointmentAlertsNotifier.new,
    );
