import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/attachment_repository.dart';
import '../../../data/models/message.dart';
import '../../../l10n/app_localizations.dart';
import '../../chat/widgets/message_bubble_image.dart';
import '../../chat/widgets/video_poster.dart';

/// Nội dung sắp chuyển tiếp, gói thành một dòng chữ. Bỏ mô tả thì tin có tệp chỉ
/// còn nhãn loại tệp, đúng như những gì người nhận sẽ thấy.
String forwardPreviewText(
  AppLocalizations l10n,
  List<ChatMessage> messages, {
  required bool includeCaption,
}) => messages
    .map((message) {
      if (message.isRecalled) return l10n.messageRecalled;
      if (message.hasAttachmentCaption && !includeCaption) {
        return contentTypeSnippet(
          message.contentType,
          fileName: message.attachment?.name,
        );
      }
      return message.previewSnippet;
    })
    .join(' · ');

/// Khung xem trước ở chân màn Chia sẻ, theo Zalo: ảnh thu nhỏ, chữ gốc và công
/// tắc "Đính kèm mô tả" để chọn gửi kèm chữ đó hay chỉ gửi ảnh/tệp.
class ForwardContentPreview extends StatelessWidget {
  const ForwardContentPreview({
    super.key,
    required this.messages,
    required this.includeCaption,
    required this.onIncludeCaptionChanged,
  });

  final List<ChatMessage> messages;
  final bool includeCaption;
  final ValueChanged<bool> onIncludeCaptionChanged;

  bool get _isImagesOnly =>
      messages.every((message) => message.contentType == 'image');

  @override
  Widget build(BuildContext context) {
    final hasCaption = messages.any((message) => message.hasAttachmentCaption);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.paneBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSummary(context),
          if (hasCaption) ...[
            const Divider(height: 13, color: AppColors.divider),
            _IncludeCaptionToggle(
              value: includeCaption,
              onChanged: onIncludeCaptionChanged,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummary(BuildContext context) {
    final visualMessage = messages
        .where((message) => !message.isRecalled && message.attachment != null)
        .where((message) => _visualContentTypes.contains(message.contentType))
        .firstOrNull;
    final l10n = AppLocalizations.of(context)!;
    final summary = _summaryText(l10n);
    return Row(
      children: [
        if (visualMessage != null) ...[
          _ForwardThumbnail(message: visualMessage),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _title(l10n),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                ),
              ),
              if (summary.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  summary,
                  // Cạnh ảnh thu nhỏ chỉ một dòng để khung không cao thêm:
                  // điện thoại nhỏ đang mở bàn phím còn rất ít chỗ.
                  maxLines: visualMessage == null ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static const _visualContentTypes = {'image', 'video'};

  String _title(AppLocalizations l10n) {
    if (_isImagesOnly) return l10n.forwardImagesTitle(messages.length);
    return messages.length == 1
        ? l10n.forwardTitle
        : l10n.forwardCountMessages(messages.length);
  }

  /// Toàn ảnh thì tiêu đề và ảnh thu nhỏ đã nói đủ, dòng này chỉ còn chỗ cho chữ
  /// gốc — không lặp lại nhãn "[Hình ảnh]" theo từng tấm.
  String _summaryText(AppLocalizations l10n) {
    if (!_isImagesOnly) {
      return forwardPreviewText(l10n, messages, includeCaption: includeCaption);
    }
    if (!includeCaption) return '';
    return forwardPreviewText(
      l10n,
      messages.where((message) => message.hasAttachmentCaption).toList(),
      includeCaption: true,
    );
  }
}

class _IncludeCaptionToggle extends StatelessWidget {
  const _IncludeCaptionToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  static const double _switchHeight = 22;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(
                height: _switchHeight,
                child: FittedBox(
                  child: Switch.adaptive(
                    value: value,
                    onChanged: onChanged,
                    activeTrackColor: AppColors.brandBlue,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.forwardIncludeCaption,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ForwardThumbnail extends ConsumerWidget {
  const _ForwardThumbnail({required this.message});

  final ChatMessage message;

  static const double _side = 40;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attachment = message.attachment!;
    // Chỉ để nhận ra đang gửi gì: chặn chạm để không mở trình xem ảnh đè lên màn
    // Chia sẻ.
    return IgnorePointer(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox.square(
          dimension: _side,
          child: message.contentType == 'video'
              ? _buildVideo(ref, attachment)
              : MessageBubbleImage(
                  attachment: attachment,
                  heroTag: 'forward-thumb-${message.id}',
                  tileSize: const Size.square(_side),
                ),
        ),
      ),
    );
  }

  Widget _buildVideo(WidgetRef ref, Attachment attachment) {
    return Stack(
      fit: StackFit.expand,
      children: [
        VideoPoster(
          url: attachment.url,
          onExpired: () => _requestFreshUrl(ref, attachment),
        ),
        const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 22),
      ],
    );
  }

  Future<String?> _requestFreshUrl(WidgetRef ref, Attachment attachment) async {
    final attachmentId = attachment.id;
    if (attachmentId == null) return null;
    final fresh = await ref
        .read(attachmentRepositoryProvider)
        .refreshUrl(attachmentId);
    return fresh.url;
  }
}
