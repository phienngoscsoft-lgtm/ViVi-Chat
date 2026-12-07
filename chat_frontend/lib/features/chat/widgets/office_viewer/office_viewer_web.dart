// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

import '../../../../services/file_downloader.dart';
import 'office_embed.dart';
import '../../../../l10n/app_localizations.dart';

/// Đếm tăng dần để mỗi lần mở có một viewType iframe riêng (registerViewFactory
/// không cho đăng ký trùng viewType).
int _iframeSeq = 0;

/// Feature 020 (web) — Nhúng Office Online viewer bằng iframe toàn màn hình.
Future<void> openOfficeDocument(
  BuildContext context, {
  required String publicUrl,
  String? title,
}) async {
  final embedUrl = officeOnlineEmbedUrl(publicUrl);
  final viewType = 'office-online-iframe-${_iframeSeq++}';

  // ignore: undefined_prefixed_name
  ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
    final iframe = html.IFrameElement()
      ..src = embedUrl
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%';
    return iframe;
  });

  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      // Dùng context CỦA route (dialogContext), không phải context của caller.
      // Route được push trên root navigator; caller lại nằm trong ShellRoute nên
      // Navigator.of(callerContext) trỏ nhầm shell navigator → nút Đóng vô hiệu.
      builder: (dialogContext) => Scaffold(
        backgroundColor: const Color(0xFF2B2B2B),
        body: SafeArea(
          child: Column(
            children: [
              _TopBar(
                title: title ?? AppLocalizations.of(context)!.document,
                onClose: () => Navigator.of(dialogContext).maybePop(),
                onDownload: () => downloadFile(
                  publicUrl,
                  filename: title,
                  context: dialogContext,
                ),
              ),
              Expanded(child: HtmlElementView(viewType: viewType)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({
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
