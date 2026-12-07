import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/personal_sticker_collection.dart';

/// Feature 039 — API "Sticker của tôi" (contracts/personal-stickers-api.yaml).
///
/// Không cache: bộ sưu tập phải khớp giữa các máy của cùng người dùng (FR-004),
/// nên mỗi lần mở bảng chọn đều hỏi lại máy chủ — state giữ ở
/// `personalStickerCollectionProvider`.
class PersonalStickerRepository {
  static const String _basePath = '/api/stickers/mine';

  final ApiClient _api;

  PersonalStickerRepository(this._api);

  Future<PersonalStickerCollection> listMine() async {
    final res = await _api.get(_basePath) as Map<String, dynamic>;
    return PersonalStickerCollection.fromJson(res);
  }

  /// Tải ảnh đã cắt + thu nhỏ lên. Máy chủ nhận diện định dạng theo nội dung,
  /// [fileName] chỉ để log phía máy chủ dễ đọc.
  Future<PersonalStickerSaveResult> create(
    Uint8List bytes, {
    required String fileName,
  }) async {
    final res =
        await _api.postMultipart(_basePath, bytes, filename: fileName)
            as Map<String, dynamic>;
    return PersonalStickerSaveResult.fromJson(res);
  }

  /// "Lưu thành sticker" từ một tin sticker cá nhân của người khác.
  Future<PersonalStickerSaveResult> saveFromMessage(String messageId) async {
    final res =
        await _api.post(
              '$_basePath/from-message',
              body: {'messageId': messageId},
            )
            as Map<String, dynamic>;
    return PersonalStickerSaveResult.fromJson(res);
  }

  Future<void> delete(String stickerId) =>
      _api.delete('$_basePath/${Uri.encodeComponent(stickerId)}');
}

final personalStickerRepositoryProvider = Provider<PersonalStickerRepository>(
  (ref) => PersonalStickerRepository(ref.watch(apiClientProvider)),
);
