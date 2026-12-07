import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/message.dart';
import 'avatar_with_presence.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../l10n/app_localizations.dart';

/// Một người đã xem tin nhắn — dùng cho danh sách "Đã xem" trong
/// [showMessageDetailsSheet]. Tách khỏi `RoomMember` để sheet không phụ thuộc
/// vào chi tiết state của màn chat: caller tự dựng list này rồi truyền vào.
class MessageSeenEntry {
  const MessageSeenEntry({
    required this.displayName,
    required this.seed,
    required this.avatar,
    required this.seenAt,
  });

  /// Tên hiển thị của người đã xem.
  final String displayName;

  /// Seed sinh màu avatar fallback (thường là userId).
  final String seed;

  /// Avatar (null → fallback chữ cái đầu).
  final Avatar? avatar;

  /// Thời điểm người này đã đọc tới (hoặc vượt qua) tin nhắn.
  final DateTime seenAt;
}

/// Modal "Trạng thái tin nhắn" — hiển thị tin nhắn dạng card (avatar + tên
/// người gửi + nội dung + thời gian) và danh sách những người đã xem tin đó.
/// Dùng cho action "Xem chi tiết" trong context menu.
Future<void> showMessageDetailsSheet(
  BuildContext context, {
  required ChatMessage message,
  required bool isMe,
  required String senderName,
  required String senderSeed,
  required List<MessageSeenEntry> seenBy,
  Avatar? senderAvatar,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.54),
    builder: (ctx) {
      return Dialog(
        backgroundColor: AppColors.paneBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: 16,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Header(onClose: () => Navigator.of(ctx).pop()),
              const Divider(height: 1, thickness: 1, color: AppColors.divider),
              Padding(
                padding: const EdgeInsets.all(16),
                child: _MessageCard(
                  message: message,
                  senderName: senderName,
                  senderSeed: senderSeed,
                  senderAvatar: senderAvatar,
                ),
              ),
              Flexible(
                child: _SeenSection(seenBy: seenBy, isMe: isMe),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            AppLocalizations.of(context)!.messageStatus,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            color: AppColors.textSecondary,
            onPressed: onClose,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }
}

/// Card tin nhắn — mô phỏng bong bóng tin: avatar người gửi + tên + nội dung
/// + thời gian gửi (căn phải).
class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.message,
    required this.senderName,
    required this.senderSeed,
    required this.senderAvatar,
  });

  final ChatMessage message;
  final String senderName;
  final String senderSeed;
  final Avatar? senderAvatar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AvatarWithPresence(
            displayName: senderName,
            seed: senderSeed,
            avatar: senderAvatar,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  senderName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _previewText(message),
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    fontStyle: message.isRecalled
                        ? FontStyle.italic
                        : FontStyle.normal,
                    color: message.isRecalled
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    _formatDateTime(message.dateTime),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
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

/// Danh sách người đã xem. Rỗng: hiện dòng trạng thái mờ khi tin là của mình
/// (chưa ai xem); với tin của người khác thì ẩn hẳn để tránh dòng vô nghĩa.
class _SeenSection extends StatelessWidget {
  const _SeenSection({required this.seenBy, required this.isMe});

  final List<MessageSeenEntry> seenBy;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    if (seenBy.isEmpty) {
      if (!isMe) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Row(
          children: [
            Icon(Icons.done_all, size: 16, color: AppColors.textSecondary),
            SizedBox(width: 8),
            Text(
              AppLocalizations.of(context)!.noOneSeenYet,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Text(
            AppLocalizations.of(context)!.seenByCount(seenBy.length),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 4),
            itemCount: seenBy.length,
            itemBuilder: (_, index) => _SeenRow(entry: seenBy[index]),
          ),
        ),
      ],
    );
  }
}

class _SeenRow extends StatelessWidget {
  const _SeenRow({required this.entry});
  final MessageSeenEntry entry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Row(
        children: [
          AvatarWithPresence(
            displayName: entry.displayName,
            seed: entry.seed,
            avatar: entry.avatar,
            size: 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              entry.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _formatSeenTime(entry.seenAt),
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Nội dung xem trước cho card — text thường; với tin đặc biệt (thu hồi,
/// đính kèm, sticker…) trả nhãn thay cho text rỗng.
String _previewText(ChatMessage message) {
  if (message.isRecalled) return currentL10n().recalledMessage;
  return message.previewSnippet;
}

String _formatDateTime(DateTime ts) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(ts.day)}/${two(ts.month)}/${ts.year} • '
      '${two(ts.hour)}:${two(ts.minute)}';
}

String _formatSeenTime(DateTime ts) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(ts.hour)}:${two(ts.minute)} • ${two(ts.day)}/${two(ts.month)}';
}
