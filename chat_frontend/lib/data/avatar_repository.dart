import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'models/avatar.dart';
import 'models/profile_cover.dart';

/// Lỗi tải ảnh preset trả về HTTP status khác 2xx — giữ [statusCode] để UI hiển
/// thị thông báo phù hợp.
class AvatarPresetException implements Exception {
  final int statusCode;
  AvatarPresetException(this.statusCode);

  @override
  String toString() => 'AvatarPresetException($statusCode)';
}

/// Feature 015 — Wrapper cho REST endpoints ảnh hồ sơ: avatar (user, nhóm) và
/// ảnh bìa hồ sơ user.
class AvatarRepository {
  final ApiClient _api;
  AvatarRepository(this._api);

  /// Tải bytes của ảnh preset từ [url] ngoài (thư viện icon) để upload lại làm
  /// avatar. Ném [AvatarPresetException] khi server preset trả status khác 2xx.
  Future<Uint8List> fetchPresetBytes(String url) async {
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) {
      throw AvatarPresetException(res.statusCode);
    }
    return res.bodyBytes;
  }

  /// US1 — Upload avatar của user hiện hành.
  ///
  /// [mime] phải là `image/jpeg`, `image/png` hoặc `image/webp`.
  Future<Avatar> uploadUserAvatar({
    required Uint8List bytes,
    required String filename,
  }) async {
    final json = await _api.postMultipart(
      '/api/me/avatar',
      bytes,
      filename: filename,
    );
    return Avatar.fromJson(json as Map<String, dynamic>);
  }

  /// US3 — Xoá avatar của user hiện hành (idempotent).
  Future<void> deleteUserAvatar() async {
    await _api.delete('/api/me/avatar');
  }

  /// Đặt ảnh bìa hồ sơ của user hiện hành. Server tự cắt về 3:1 và lưu JPEG.
  Future<ProfileCover> uploadMyCover({
    required Uint8List bytes,
    required String filename,
  }) async {
    final json = await _api.postMultipart(
      '/api/me/cover',
      bytes,
      filename: filename,
    );
    return ProfileCover.fromJson(json as Map<String, dynamic>);
  }

  /// Gỡ ảnh bìa hồ sơ của user hiện hành (idempotent).
  Future<void> deleteMyCover() async {
    await _api.delete('/api/me/cover');
  }

  /// US2 — Admin upload avatar nhóm.
  Future<Avatar> uploadRoomAvatar({
    required String roomId,
    required Uint8List bytes,
    required String filename,
  }) async {
    final json = await _api.postMultipart(
      '/api/rooms/$roomId/avatar',
      bytes,
      filename: filename,
    );
    return Avatar.fromJson(json as Map<String, dynamic>);
  }

  /// US3 — Admin xoá avatar nhóm (idempotent).
  Future<void> deleteRoomAvatar(String roomId) async {
    await _api.delete('/api/rooms/$roomId/avatar');
  }
}

final avatarRepositoryProvider = Provider<AvatarRepository>((ref) {
  return AvatarRepository(ref.watch(apiClientProvider));
});
