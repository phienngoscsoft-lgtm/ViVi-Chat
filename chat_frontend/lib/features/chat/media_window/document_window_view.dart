import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/models/attachment.dart';
import '../widgets/document_source.dart';
import '../widgets/document_viewer.dart';
import '../widgets/office_viewer/desktop_office_viewer.dart';
import '../widgets/text_viewer.dart';

/// Tài liệu trong cửa sổ xem riêng: chọn đúng trình xem theo loại tệp — cùng
/// các trình xem mà màn phủ trong app dùng.
///
/// Esc đóng cửa sổ, như trình xem ảnh.
class DocumentWindowView extends StatelessWidget {
  const DocumentWindowView({
    super.key,
    required this.attachment,
    required this.source,
    required this.onClose,
  });

  final Attachment attachment;
  final DocumentSource source;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: Focus(autofocus: true, child: _viewerFor(attachment)),
    );
  }

  Widget _viewerFor(Attachment attachment) {
    switch (attachment.previewKind) {
      case PreviewKind.office:
        // `url` là link công khai vừa xin lúc mở — viewer của Microsoft tải
        // tệp từ đó.
        return DesktopOfficeViewer(
          publicUrl: attachment.url,
          title: attachment.name,
          onClose: onClose,
        );
      case PreviewKind.text:
        return TextViewer(
          attachment: attachment,
          source: source,
          onClose: onClose,
        );
      case PreviewKind.pdf:
      case PreviewKind.image:
      case PreviewKind.video:
      case PreviewKind.downloadOnly:
        // Cửa sổ chính chỉ gửi sang PDF / văn bản / Office (xem
        // `openDocumentViewer`); loại khác không tới được đây.
        return DocumentViewer(
          attachment: attachment,
          source: source,
          onClose: onClose,
        );
    }
  }
}
