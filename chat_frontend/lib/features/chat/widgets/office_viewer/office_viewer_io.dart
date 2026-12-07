import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/widgets/app_toast.dart';
import '../../../../services/file_downloader.dart';
import 'desktop_office_viewer.dart';
import 'office_embed.dart';
import '../../../../l10n/app_localizations.dart';

/// Feature 020 — Mở tài liệu Office qua Office Online viewer trên nền tảng native.
///
/// - Desktop macOS/Windows: nhúng webview inline toàn màn hình (flutter_inappwebview).
/// - Desktop Linux: mở trình duyệt ngoài (flutter_inappwebview chưa hỗ trợ Linux).
/// - Mobile (iOS/Android): nhúng webview toàn màn hình (webview_flutter).
Future<void> openOfficeDocument(
  BuildContext context, {
  required String publicUrl,
  String? title,
}) async {
  final embedUrl = officeOnlineEmbedUrl(publicUrl);

  if (Platform.isLinux) {
    final ok = await launchUrl(
      Uri.parse(embedUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.documentViewerOpenFailed,
      );
    }
    return;
  }

  final isDesktop = Platform.isMacOS || Platform.isWindows;
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (routeContext) => isDesktop
          ? DesktopOfficeViewer(
              publicUrl: publicUrl,
              title: title,
              onClose: () =>
                  Navigator.of(routeContext, rootNavigator: true).maybePop(),
            )
          : _OfficeWebViewScreen(
              embedUrl: embedUrl,
              downloadUrl: publicUrl,
              title: title,
            ),
    ),
  );
}

class _OfficeWebViewScreen extends StatefulWidget {
  const _OfficeWebViewScreen({
    required this.embedUrl,
    required this.downloadUrl,
    this.title,
  });

  final String embedUrl;

  /// URL file gốc (public) để tải về — khác [embedUrl] (URL của Office viewer).
  final String downloadUrl;
  final String? title;

  @override
  State<_OfficeWebViewScreen> createState() => _OfficeWebViewScreenState();
}

class _OfficeWebViewScreenState extends State<_OfficeWebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  Future<void> _download() => downloadFile(
    widget.downloadUrl,
    filename: widget.title,
    context: context,
  );

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.embedUrl));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2B2B2B),
      body: SafeArea(
        child: Column(
          children: [
            OfficeViewerTopBar(
              title: widget.title ?? AppLocalizations.of(context)!.document,
              // Route được push trên root navigator → đóng cũng phải nhắm root
              // navigator (app dùng ShellRoute nên có navigator lồng nhau).
              onClose: () =>
                  Navigator.of(context, rootNavigator: true).maybePop(),
              onDownload: _download,
            ),
            Expanded(
              child: Stack(
                children: [
                  WebViewWidget(controller: _controller),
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
