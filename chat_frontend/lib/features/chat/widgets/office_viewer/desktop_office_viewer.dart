import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../services/file_downloader.dart';
import 'office_embed.dart';

/// Feature 020 — Xem tài liệu Office trên desktop macOS/Windows: nhúng Office
/// Online viewer bằng flutter_inappwebview.
///
/// Hiện ở hai nơi: màn phủ trong app, và cửa sổ xem riêng (Feature 038) — nên
/// nút đóng là [onClose] do nơi mở quyết định.
class DesktopOfficeViewer extends StatefulWidget {
  const DesktopOfficeViewer({
    super.key,
    required this.publicUrl,
    required this.onClose,
    this.title,
  });

  /// URL công khai của tệp gốc: viewer của Microsoft tải tệp từ đây, và nút
  /// "Tải về máy" cũng tải từ đây.
  final String publicUrl;
  final VoidCallback onClose;
  final String? title;

  @override
  State<DesktopOfficeViewer> createState() => _DesktopOfficeViewerState();
}

class _DesktopOfficeViewerState extends State<DesktopOfficeViewer> {
  bool _loading = true;

  Future<void> _download() =>
      downloadFile(widget.publicUrl, filename: widget.title, context: context);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2B2B2B),
      body: SafeArea(
        child: Column(
          children: [
            OfficeViewerTopBar(
              title: widget.title ?? AppLocalizations.of(context)!.document,
              onClose: widget.onClose,
              onDownload: _download,
            ),
            Expanded(
              child: Stack(
                children: [
                  InAppWebView(
                    initialUrlRequest: URLRequest(
                      url: WebUri(officeOnlineEmbedUrl(widget.publicUrl)),
                    ),
                    onLoadStop: (controller, url) {
                      if (mounted) setState(() => _loading = false);
                    },
                  ),
                  if (_loading)
                    const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thanh trên của trình xem Office: đóng, tên tệp, tải về máy.
class OfficeViewerTopBar extends StatelessWidget {
  const OfficeViewerTopBar({
    super.key,
    required this.title,
    required this.onClose,
    required this.onDownload,
  });

  final String title;
  final VoidCallback onClose;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      color: Colors.black,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: AppLocalizations.of(context)!.close,
            icon: const Icon(Icons.close, color: Colors.white),
            onPressed: onClose,
          ),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: onDownload,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(AppLocalizations.of(context)!.downloadToDevice),
            style: TextButton.styleFrom(foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }
}
