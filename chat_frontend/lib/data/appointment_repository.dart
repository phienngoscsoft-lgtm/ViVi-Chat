import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/message.dart';

final appointmentRepositoryProvider = Provider<AppointmentRepository>((ref) {
  return AppointmentRepository(ref.watch(apiClientProvider));
});

/// Feature 015 — Nhắc hẹn (Zalo-style Reminder): tạo/sửa/huỷ và liệt kê nhắc hẹn
/// của một hội thoại (DM hoặc nhóm).
class AppointmentRepository {
  final ApiClient _api;
  AppointmentRepository(this._api);

  Future<ChatMessage> createAppointment({
    String? conversationId,
    String? peerId,
    required String title,
    required int appointmentTime,
    required String repeatType,
    required bool remindAll,
    required List<String> assigneeIds,
  }) async {
    final res =
        await _api.post(
              '/api/appointments',
              body: {
                'conversationId': ?conversationId,
                'peerId': ?peerId,
                'title': title,
                'appointmentTime': appointmentTime,
                'repeatType': repeatType,
                'remindAll': remindAll,
                'assigneeIds': assigneeIds,
              },
            )
            as Map<String, dynamic>;
    return ChatMessage.fromJson(res);
  }

  Future<void> updateAppointment(
    String id, {
    required String title,
    required int appointmentTime,
    required String repeatType,
    required bool remindAll,
    required List<String> assigneeIds,
  }) async {
    await _api.put(
      '/api/appointments/$id',
      body: {
        'title': title,
        'appointmentTime': appointmentTime,
        'repeatType': repeatType,
        'remindAll': remindAll,
        'assigneeIds': assigneeIds,
      },
    );
  }

  Future<void> cancelAppointment(String id) async {
    await _api.delete('/api/appointments/$id');
  }

  /// Danh sách nhắc hẹn của 1 hội thoại (màn "Nhắc hẹn"). Truyền
  /// [conversationId] (nhóm) hoặc [peerId] (DM). DM chưa có hội thoại → rỗng.
  Future<List<Appointment>> listAppointments({
    String? conversationId,
    String? peerId,
  }) async {
    final query = <String>[];
    if (conversationId != null && conversationId.isNotEmpty) {
      query.add('conversationId=${Uri.encodeQueryComponent(conversationId)}');
    }
    if (peerId != null && peerId.isNotEmpty) {
      query.add('peerId=${Uri.encodeQueryComponent(peerId)}');
    }
    final path =
        '/api/appointments${query.isEmpty ? '' : '?${query.join('&')}'}';
    final res = await _api.get(path) as List<dynamic>;
    return res
        .map((e) => Appointment.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
