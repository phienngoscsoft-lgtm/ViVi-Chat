import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/api_client.dart';
import '../../../data/models/attachment.dart';
import '../../../services/file_downloader.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'document_source.dart';

/// Feature 021 — Màn xem nhanh văn bản thuần (txt/md/json/csv/log/xml/yaml...)
/// ngay trong app. Chạm một tệp văn bản trong khung chat → tải nội dung về rồi
/// hiển thị thay vì phải tải file xuống mở bằng app ngoài.
///
/// Cách hiển thị theo loại (xem [resolveTextViewKind]):
/// - JSON → tô thụt lề cho dễ đọc (fallback về thô nếu parse lỗi).
/// - CSV/TSV → render dạng bảng có hàng tiêu đề.
/// - Còn lại → văn bản monospace, chọn/sao chép được.
///
/// Link trong payload là presigned GET ngắn hạn (Feature 016) → refresh trước
/// khi tải nội dung. 403 nghĩa là đã mất quyền truy cập (rời hội thoại).
///
/// Cùng widget này hiện trong cửa sổ xem riêng trên desktop (Feature 038) —
/// vì vậy không đọc Riverpod: link + nội dung đi qua [source], nút đóng gọi
/// [onClose].
class TextViewer extends StatefulWidget {
  const TextViewer({
    super.key,
    required this.attachment,
    required this.source,
    required this.onClose,
  });

  final Attachment attachment;
  final DocumentSource source;
  final VoidCallback onClose;

  /// Mở màn xem nhanh văn bản phủ trong app. Trả về khi người dùng đóng lại.
  static Future<void> open(BuildContext context, Attachment attachment) {
    final source = InAppDocumentSource.of(context, attachment);
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (routeContext) => TextViewer(
          attachment: attachment,
          source: source,
          onClose: () => Navigator.of(routeContext).maybePop(),
        ),
      ),
    );
  }

  @override
  State<TextViewer> createState() => _TextViewerState();
}

/// Cách hiển thị nội dung văn bản trong [TextViewer].
enum TextViewKind { plain, json, csv }

/// Suy ra cách hiển thị từ đuôi file (ưu tiên) rồi tới mime. Đuôi đáng tin hơn
/// vì server có thể ghi mime chung chung (text/plain) cho cả .json/.csv.
TextViewKind resolveTextViewKind(Attachment attachment) {
  final name = attachment.name ?? '';
  final dot = name.lastIndexOf('.');
  final ext = (dot < 0 || dot == name.length - 1)
      ? ''
      : name.substring(dot + 1).toLowerCase();
  final mime = attachment.mime.toLowerCase();

  if (ext == 'json' || mime == 'application/json') return TextViewKind.json;
  if (ext == 'csv' || ext == 'tsv' || mime == 'text/csv') {
    return TextViewKind.csv;
  }
  return TextViewKind.plain;
}

/// Tô thụt lề JSON cho dễ đọc; parse lỗi (JSON hỏng) → trả nguyên văn bản thô
/// để người dùng vẫn đọc được thay vì thấy màn lỗi.
String prettyJsonOrRaw(String raw) {
  try {
    return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw));
  } catch (_) {
    return raw;
  }
}

/// Parse văn bản CSV/TSV thô thành lưới ô. Hỗ trợ trường bọc dấu `"`, dấu `"`
/// escape kiểu đôi (`""`), và ký tự phân tách/xuống dòng nằm trong trường bọc.
/// `delimiter` mặc định `,`; TSV truyền `\t`.
List<List<String>> parseDelimitedText(String input, {String delimiter = ','}) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;

  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    rows.add(row);
    row = <String>[];
  }

  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (inQuotes) {
      if (ch == '"') {
        // "" → một dấu " thật trong trường; " đơn → kết thúc bọc.
        if (i + 1 < input.length && input[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
      continue;
    }
    if (ch == '"') {
      inQuotes = true;
    } else if (ch == delimiter) {
      endField();
    } else if (ch == '\n') {
      endRow();
    } else if (ch == '\r') {
      endRow();
      // Nuốt \n của cặp \r\n để không sinh dòng rỗng.
      if (i + 1 < input.length && input[i + 1] == '\n') i++;
    } else {
      field.write(ch);
    }
  }
  // Dòng cuối chưa kết thúc bằng newline (bỏ qua nếu file rỗng hoàn toàn).
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

enum _Status { loading, ready, forbidden, error }

class _TextViewerState extends State<TextViewer> {
  _Status _status = _Status.loading;

  /// URL đang dùng — bắt đầu bằng link payload, thay bằng link tươi sau refresh.
  late String _url = widget.attachment.url;

  /// Nội dung văn bản đã tải về (giải mã UTF-8).
  String _content = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Xin link tươi rồi tải nội dung. 403 (mất quyền) → forbidden; lỗi khác →
  /// error (cho Thử lại / Tải về). Giải mã UTF-8 và bỏ qua byte hỏng để văn bản
  /// tiếng Việt không bị vỡ (server thường không kèm charset trong Content-Type).
  Future<void> _load() async {
    setState(() => _status = _Status.loading);
    try {
      final url = await _resolveUrl();
      // Tải qua nguồn tài liệu, không gọi http trực tiếp trong widget (FE-03).
      final content = await widget.source.fetchText(url);
      if (!mounted) return;
      setState(() {
        _url = url;
        _content = content;
        _status = _Status.ready;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(
        () => _status = e.status == 403 ? _Status.forbidden : _Status.error,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = _Status.error);
    }
  }

  /// Link presigned mới; không có id (tin cũ) → dùng luôn url sẵn có. 403 khi
  /// refresh nghĩa là mất quyền → ném tiếp để [_load] chuyển sang forbidden.
  Future<String> _resolveUrl() async {
    try {
      return await widget.source.freshUrl();
    } on ApiException catch (e) {
      if (e.status == 403) rethrow;
      return widget.attachment.url;
    }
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
                  AppLocalizations.of(context)!.unnamedFile,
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
    final l10n = AppLocalizations.of(context)!;
    switch (_status) {
      case _Status.loading:
        return const Center(
          child: CircularProgressIndicator(color: Colors.white),
        );
      case _Status.forbidden:
        return _MessageView(
          icon: Icons.lock_outline,
          message: l10n.viewerNoPermission,
        );
      case _Status.error:
        return _MessageView(
          icon: Icons.description_outlined,
          message: l10n.viewerCannotPreview,
          onRetry: _load,
          onDownload: _download,
        );
      case _Status.ready:
        return _TextContentView(
          content: _content,
          kind: resolveTextViewKind(widget.attachment),
        );
    }
  }
}

class _TextContentView extends StatelessWidget {
  const _TextContentView({required this.content, required this.kind});

  final String content;
  final TextViewKind kind;

  static const int _maxCsvRows = 500;

  static const TextStyle _monoStyle = TextStyle(
    color: Colors.white,
    fontSize: 13,
    height: 1.4,
    fontFamily: 'monospace',
    fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
  );

  @override
  Widget build(BuildContext context) {
    if (kind == TextViewKind.csv) return _buildCsv(context);
    final text = kind == TextViewKind.json ? prettyJsonOrRaw(content) : content;
    return _buildPlain(context, text);
  }

  Widget _buildPlain(BuildContext context, String text) {
    final l10n = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SelectableText(
          text.isEmpty ? l10n.viewerEmptyFile : text,
          style: _monoStyle,
        ),
      ),
    );
  }

  Widget _buildCsv(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rows = parseDelimitedText(content);
    if (rows.isEmpty) return _buildPlain(context, l10n.viewerEmptyFile);

    final truncated = rows.length > _maxCsvRows;
    final shown = truncated ? rows.sublist(0, _maxCsvRows) : rows;
    final columnCount = shown.fold<int>(
      0,
      (m, r) => r.length > m ? r.length : m,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.vertical,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(12),
              child: _CsvTable(rows: shown, columnCount: columnCount),
            ),
          ),
        ),
        if (truncated)
          Container(
            width: double.infinity,
            color: Colors.black26,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Text(
              l10n.viewerCsvRowsInfo(_maxCsvRows, rows.length),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

class _CsvTable extends StatelessWidget {
  const _CsvTable({required this.rows, required this.columnCount});

  final List<List<String>> rows;
  final int columnCount;

  @override
  Widget build(BuildContext context) {
    return Table(
      defaultColumnWidth: const IntrinsicColumnWidth(),
      border: TableBorder.all(color: Colors.white24, width: 0.5),
      children: [
        for (var r = 0; r < rows.length; r++)
          TableRow(
            decoration: BoxDecoration(
              color: r == 0
                  ? Colors.white12
                  : (r.isOdd ? Colors.white10 : Colors.transparent),
            ),
            children: [
              for (var c = 0; c < columnCount; c++)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: SelectableText(
                    c < rows[r].length ? rows[r][c] : '',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: r == 0 ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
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
    final l10n = AppLocalizations.of(context)!;
    return Container(
      height: 48,
      color: Colors.black,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.close,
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
            label: Text(l10n.downloadToDevice),
            style: TextButton.styleFrom(foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }
}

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
    final l10n = AppLocalizations.of(context)!;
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
                      label: Text(l10n.retry),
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
                      label: Text(l10n.downloadToDevice),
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
