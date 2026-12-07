import 'package:desktop_multi_window/desktop_multi_window.dart';

import '../../../data/api_client.dart';
import '../../../data/attachment_repository.dart';
import '../../../core/l10n/current_l10n.dart';
import '../widgets/document_source.dart';
import 'media_viewer_session.dart';
import 'media_window_protocol.dart';
import 'remote_media_viewer_actions.dart';

/// Nguồn tài liệu của cửa sổ xem riêng: không có token, nên nhờ cửa sổ chính
/// xin link presigned mới qua IPC. Nội dung văn bản tải thẳng từ link đó —
/// link presigned không cần token.
class RemoteDocumentSource implements DocumentSource {
  RemoteDocumentSource({
    required DocumentViewerSession session,
    required MediaWindowCall call,
  }) : _session = session,
       _call = call;

  final DocumentViewerSession _session;
  final MediaWindowCall _call;

  @override
  Future<String> freshUrl() async {
    try {
      final fresh = await _call(MediaWindowMethod.freshUrl, {
        MediaWindowArg.sessionId: _session.sessionId,
      });
      return fresh as String? ?? _session.attachment.url;
    } on WindowChannelException catch (e) {
      if (e.code == MediaWindowError.accessDenied) {
        throw ApiException(403, e.code, currentL10n().documentNoPermission);
      }
      // Cửa sổ chính không xin được link mới — thử bằng link lúc mở, như
      // trình xem tài liệu trong app khi refresh hỏng.
      return _session.attachment.url;
    }
  }

  @override
  Future<String> fetchText(String url) => fetchPresignedText(url);
}
