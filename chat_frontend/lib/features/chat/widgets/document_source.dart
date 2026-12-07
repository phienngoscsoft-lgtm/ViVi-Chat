import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/attachment_repository.dart';
import '../../../data/models/attachment.dart';

/// Nơi trình xem nhanh tài liệu (PDF / văn bản / Office) xin link tải mới và
/// tải nội dung văn bản.
///
/// Hai bản: [InAppDocumentSource] chạy trong cửa sổ chính (có token); bản của
/// cửa sổ xem riêng trên desktop không có token nên nhờ cửa sổ chính qua IPC.
abstract interface class DocumentSource {
  /// Link presigned mới của tệp. Ném `ApiException` 403 khi người xem đã mất
  /// quyền (rời hội thoại); lỗi khác thì nơi gọi tự dùng lại link cũ.
  Future<String> freshUrl();

  /// Nội dung văn bản của tệp tại [url] (UTF-8, bỏ qua byte hỏng).
  Future<String> fetchText(String url);
}

/// Nguồn chạy ngay trong cửa sổ chính, qua repository của app.
class InAppDocumentSource implements DocumentSource {
  InAppDocumentSource(this._container, this._attachment);

  factory InAppDocumentSource.of(BuildContext context, Attachment attachment) =>
      InAppDocumentSource(
        ProviderScope.containerOf(context, listen: false),
        attachment,
      );

  final ProviderContainer _container;
  final Attachment _attachment;

  @override
  Future<String> freshUrl() async {
    final id = _attachment.id;
    // Tin cũ trước Feature 016 không có id — link sẵn có là tất cả những gì có.
    if (id == null) return _attachment.url;
    final fresh = await _container
        .read(attachmentRepositoryProvider)
        .refreshUrl(id);
    return fresh.url;
  }

  @override
  Future<String> fetchText(String url) =>
      _container.read(attachmentRepositoryProvider).fetchTextContent(url);
}
