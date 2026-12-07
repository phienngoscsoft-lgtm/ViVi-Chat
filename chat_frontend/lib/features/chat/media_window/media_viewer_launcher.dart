import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/diag_log.dart';
import '../../../data/models/attachment.dart';
import '../widgets/document_viewer.dart';
import '../widgets/media_viewer.dart';
import '../widgets/office_viewer/office_viewer.dart';
import '../widgets/text_viewer.dart';
import 'media_viewer_open_request.dart';
import 'media_viewer_window_host.dart';

/// Mở trình xem ảnh theo cách hợp với nền tảng.
///
/// Desktop: cửa sổ ảnh riêng (giống Zalo PC — bấm X góc cửa sổ là tắt ảnh,
/// không đụng cửa sổ chat). Web/mobile, hoặc khi cửa sổ riêng không mở được:
/// lớp phủ trong app như trước (FR-011, FR-012).
Future<void> openMediaViewer(
  BuildContext context,
  MediaViewerOpenRequest request,
) async {
  if (supportsMediaViewerWindow) {
    final opened = await _openInViewerWindow(
      context,
      (host) => host.open(request),
    );
    if (opened || !context.mounted) return;
  }
  await MediaViewer.openGallery(
    context,
    items: request.items,
    initialIndex: request.initialIndex,
    headerTitle: request.headerTitle,
    reactions: request.reactions,
    loadPage: request.loadPage,
    onViewOriginalMessage: request.onViewOriginalMessage,
  );
}

/// Mở xem nhanh tài liệu (PDF / văn bản / Office) theo cách hợp với nền tảng.
///
/// Desktop: cùng cửa sổ riêng với ảnh — vì cùng lý do, nút X góc cửa sổ phải
/// chỉ tắt tài liệu. Web/mobile, Office trên Linux, hoặc khi cửa sổ riêng
/// không mở được: màn phủ trong app như trước.
///
/// Office: [attachment] phải mang link công khai còn hạn — viewer của
/// Microsoft tải tệp từ đó.
Future<void> openDocumentViewer(
  BuildContext context,
  Attachment attachment,
) async {
  if (_documentOpensInViewerWindow(attachment)) {
    final opened = await _openInViewerWindow(
      context,
      (host) => host.openDocument(attachment),
    );
    if (opened || !context.mounted) return;
  }
  switch (attachment.previewKind) {
    case PreviewKind.office:
      await openOfficeDocument(
        context,
        publicUrl: attachment.url,
        title: attachment.name,
      );
    case PreviewKind.text:
      await TextViewer.open(context, attachment);
    case PreviewKind.pdf:
    case PreviewKind.image:
    case PreviewKind.video:
    case PreviewKind.downloadOnly:
      await DocumentViewer.open(context, attachment);
  }
}

bool _documentOpensInViewerWindow(Attachment attachment) {
  if (!supportsMediaViewerWindow) return false;
  return switch (attachment.previewKind) {
    PreviewKind.pdf || PreviewKind.text => true,
    // flutter_inappwebview chưa có bản Linux — Office ở đó mở trình duyệt.
    PreviewKind.office => defaultTargetPlatform != TargetPlatform.linux,
    _ => false,
  };
}

/// `false` khi cửa sổ riêng không mở được — nơi gọi rơi về lớp phủ.
Future<bool> _openInViewerWindow(
  BuildContext context,
  Future<void> Function(MediaViewerWindowHost host) show,
) async {
  final host = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(mediaViewerWindowHostProvider);
  try {
    await show(host);
    return true;
  } catch (e) {
    DiagLog.log('[MEDIA-WINDOW] rơi về trình xem trong app: $e');
    return false;
  }
}
