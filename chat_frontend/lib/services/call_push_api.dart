import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/env.dart';
import 'auth_storage.dart';

/// Feature 018 — REST client tối giản cho luồng push cuộc gọi, dùng được từ
/// FCM background isolate (KHÔNG có ProviderScope nên không đi qua
/// `data/api_client.dart`). JWT đọc trực tiếp từ secure storage.
class CallPushApi {
  static const Duration _timeout = Duration(seconds: 2);

  final AuthStorage _authStorage;
  final http.Client _client;

  CallPushApi({AuthStorage? authStorage, http.Client? client})
    : _authStorage = authStorage ?? AuthStorage(),
      _client = client ?? http.Client();

  /// Trạng thái cuộc gọi (`ringing`/`active`/`ended`) — guard chống chuông ma
  /// (FR-003). Trả null khi không xác minh được (mất mạng, 4xx, phiên hết
  /// hạn): caller quyết định fallback, KHÔNG coi là "đã kết thúc".
  Future<String?> getCallStatus(String callId) async {
    try {
      final response = await _authorizedRequest(
        (headers) => _client
            .get(_uri('/api/calls/$callId'), headers: headers)
            .timeout(_timeout),
      );
      if (response == null || response.statusCode != 200) {
        return null;
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return body['status'] as String?;
    } catch (e) {
      debugPrint('CallPushApi: không xác minh được trạng thái call: $e');
      return null;
    }
  }

  /// Từ chối cuộc gọi từ nút Từ chối trên UI native (FR-005). Best-effort:
  /// lỗi mạng chỉ log — UI local vẫn đóng, server tự chốt missed theo timeout.
  Future<void> decline(String callId) async {
    try {
      await _authorizedRequest(
        (headers) => _client
            .post(_uri('/api/calls/$callId/decline'), headers: headers)
            .timeout(_timeout),
      );
    } catch (e) {
      debugPrint('CallPushApi: decline thất bại (server sẽ tự timeout): $e');
    }
  }

  Future<http.Response?> _authorizedRequest(
    Future<http.Response> Function(Map<String, String> headers) send,
  ) async {
    // Trần chờ bắt buộc: secure storage đọc qua platform channel có thể TREO
    // khi main isolate còn sống cùng tiến trình (app chạy nền sau một cuộc
    // gọi). Nếu await này treo, Future của background handler không bao giờ
    // hoàn tất → hàng đợi push nền phía native kẹt vĩnh viễn (mọi push sau —
    // kể cả call_invite kế tiếp — im lặng cho tới khi app bị tắt hẳn).
    final token = await _authStorage.readToken().timeout(_timeout);
    if (token == null) {
      debugPrint('CallPushApi: chưa đăng nhập — bỏ qua request');
      return null;
    }
    return send({'Authorization': 'Bearer $token'});
  }

  Uri _uri(String path) => Uri.parse('${Env.apiBaseUrl}$path');
}
