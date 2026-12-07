import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

final typingRepositoryProvider = Provider<TypingRepository>((ref) {
  return TypingRepository(ref.watch(apiClientProvider));
});

/// Feature 004 — Phát tín hiệu typing tới peer trong DM 1-1.
///
/// Endpoint luôn trả 204; lỗi mạng/auth được nuốt để tránh crash UX khi user
/// đang gõ (UI typing không có "error state"). Caller chịu trách nhiệm debounce.
class TypingRepository {
  static const _logName = 'typing';

  final ApiClient _api;

  TypingRepository(this._api);

  Future<void> sendTyping(String peerId) async {
    try {
      await _api.post('/api/chat/dm/$peerId/typing');
    } catch (e) {
      // Typing là cosmetic — không cần raise lỗi lên UI.
      developer.log('sendTyping failed peer=$peerId err=$e', name: _logName);
    }
  }

  /// Feature 014 — Phát tín hiệu typing trong nhóm. Endpoint luôn trả 204;
  /// lỗi mạng/auth được nuốt như bản DM (UI typing không có "error state").
  Future<void> sendTypingRoom(String roomId) async {
    try {
      await _api.post('/api/rooms/$roomId/typing');
    } catch (e) {
      developer.log(
        'sendTypingRoom failed room=$roomId err=$e',
        name: _logName,
      );
    }
  }
}
