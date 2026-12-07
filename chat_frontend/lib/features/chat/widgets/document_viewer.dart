import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/api_client.dart';
import '../../../data/models/attachment.dart';
import '../../../services/file_downloader.dart';
import '../../../l10n/app_localizations.dart';
import 'document_source.dart';

/// Feature 019 — Màn xem nhanh tài liệu PDF ngay trong app. Chạm một PDF trong
/// khung chat → mở màn này thay vì tải về máy. Người dùng cuộn/zoom xem trước;
/// chỉ khi cần mới bấm "Tải về máy" để lưu xuống bộ nhớ.
///
/// Link trong payload là presigned GET ngắn hạn (Feature 016) → refresh trước
/// khi render. Refresh trả 403 nghĩa là đã mất quyền truy cập (rời hội thoại).
///
/// Cùng widget này hiện trong cửa sổ xem riêng trên desktop (Feature 038) —
/// vì vậy không đọc Riverpod: link đi qua [source], nút đóng gọi [onClose].
class DocumentViewer extends StatefulWidget {
  const DocumentViewer({
    super.key,
    required this.attachment,
    required this.source,
    required this.onClose,
  });

  final Attachment attachment;
  final DocumentSource source;
  final VoidCallback onClose;

  /// Mở màn xem nhanh PDF phủ trong app. Trả về khi người dùng đóng lại.
  static Future<void> open(BuildContext context, Attachment attachment) {
    final source = InAppDocumentSource.of(context, attachment);
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (routeContext) => DocumentViewer(
          attachment: attachment,
          source: source,
          onClose: () => Navigator.of(routeContext).maybePop(),
        ),
      ),
    );
  }

  @override
  State<DocumentViewer> createState() => _DocumentViewerState();
}

enum _Status { loading, ready, forbidden }

class _DocumentViewerState extends State<DocumentViewer> {
  _Status _status = _Status.loading;

  /// URL dùng để render — bắt đầu bằng link payload, thay bằng link tươi sau refresh.
  late String _url = widget.attachment.url;

  /// Đổi mỗi lần "Thử lại" để buộc [PdfViewer] tạo lại từ đầu.
  int _reloadToken = 0;

  @override
  void initState() {
    super.initState();
    _refreshLink();
  }

  /// Xin link presigned mới trước khi render. Mất quyền (403) → forbidden;
  /// lỗi mạng khác → vẫn thử render bằng link cũ (errorBanner sẽ bắt nếu hỏng).
  Future<void> _refreshLink() async {
    setState(() => _status = _Status.loading);
    try {
      final fresh = await widget.source.freshUrl();
      if (!mounted) return;
      setState(() {
        _url = fresh;
        _status = _Status.ready;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(
        () => _status = e.status == 403 ? _Status.forbidden : _Status.ready,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = _Status.ready);
    }
  }

  void _retry() {
    setState(() => _reloadToken++);
    _refreshLink();
  }

  Future<void> _download() async {
    await downloadFile(
      _url,
      filename: widget.attachment.name,
      context: context,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2B2B2B),
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title:
                  widget.attachment.name ??
                  AppLocalizations.of(context)!.document,
              onClose: widget.onClose,
              onDownload: _download,
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_status) {
      case _Status.loading:
        return const Center(
          child: CircularProgressIndicator(color: Colors.white),
        );
      case _Status.forbidden:
        return _MessageView(
          icon: Icons.lock_outline,
          message: AppLocalizations.of(context)!.documentNoPermission,
        );
      case _Status.ready:
        return PdfViewer.uri(
          Uri.parse(_url),
          key: ValueKey(_reloadToken),
          params: PdfViewerParams(
            backgroundColor: const Color(0xFF2B2B2B),
            loadingBannerBuilder: (_, _, _) => const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
            // Render/mạng lỗi (file hỏng, link hết hạn, nền tảng không hỗ trợ)
            // → cho phép Thử lại hoặc Tải về máy (FR-008/FR-011).
            errorBannerBuilder: (_, _, _, _) => _MessageView(
              icon: Icons.picture_as_pdf_outlined,
              message: AppLocalizations.of(context)!.documentPreviewFailed,
              onRetry: _retry,
              onDownload: _download,
            ),
          ),
        );
    }
  }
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

/// View trạng thái (mất quyền / lỗi) với thông điệp và hành động tùy chọn.
class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.icon,
    required this.message,
    this.onRetry,
    this.onDownload,
  });

  final IconData icon;
  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white54, size: 56),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
            if (onRetry != null || onDownload != null) ...[
              const SizedBox(height: 20),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onRetry != null)
                    OutlinedButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(AppLocalizations.of(context)!.retry),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                      ),
                    ),
                  if (onRetry != null && onDownload != null)
                    const SizedBox(width: 12),
                  if (onDownload != null)
                    FilledButton.icon(
                      onPressed: onDownload,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text(
                        AppLocalizations.of(context)!.downloadToDevice,
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brandBlue,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
