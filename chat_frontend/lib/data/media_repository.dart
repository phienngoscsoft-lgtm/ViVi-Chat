import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import '../services/local_cache_service.dart';
import 'models/shared_item.dart';

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  return MediaRepository(
    ref.watch(apiClientProvider),
    ref.watch(localCacheServiceProvider),
  );
});

/// Kho phương tiện chia sẻ trong một hội thoại: ảnh/video, file, link, voice —
/// dùng cho panel "Kho lưu trữ". Offline-first cho trang đầu mỗi loại.
class MediaRepository {
  final ApiClient _api;
  final LocalCacheService _localDb;
  MediaRepository(this._api, this._localDb);

  Future<Page<MediaItem>> getCachedConversationMedia(
    String conversationId,
  ) async {
    final items = await _localDb.getConversationMedia(conversationId);
    final filtered = items.where((m) => !m.isGif).toList();
    return Page<MediaItem>(items: filtered, nextBefore: null);
  }

  Future<Page<FileItem>> getCachedConversationFiles(
    String conversationId,
  ) async {
    final items = await _localDb.getConversationFiles(conversationId);
    return Page<FileItem>(items: items, nextBefore: null);
  }

  Future<Page<LinkItem>> getCachedConversationLinks(
    String conversationId,
  ) async {
    final items = await _localDb.getConversationLinks(conversationId);
    return Page<LinkItem>(items: items, nextBefore: null);
  }

  List<MediaItem> getCachedConversationMediaSync(String conversationId) =>
      _localDb
          .getConversationMediaSync(conversationId)
          .where((m) => !m.isGif)
          .toList();

  List<FileItem> getCachedConversationFilesSync(String conversationId) =>
      _localDb.getConversationFilesSync(conversationId);

  List<LinkItem> getCachedConversationLinksSync(String conversationId) =>
      _localDb.getConversationLinksSync(conversationId);

  /// Liệt kê ảnh / video gần nhất. [type] = "image" | "video" | "both" (default).
  Future<Page<MediaItem>> listConversationMedia(
    String conversationId, {
    String type = 'both',
    int limit = 8,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    final qs = <String, String>{
      'type': type,
      'limit': '$limit',
      if (before != null) 'before': before.toUtc().toIso8601String(),
      if (senderId != null && senderId.isNotEmpty) 'senderId': senderId,
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
    };
    final path = '/api/conversations/$conversationId/media?${encodeQuery(qs)}';
    final res = await _api.get(path) as Map<String, dynamic>;
    final page = Page<MediaItem>.fromJson(res, MediaItem.fromJson);
    if (before == null &&
        senderId == null &&
        from == null &&
        to == null &&
        limit == 8 &&
        type == 'both') {
      await _localDb.saveConversationMedia(conversationId, page.items);
    }
    return page;
  }

  /// Liệt kê file gần nhất.
  ///
  /// [fileType] là một giá trị của `FileTypeFilter` (DOCUMENT, SPREADSHEET…);
  /// lọc chạy ở server để phân trang vẫn đúng khi hội thoại có nhiều tệp.
  Future<Page<FileItem>> listConversationFiles(
    String conversationId, {
    int limit = 5,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
    String? fileType,
  }) async {
    final qs = <String, String>{
      'limit': '$limit',
      if (before != null) 'before': before.toUtc().toIso8601String(),
      if (senderId != null && senderId.isNotEmpty) 'senderId': senderId,
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
      if (fileType != null && fileType.isNotEmpty) 'fileType': fileType,
    };
    final path = '/api/conversations/$conversationId/files?${encodeQuery(qs)}';
    final res = await _api.get(path) as Map<String, dynamic>;
    final page = Page<FileItem>.fromJson(res, FileItem.fromJson);
    // Chỉ cache trang đầu KHÔNG lọc: cache một kết quả đã lọc rồi trả nó cho
    // lần mở sau (không lọc) thì danh sách thiếu tệp mà không có dấu hiệu gì.
    if (before == null &&
        senderId == null &&
        from == null &&
        to == null &&
        fileType == null &&
        limit == 5) {
      await _localDb.saveConversationFiles(conversationId, page.items);
    }
    return page;
  }

  /// Feature 030 — Liệt kê tin văn bản thuần (tab "Văn bản").
  ///
  /// Không cache cục bộ như media/files: nội dung chữ nhẹ, tải lại rẻ hơn là
  /// giữ thêm một bản sao phải đồng bộ.
  Future<Page<TextItem>> listConversationTexts(
    String conversationId, {
    int limit = 20,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    final qs = <String, String>{
      'limit': '$limit',
      if (before != null) 'before': before.toUtc().toIso8601String(),
      if (senderId != null && senderId.isNotEmpty) 'senderId': senderId,
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
    };
    final path = '/api/conversations/$conversationId/texts?${encodeQuery(qs)}';
    final res = await _api.get(path) as Map<String, dynamic>;
    return Page<TextItem>.fromJson(res, TextItem.fromJson);
  }

  /// Liệt kê link gần nhất.
  Future<Page<LinkItem>> listConversationLinks(
    String conversationId, {
    int limit = 5,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    final qs = <String, String>{
      'limit': '$limit',
      if (before != null) 'before': before.toUtc().toIso8601String(),
      if (senderId != null && senderId.isNotEmpty) 'senderId': senderId,
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
    };
    final path = '/api/conversations/$conversationId/links?${encodeQuery(qs)}';
    final res = await _api.get(path) as Map<String, dynamic>;
    final page = Page<LinkItem>.fromJson(res, LinkItem.fromJson);
    if (before == null &&
        senderId == null &&
        from == null &&
        to == null &&
        limit == 5) {
      await _localDb.saveConversationLinks(conversationId, page.items);
    }
    return page;
  }

  Future<Page<VoiceItem>> listConversationVoices(
    String conversationId, {
    int limit = 10,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    final qs = <String, String>{
      'limit': '$limit',
      if (before != null) 'before': before.toUtc().toIso8601String(),
      if (senderId != null && senderId.isNotEmpty) 'senderId': senderId,
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
    };
    final path = '/api/conversations/$conversationId/voices?${encodeQuery(qs)}';
    final res = await _api.get(path) as Map<String, dynamic>;
    return Page<VoiceItem>.fromJson(res, VoiceItem.fromJson);
  }
}
