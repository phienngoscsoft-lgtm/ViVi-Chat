import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/download_progress_ring.dart';
import '../../../data/attachment_repository.dart';
import '../../../data/models/attachment.dart';
import '../my_documents/temporary_badge.dart';
import '../../../services/downloaded_files_registry.dart';
import '../../../services/file_downloader.dart';
import '../media_window/media_viewer_launcher.dart';
import 'office_viewer/office_embed.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 009 — Card bubble cho file generic (DOCX/ZIP/XLSX/...). Icon chọn
/// theo extension; size hiển thị dạng KB/MB human-readable.
///
/// Feature 019/020 — Tap dispatch theo [Attachment.previewKind]: PDF → xem nhanh
/// in-app ([DocumentViewer]); Office → viewer online (Office Online); định dạng
/// khác giữ hành vi tải về / mở app ngoài.
///
/// Feature 016 — Link trong payload là presigned GET ngắn hạn có thể đã cũ
/// tại thời điểm tap → xin link mới trước khi tải (FR-004). Với PDF, việc
/// refresh do [DocumentViewer] tự lo.
class MessageBubbleFile extends ConsumerWidget {
  const MessageBubbleFile({
    super.key,
    required this.attachment,
    required this.isMine,
  });

  final Attachment attachment;
  final bool isMine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Bubble mình dùng nền light-blue ([AppColors.bubbleMe]), bubble peer dùng
    // nền trắng — cả 2 đều sáng → text dùng `textPrimary` chung cho dễ đọc, giống các
    // tin text khác.
    const fg = AppColors.textPrimary;
    const fgMuted = AppColors.textSecondary;

    final name = attachment.name ?? AppLocalizations.of(context)!.attachment;
    final sizeText = _humanSize(attachment.size);
    // Logo theo loại file: ưu tiên logo chính hãng (Excel/Word/PowerPoint/OneNote/
    // PDF) từ asset; thiếu asset thì fallback tile màu + chữ. Xem [_fileIcon].
    final visual = _visualForExtension(_extensionOf(name));
    // `watch` chính state (không phải `.notifier`) để nút thư mục hiện ra ngay
    // khi tải xong, không phải chờ bubble rebuild vì lý do khác.
    final attachmentId = attachment.id;
    final savedPath = attachmentId == null
        ? null
        : ref.watch(downloadedFilesRegistryProvider)[attachmentId];

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      // File xem được và không quá lớn → chạm thẻ để xem trước; ngược lại (loại
      // chỉ-tải hoặc file lớn) → tải luôn.
      onTap: () =>
          _previewEnabled ? _open(context, ref) : _download(context, ref),
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DownloadTaskBuilder(
                downloadKey: _downloadKey,
                builder: (context, task, progress) => task == null
                    ? _fileIcon(visual)
                    : DownloadProgressRing(
                        progress: progress!,
                        onCancel: task.cancel,
                        child: _fileIcon(visual),
                      ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Đang tải → chính dòng dung lượng nói tiến trình
                        // ("64,0 MB / 132,8 MB · 48%"), không cần thêm chỗ nào
                        // khác trên màn hình.
                        // `Flexible` + ellipsis: nhãn tiến trình dài hơn hẳn
                        // dòng dung lượng, thiếu nó là thẻ tràn ngang.
                        Flexible(
                          child: DownloadTaskBuilder(
                            downloadKey: _downloadKey,
                            builder: (context, task, progress) =>
                                progress == null
                                ? Text(
                                    sizeText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: fgMuted,
                                      fontSize: 12,
                                    ),
                                  )
                                : DownloadProgressLabel(
                                    progress: progress,
                                    style: const TextStyle(
                                      color: fgMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                          ),
                        ),
                        // Feature 031 (FR-012) — Tệp trong kho đang ở diện lưu
                        // tạm: nói rõ còn bao lâu trước khi tự xoá.
                        if (attachment.isTemporary) ...[
                          const SizedBox(width: 6),
                          TemporaryBadge(
                            expiresAt: attachment.expiresAt,
                            compact: true,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 2),
              // Tệp đã tải về máy này → 📁 mở thư mục chứa nó. Chỉ có trên
              // desktop: mobile không có lệnh mở thư mục chứa tệp và web không
              // biết đường dẫn, nên registry rỗng ở đó (xem
              // [DownloadedFilesRegistry]).
              if (savedPath != null)
                _ActionButton(
                  tooltip: AppLocalizations.of(context)!.showInFolder,
                  icon: Icons.folder_outlined,
                  color: fgMuted,
                  onPressed: () => _revealSavedFile(context, ref, savedPath),
                ),
              // Hai hành động tách bạch: 👁 xem trước ngay (chỉ hiện với file xem
              // được — PDF/Office) và ⬇️ tải thẳng về máy (mọi loại). Người dùng
              // chọn preview hay tải tuỳ lúc, không phải đoán.
              if (_canPreview)
                _ActionButton(
                  tooltip: _tooLargeToPreview
                      ? AppLocalizations.of(
                          context,
                        )!.filePreviewTooLarge(_previewMaxMb)
                      : AppLocalizations.of(context)!.previewAction,
                  icon: Icons.visibility_outlined,
                  color: fgMuted,
                  // File lớn: vô hiệu nút xem trước (xem trực tuyến rất chậm) —
                  // vẫn hiện để người dùng biết vì sao, chỉ dùng nút tải.
                  onPressed: _tooLargeToPreview
                      ? null
                      : () => _open(context, ref),
                ),
              _ActionButton(
                tooltip: AppLocalizations.of(context)!.download,
                icon: Icons.download_rounded,
                color: fgMuted,
                onPressed: () => _download(context, ref),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ô icon 40x40 cho file: ưu tiên logo chính hãng (asset PNG) nếu có; thiếu
  /// file hoặc loại không có logo → fallback icon vẽ-code (tile màu + chữ), nên
  /// app không bao giờ vỡ dù chưa thả asset. Xem `assets/icons/file_types/README.md`.
  Widget _fileIcon(_FileVisual visual) {
    final fallback = CustomPaint(
      size: const Size(40, 40),
      painter: _FileTypePainter(label: visual.label, color: visual.color),
    );
    if (visual.asset == null) {
      return SizedBox(width: 40, height: 40, child: fallback);
    }
    return SizedBox(
      width: 40,
      height: 40,
      child: Image.asset(
        visual.asset!,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => fallback,
      ),
    );
  }

  /// File có thể xem trước in-app (PDF xem nhanh, Office qua viewer online, văn
  /// bản thuần đọc trực tiếp) → hiện thêm nút 👁. Loại chỉ tải (zip...) chỉ có ⬇️.
  bool get _canPreview =>
      attachment.previewKind == PreviewKind.pdf ||
      attachment.previewKind == PreviewKind.office ||
      attachment.previewKind == PreviewKind.text;

  /// Ngưỡng xem trước (MB) theo loại, vì mỗi trình xem nghẽn ở chỗ khác nhau:
  /// - PDF: pdfrx chỉ render trang đang hiện → file lớn chủ yếu tốn thời gian tải.
  /// - Office: Office Online của Microsoft tự giới hạn (Word/PowerPoint 10MB,
  ///   Excel 5MB) — vượt thì viewer báo lỗi dù app cho mở.
  /// - Văn bản: TextViewer nạp cả file vào một SelectableText → vài MB đã giật UI.
  static const int _pdfPreviewMaxMb = 50;
  static const int _officePreviewMaxMb = 10;
  static const int _spreadsheetPreviewMaxMb = 5;
  static const int _textPreviewMaxMb = 2;

  static const _spreadsheetExtensions = {'xls', 'xlsx'};

  /// Ngưỡng xem trước (MB) cho [attachment]; null nếu loại này không xem trước.
  @visibleForTesting
  static int? previewMaxMbFor(Attachment attachment) {
    switch (attachment.previewKind) {
      case PreviewKind.pdf:
        return _pdfPreviewMaxMb;
      case PreviewKind.office:
        return _isSpreadsheet(attachment)
            ? _spreadsheetPreviewMaxMb
            : _officePreviewMaxMb;
      case PreviewKind.text:
        return _textPreviewMaxMb;
      case PreviewKind.image:
      case PreviewKind.video:
      case PreviewKind.downloadOnly:
        return null;
    }
  }

  static bool _isSpreadsheet(Attachment attachment) =>
      attachment.mime.contains('excel') ||
      attachment.mime.contains('spreadsheetml') ||
      _spreadsheetExtensions.contains(_extensionOf(attachment.name ?? ''));

  int get _previewMaxMb => previewMaxMbFor(attachment) ?? 0;

  bool get _tooLargeToPreview => attachment.size > _previewMaxMb * 1024 * 1024;

  /// Xem trước khả dụng: loại xem được VÀ không quá lớn.
  bool get _previewEnabled => _canPreview && !_tooLargeToPreview;

  /// Khoá theo dõi lượt tải của chính tệp này. Tin cũ (trước Feature 016)
  /// không có id nên lấy tạm URL — vẫn đủ ổn định trong một phiên xem.
  String get _downloadKey => attachment.id ?? attachment.url;

  /// Xin link presigned tươi (có thể đã hết hạn); lỗi refresh thì giữ link cũ
  /// để không chặn UX. Không có id (tin cũ) → dùng luôn url sẵn có.
  Future<String> _freshUrl(WidgetRef ref) async {
    if (attachment.id == null) return attachment.url;
    try {
      final fresh = await ref
          .read(attachmentRepositoryProvider)
          .refreshUrl(attachment.id!);
      return fresh.url;
    } catch (_) {
      return attachment.url;
    }
  }

  /// Tải thẳng file về máy, bỏ qua xem trước (nút tải trên bubble).
  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final url = await _freshUrl(ref);
    if (!context.mounted) return;
    final savedPath = await downloadFile(
      url,
      filename: attachment.name,
      context: context,
      progressKey: _downloadKey,
    );
    await _rememberSavedPath(ref, savedPath);
  }

  /// Ghi lại nơi tệp vừa được lưu để lần sau bubble có nút mở thư mục. Không
  /// có id attachment (tin cũ trước Feature 016) thì không có khoá ổn định để
  /// nhớ — bỏ qua, bubble chỉ mất nút chứ không hỏng.
  Future<void> _rememberSavedPath(WidgetRef ref, String? savedPath) async {
    final attachmentId = attachment.id;
    if (savedPath == null || attachmentId == null) return;
    await ref
        .read(downloadedFilesRegistryProvider.notifier)
        .remember(attachmentId: attachmentId, path: savedPath);
  }

  /// Mở trình quản lý tệp tại bản đã tải. Tệp bị xoá/di chuyển từ lần tải
  /// trước → gỡ khỏi registry để nút biến mất thay vì mở nhầm thư mục rỗng.
  Future<void> _revealSavedFile(
    BuildContext context,
    WidgetRef ref,
    String savedPath,
  ) async {
    if (!localFileExists(savedPath)) {
      final attachmentId = attachment.id;
      if (attachmentId != null) {
        await ref
            .read(downloadedFilesRegistryProvider.notifier)
            .forget(attachmentId);
      }
      if (context.mounted) {
        AppToast.show(context, AppLocalizations.of(context)!.savedFileMissing);
      }
      return;
    }
    await revealDownloadedFile(savedPath, context: context);
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    // PDF / văn bản → xem nhanh; trình xem tự refresh link + xử lý lỗi. Desktop
    // mở ở cửa sổ xem riêng (Feature 038).
    if (attachment.previewKind == PreviewKind.pdf ||
        attachment.previewKind == PreviewKind.text) {
      await openDocumentViewer(context, attachment);
      return;
    }

    // Định dạng khác → cần link tươi (presigned có thể đã hết hạn).
    final url = await _freshUrl(ref);
    if (!context.mounted) return;

    // Office → xem qua Office Online viewer. Viewer của Microsoft phải tải file
    // từ Internet nên link phải công khai; link local (dev) → suy biến tải-về.
    if (attachment.previewKind == PreviewKind.office) {
      if (isLocalUrl(url)) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.officePreviewProdOnly,
        );
        await _rememberSavedPath(
          ref,
          await downloadFile(
            url,
            filename: attachment.name,
            context: context,
            progressKey: _downloadKey,
          ),
        );
        return;
      }
      await openDocumentViewer(context, attachment.copyWithUrl(url: url));
      return;
    }

    await _rememberSavedPath(
      ref,
      await downloadFile(
        url,
        filename: attachment.name,
        context: context,
        progressKey: _downloadKey,
      ),
    );
  }

  static String _extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  /// Nhãn (chữ trắng in giữa tile) + màu tile theo loại file — dựng logo kiểu app
  /// Office: Excel xanh lá "X", Word xanh dương "W", PowerPoint cam "P", OneNote
  /// tím "N". Định dạng khác dùng nhãn ngắn (PDF/ZIP/TXT hoặc đuôi viết hoa).
  ///
  /// `@visibleForTesting`: cho test đối chiếu ánh xạ đuôi → (nhãn, màu) mà không
  /// phải soi nội dung vẽ của [_FileTypePainter].
  @visibleForTesting
  static ({String label, Color color}) fileBadgeFor(String fileName) {
    final v = _visualForExtension(_extensionOf(fileName));
    return (label: v.label, color: v.color);
  }

  // Màu thương hiệu Microsoft Office (xấp xỉ bộ nhận diện chính thức) — dùng cho
  // fallback vẽ-code khi chưa thả logo thật.
  static const Color _excelGreen = Color(0xFF107C41);
  static const Color _wordBlue = Color(0xFF2B579A);
  static const Color _powerpointOrange = Color(0xFFC43E1C);
  static const Color _onenotePurple = Color(0xFF7719AA);
  static const Color _pdfRed = Color(0xFFD93025);
  static const Color _archiveAmber = Color(0xFFB7791F);
  static const Color _textGrey = Color(0xFF5F6368);

  // Logo chính hãng theo loại (thả file vào assets/icons/file_types/). Thiếu file
  // nào thì loại đó tự fallback về tile vẽ-code — xem README trong thư mục đó.
  static const String _iconDir = 'assets/icons/file_types';
  static const String _excelAsset = '$_iconDir/excel.png';
  static const String _wordAsset = '$_iconDir/word.png';
  static const String _powerpointAsset = '$_iconDir/powerpoint.png';
  static const String _onenoteAsset = '$_iconDir/onenote.png';
  static const String _pdfAsset = '$_iconDir/pdf.png';

  static _FileVisual _visualForExtension(String ext) => switch (ext) {
    'xls' ||
    'xlsx' ||
    'xlsm' => const _FileVisual('X', _excelGreen, asset: _excelAsset),
    'csv' => const _FileVisual('CSV', _excelGreen, asset: _excelAsset),
    'doc' ||
    'docx' ||
    'rtf' => const _FileVisual('W', _wordBlue, asset: _wordAsset),
    'ppt' || 'pptx' => const _FileVisual(
      'P',
      _powerpointOrange,
      asset: _powerpointAsset,
    ),
    'one' ||
    'onepkg' ||
    'onetoc2' => const _FileVisual('N', _onenotePurple, asset: _onenoteAsset),
    'pdf' => const _FileVisual('PDF', _pdfRed, asset: _pdfAsset),
    'zip' ||
    'rar' ||
    '7z' ||
    'tar' ||
    'gz' => const _FileVisual('ZIP', _archiveAmber),
    'txt' || 'md' => const _FileVisual('TXT', _textGrey),
    '' => const _FileVisual('FILE', AppColors.brandBlue),
    _ => _FileVisual(_shortLabel(ext), AppColors.brandBlue),
  };

  /// Nhãn cho đuôi file lạ: viết hoa, tối đa 4 ký tự để vừa dải nhãn.
  static String _shortLabel(String ext) {
    final upper = ext.toUpperCase();
    return upper.length <= 4 ? upper : upper.substring(0, 4);
  }

  static String _humanSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
  }
}

/// Nút hành động gọn trên bubble file (xem trước / tải xuống) — kích thước nhỏ,
/// touch target 36x36 để không làm bubble phình to.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color color;

  /// null → nút bị vô hiệu (hiển thị mờ), dùng khi không cho xem trước file lớn.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon),
      color: color,
      iconSize: 20,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      onPressed: onPressed,
    );
  }
}

/// Bộ nhận diện của một loại file: [asset] logo chính hãng (nếu có), kèm [label]
/// + [color] để vẽ fallback khi chưa thả logo. Gói lại cho nhất quán mỗi loại.
class _FileVisual {
  const _FileVisual(this.label, this.color, {this.asset});

  final String label;
  final Color color;

  /// Đường dẫn asset logo thật; null nếu loại này không có logo (dùng fallback vẽ).
  final String? asset;
}

/// Vẽ logo file kiểu app Microsoft Office: ô vuông bo góc tô [color] với chữ
/// [label] trắng đậm canh giữa (Excel xanh lá "X", Word xanh dương "W",
/// PowerPoint cam "P", OneNote tím "N"; loại khác dùng nhãn ngắn như PDF/ZIP).
/// Nhãn 1 ký tự vẽ to như logo app; nhãn nhiều ký tự tự thu nhỏ cho vừa tile.
class _FileTypePainter extends CustomPainter {
  const _FileTypePainter({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Tile bo góc màu thương hiệu (chừa lề nhỏ quanh ô 40x40).
    final tile = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.08, h * 0.08, w * 0.84, h * 0.84),
      Radius.circular(w * 0.2),
    );
    canvas.drawRRect(tile, Paint()..color = color);

    // Chữ trắng: 1 ký tự → to như monogram logo; nhiều ký tự → nhỏ lại cho vừa.
    final fontSize = switch (label.length) {
      1 => h * 0.52,
      <= 3 => h * 0.3,
      _ => h * 0.24,
    };
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: label.length > 1 ? -0.5 : 0,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((w - tp.width) / 2, (h - tp.height) / 2));
  }

  @override
  bool shouldRepaint(_FileTypePainter old) =>
      old.label != label || old.color != color;
}
