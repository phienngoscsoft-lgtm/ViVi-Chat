import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/message.dart';
import '../widgets/single_media_box.dart';
import 'message_outbox.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 033 — Hành động cho tin chưa được server xác nhận (FR-014, FR-017).
///
/// Tin gửi lỗi: Gửi lại / Xoá. Tin đang gửi: chỉ Huỷ gửi. Tin chưa lên server
/// thì không có thu hồi, chuyển tiếp, ghim, cảm xúc — những thao tác đó cần id
/// thật của server.
Future<void> showUnsentMessageActions(
  BuildContext context, {
  required ChatMessage message,
  String? reason,
  required VoidCallback onRetry,
  required VoidCallback onDiscard,
}) {
  final isFailed = message.status == MessageStatus.failed;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      void runAndClose(VoidCallback action) {
        Navigator.of(sheetContext).pop();
        action();
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _UnsentStatusHeader(isFailed: isFailed, reason: reason),
            const Divider(height: 1, color: AppColors.divider),
            if (isFailed)
              ListTile(
                leading: const Icon(Icons.refresh, color: AppColors.brandBlue),
                title: Text(AppLocalizations.of(context)!.resend),
                onTap: () => runAndClose(onRetry),
              ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline,
                color: AppColors.danger,
              ),
              title: Text(
                isFailed
                    ? AppLocalizations.of(context)!.deleteLabel
                    : AppLocalizations.of(context)!.unsentCancelSend,
                style: const TextStyle(color: AppColors.danger),
              ),
              onTap: () => runAndClose(onDiscard),
            ),
          ],
        ),
      );
    },
  );
}

class _UnsentStatusHeader extends StatelessWidget {
  const _UnsentStatusHeader({required this.isFailed, required this.reason});

  final bool isFailed;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final detail = reason?.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isFailed
                ? AppLocalizations.of(context)!.outboxLegacyFailure
                : AppLocalizations.of(context)!.unsentPending,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          if (detail != null && detail.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              detail,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Xem trước tệp của tin chưa tải lên xong: ảnh từ bản giữ trên máy, tệp thường
/// hiện tên + dung lượng; phủ vòng tiến trình tải lên (FR-018).
class PendingAttachmentPreview extends ConsumerWidget {
  const PendingAttachmentPreview({
    super.key,
    required this.clientMessageId,
    required this.attachment,
    required this.isSending,
    this.tileSize,
    this.imageBorderRadius = const BorderRadius.all(Radius.circular(12)),
  });

  static const double _fileRowHeight = 56;

  final String clientMessageId;
  final Attachment attachment;
  final bool isSending;

  /// Khác null = ảnh là một ô trong cụm ảnh: phủ kín ô, không bo góc riêng.
  final Size? tileSize;
  final BorderRadius imageBorderRadius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(
      messageOutboxProvider.select(
        (snapshot) => snapshot.uploadProgress[clientMessageId],
      ),
    );
    final body = attachment.mime.startsWith('image/')
        ? _LocalImage(
            clientMessageId: clientMessageId,
            aspectRatio: attachment.aspectRatio,
            tileSize: tileSize,
            borderRadius: imageBorderRadius,
          )
        : _PendingFileRow(
            name:
                attachment.name ??
                AppLocalizations.of(context)!.storageKindFile,
            sizeBytes: attachment.size,
            height: _fileRowHeight,
          );
    return Stack(
      alignment: Alignment.center,
      children: [
        body,
        if (isSending)
          SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 3,
              backgroundColor: Colors.white70,
            ),
          ),
      ],
    );
  }
}

class _LocalImage extends ConsumerStatefulWidget {
  const _LocalImage({
    required this.clientMessageId,
    required this.aspectRatio,
    required this.tileSize,
    required this.borderRadius,
  });

  final String clientMessageId;
  final double? aspectRatio;
  final Size? tileSize;
  final BorderRadius borderRadius;

  @override
  ConsumerState<_LocalImage> createState() => _LocalImageState();
}

class _LocalImageState extends ConsumerState<_LocalImage> {
  // Đọc bytes MỘT lần: dựng lại khung chat (mỗi nhịp tiến trình) không được
  // đọc lại kho tệp.
  late final Future<Uint8List?> _bytes = ref
      .read(messageOutboxProvider.notifier)
      .previewBytesOf(widget.clientMessageId);

  @override
  Widget build(BuildContext context) {
    final tileSize = widget.tileSize;
    if (tileSize != null) return _buildTileImage(tileSize);
    return ConstrainedBox(
      // Cùng khung với ảnh đã gửi xong để bong bóng không nhảy cỡ khi gửi xong.
      constraints: const BoxConstraints(
        maxWidth: kSingleMediaMaxWidth,
        maxHeight: kSingleMediaMaxHeight,
        minWidth: 120,
        minHeight: 120,
      ),
      child: FutureBuilder<Uint8List?>(
        future: _bytes,
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes == null) {
            return Container(
              width: kSingleMediaMinWidth,
              height: kSingleMediaMinWidth,
              color: AppColors.paneAltBg,
              alignment: Alignment.center,
              child: const Icon(
                Icons.image_outlined,
                color: AppColors.textSecondary,
              ),
            );
          }
          return ClipRRect(
            borderRadius: widget.borderRadius,
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          );
        },
      ),
    );
  }

  Widget _buildTileImage(Size tileSize) => SizedBox.fromSize(
    size: tileSize,
    child: FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) {
          return const ColoredBox(
            color: AppColors.paneAltBg,
            child: Icon(Icons.image_outlined, color: AppColors.textSecondary),
          );
        }
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          cacheWidth: _tileDecodeWidth(tileSize),
        );
      },
    ),
  );

  /// Một lượt gửi có tới cả chục ảnh cùng hiện: giải mã vừa đủ phủ kín ô thay
  /// vì trọn ảnh gốc, kẻo ngốn bộ nhớ máy yếu.
  int _tileDecodeWidth(Size tileSize) {
    final aspectRatio = widget.aspectRatio ?? tileSize.aspectRatio;
    final coverWidth = math.max(tileSize.width, tileSize.height * aspectRatio);
    return (coverWidth * MediaQuery.devicePixelRatioOf(context)).round();
  }
}

class _PendingFileRow extends StatelessWidget {
  const _PendingFileRow({
    required this.name,
    required this.sizeBytes,
    required this.height,
  });

  static const _bytesPerKb = 1024;

  final String name;
  final int sizeBytes;
  final double height;

  String get _readableSize {
    final kb = sizeBytes / _bytesPerKb;
    if (kb < _bytesPerKb) return '${kb.toStringAsFixed(0)} KB';
    return '${(kb / _bytesPerKb).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: 220,
      child: Row(
        children: [
          const Icon(
            Icons.insert_drive_file_outlined,
            color: AppColors.brandBlue,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  _readableSize,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
