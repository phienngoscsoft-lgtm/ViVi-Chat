import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/attachment.dart';
import 'models/gif_item.dart';

/// Tab GIF — duyệt, tìm và chọn GIF từ kho ngoài.
///
/// Client không bao giờ nói chuyện thẳng với nhà cung cấp GIF: khoá API nằm ở
/// backend, và GIF đã chọn cũng do backend tải về kho lưu trữ của hệ thống rồi
/// trả về [Attachment] — từ đó gửi đi như một tin nhắn ảnh bình thường.
class GifRepository {
  final ApiClient _api;
  GifRepository(this._api);

  /// Cache kết quả "chưa cấu hình" trong phiên: tab GIF hỏi mỗi lần mở, mà câu
  /// trả lời chỉ đổi khi triển khai lại backend.
  bool? _enabled;

  Future<bool> isEnabled() async {
    if (_enabled != null) return _enabled!;
    try {
      final res = await _api.get('/api/gifs/config') as Map<String, dynamic>;
      _enabled = (res['enabled'] as bool?) ?? false;
    } on ApiException {
      _enabled = false;
    }
    return _enabled!;
  }

  Future<GifPage> trending({int page = 1}) async {
    final res =
        await _api.get('/api/gifs/trending?${encodeQuery({'page': '$page'})}')
            as Map<String, dynamic>;
    return GifPage.fromJson(res);
  }

  Future<GifPage> search(String query, {int page = 1}) async {
    final res =
        await _api.get(
              '/api/gifs/search?${encodeQuery({'q': query, 'page': '$page'})}',
            )
            as Map<String, dynamic>;
    return GifPage.fromJson(res);
  }

  /// Tải GIF về kho lưu trữ của hệ thống, trả attachment để gắn vào tin nhắn.
  Future<Attachment> importGif(String slug) async {
    final res =
        await _api.post('/api/gifs/${Uri.encodeComponent(slug)}/import')
            as Map<String, dynamic>;
    return Attachment.fromJson(res);
  }
}

final gifRepositoryProvider = Provider<GifRepository>((ref) {
  return GifRepository(ref.watch(apiClientProvider));
});
