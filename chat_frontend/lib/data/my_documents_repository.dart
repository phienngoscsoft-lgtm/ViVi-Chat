import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/attachment.dart';
import 'models/contact_ref.dart';
import 'models/location_ref.dart';
import 'models/message.dart';
import 'models/my_documents_storage.dart';

final myDocumentsRepositoryProvider = Provider<MyDocumentsRepository>((ref) {
  return MyDocumentsRepository(ref.watch(apiClientProvider));
});

/// Feature 030 — Kho cá nhân "My Documents".
///
/// Kho là hội thoại đặc biệt của riêng người đang đăng nhập; server suy ra nó
/// từ JWT nên không endpoint nào ở đây nhận userId — không có cách nào chạm vào
/// kho của người khác, kể cả do lỗi lập trình phía client.
class MyDocumentsRepository {
  final ApiClient _api;
  MyDocumentsRepository(this._api);

  static const String _basePath = '/api/me/documents';

  /// Lấy kho, server tạo ngay trong lần gọi đầu tiên. Gọi lại luôn trả cùng id.
  Future<String> fetchStoreId() async {
    final res = await _api.get(_basePath) as Map<String, dynamic>;
    return res['conversationId'] as String;
  }

  /// Gửi nội dung thẳng vào kho. Không sinh thông báo đẩy cho chính mình.
  ///
  /// Nhận cùng bộ tham số với gửi tin nhóm, trừ nhắc tên: trong kho không có ai
  /// khác để nhắc.
  Future<ChatMessage> sendMessage(
    String text, {
    String? clientId,
    String? replyToMessageId,
    Attachment? attachment,
    String? stickerId,
    ContactRef? contact,
    LocationRef? location,
    MessageTextFormat? format,
  }) async {
    final res =
        await _api.post(
              '$_basePath/messages',
              body: {
                'text': text,
                'clientMessageId': clientId,
                'replyToMessageId': replyToMessageId,
                if (attachment != null) 'attachment': attachment.toSendRef(),
                'stickerId': ?stickerId,
                if (contact != null) 'contact': contact.toJson(),
                if (location != null) 'location': location.toJson(),
                // Feature 040 — định dạng chữ (kể cả chú thích tệp).
                'format': ?format?.toJson(),
              },
            )
            as Map<String, dynamic>;
    return ChatMessage.fromJson(res);
  }

  /// Lịch sử kho — nguồn của tab "Tất cả". [before] là con trỏ trang.
  Future<List<ChatMessage>> fetchHistory({
    String? before,
    String? until,
    int? limit,
  }) async {
    final query = <String>[
      if (before != null) 'before=$before',
      if (until != null) 'until=$until',
      if (limit != null) 'limit=$limit',
    ];
    final path = query.isEmpty
        ? '$_basePath/messages'
        : '$_basePath/messages?${query.join('&')}';
    final res = await _api.get(path) as List<dynamic>;
    return res
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Lưu tin nhắn từ hội thoại bất kỳ vào kho.
  ///
  /// [clientBatchId] giữ idempotency khi retry mạng: gửi lại cùng giá trị thì
  /// server trả kết quả cũ thay vì tạo bản sao thứ hai. Người dùng chủ ý lưu
  /// lại cùng một tin thì gọi lại với id mới — caller sinh id, không phải đây.
  Future<int> save({
    required List<String> messageIds,
    required String clientBatchId,
  }) async {
    final res =
        await _api.post(
              '$_basePath/saves',
              body: {'messageIds': messageIds, 'clientBatchId': clientBatchId},
            )
            as Map<String, dynamic>;
    return (res['created'] as List<dynamic>).length;
  }

  // --- Feature 031 — dung lượng, dọn dẹp, lưu tạm ---

  /// Mức đã dùng, hạn mức và phân rã theo loại nội dung.
  Future<MyDocumentsStorage> fetchStorage() async {
    final res = await _api.get('$_basePath/storage') as Map<String, dynamic>;
    return MyDocumentsStorage.fromJson(res);
  }

  /// Một trang màn dọn dẹp. [sort] là `size_desc` (mặc định) hoặc `newest`.
  Future<CleanupItemPage> fetchCleanupItems({
    String? sort,
    String? kind,
    String? storageClass,
    int? limit,
    String? cursor,
  }) async {
    final query = <String>[
      if (sort != null) 'sort=$sort',
      if (kind != null) 'kind=$kind',
      if (storageClass != null) 'storageClass=$storageClass',
      if (limit != null) 'limit=$limit',
      if (cursor != null) 'cursor=${Uri.encodeQueryComponent(cursor)}',
    ];
    final path = query.isEmpty
        ? '$_basePath/items'
        : '$_basePath/items?${query.join('&')}';
    final res = await _api.get(path) as Map<String, dynamic>;
    return CleanupItemPage.fromJson(res);
  }

  /// Xoá thật nhiều mục một lượt. Id đã xoá trước đó được bỏ qua, không lỗi.
  Future<DeleteItemsResult> deleteItems(List<String> messageIds) async {
    final res =
        await _api.post(
              '$_basePath/items/delete',
              body: {'messageIds': messageIds},
            )
            as Map<String, dynamic>;
    return DeleteItemsResult.fromJson(res);
  }

  /// Giữ dài hạn một mục đang lưu tạm. Ném lỗi `QUOTA_EXCEEDED` khi hết chỗ.
  Future<void> keepItem(String messageId) async {
    await _api.post('$_basePath/items/$messageId/keep');
  }
}
